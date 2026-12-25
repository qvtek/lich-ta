/**
 * Đọc và sửa lịch của một người, thay cho việc bấm trong app. Dữ liệu ghi ra
 * phải đúng như app lưu, quy tắc chép từ app/lib/data/planner_repository.dart.
 */
import { randomUUID } from 'node:crypto';

import rrulePackage from 'rrule';

import { transaction, type Db } from './db.ts';
import {
  dateOfDay,
  dayFrom,
  dayOfDate,
  isoDay,
  lunarToSolar,
  maxYear,
  minYear,
  solarToLunar,
  weekdayOf,
  type Day,
} from './lunar.ts';
import {
  baseOccurrence,
  defaultZone,
  expandEvent,
  instantOf,
  isZone,
  ruleDays,
  ruleStartDay,
  wallTime,
  type EventData,
  type ExceptionData,
  type Occurrence,
} from './occurrences.ts';
import { lockUser, store, type Change, type Kind } from './sync.ts';

const { RRule } = rrulePackage;

export interface TaskData {
  id: string;
  title: string;
  note: string;
  dueAt: string | null;
  dueAllDay: boolean;
  doneAt: string | null;
  priority: number;
  createdAt: string;
}

interface ReminderData {
  id: string;
  ownerType: 'event' | 'task';
  ownerId: string;
  minutesBefore: number;
}

/** Lỗi do yêu cầu sai, câu báo dành cho Claude đọc để sửa. */
export class PlannerError extends Error {}

export type Repeat =
  | 'none'
  | 'daily'
  | 'weekly'
  | 'monthly'
  | 'yearly'
  | 'lunar_monthly'
  | 'lunar_yearly';

export interface Reminder {
  minutes_before?: number | undefined;
  days_before?: number | undefined;
  time?: string | undefined;
}

export interface When {
  start_date?: string | undefined;
  lunar_date?:
    | {
        day: number;
        month: number;
        year?: number | undefined;
        leap?: boolean | undefined;
      }
    | undefined;
  start_time?: string | undefined;
  end_date?: string | undefined;
  end_time?: string | undefined;
}

export interface EventInput extends When {
  title?: string | undefined;
  note?: string | undefined;
  location?: string | undefined;
  all_day?: boolean | undefined;
  repeat?: Repeat | undefined;
  weekdays?: number[] | undefined;
  include_leap_month?: boolean | undefined;
  repeat_until?: string | undefined;
  reminders?: Reminder[] | undefined;
}

export interface TaskInput {
  title?: string | undefined;
  note?: string | undefined;
  due_date?: string | undefined;
  due_time?: string | undefined;
  no_due?: boolean | undefined;
  important?: boolean | undefined;
  reminders?: Reminder[] | undefined;
}

export type Scope = 'one' | 'all';

const minutesPerDay = 24 * 60;

export function parseDay(text: string): Day {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text);
  if (match) {
    const [year, month, date] = match.slice(1).map(Number);
    const day = dayFrom(year!, month!, date!);
    if (year! < minYear || year! > maxYear) {
      throw new PlannerError(`Chỉ hỗ trợ năm ${minYear} đến ${maxYear}`);
    }
    if (isoDay(day) === text) return day;
  }
  throw new PlannerError(`Ngày "${text}" không có thật, cần dạng YYYY-MM-DD`);
}

function parseTime(text: string): number {
  const match = /^([01]\d|2[0-3]):([0-5]\d)$/.exec(text);
  if (!match) throw new PlannerError(`Giờ "${text}" sai, cần dạng HH:MM`);
  return Number(match[1]) * 3600 + Number(match[2]) * 60;
}

export function checkZone(zone = defaultZone): string {
  if (!isZone(zone)) throw new PlannerError(`Không có múi giờ "${zone}"`);
  return zone;
}

/** Mục cả ngày bắt đầu lúc 0 giờ, nên nhắc 8 giờ sáng hôm trước là 960 phút. */
function reminderMinutes(reminder: Reminder, allDay: boolean): number {
  if (!allDay) {
    if (reminder.minutes_before === undefined) {
      throw new PlannerError('Mục có giờ thì lời nhắc cần minutes_before');
    }
    return reminder.minutes_before;
  }
  if (reminder.days_before === undefined) {
    throw new PlannerError('Mục cả ngày thì lời nhắc cần days_before và time');
  }
  const time = parseTime(reminder.time ?? '08:00') / 60;
  return reminder.days_before * minutesPerDay - time;
}

/** Ngược lại với [reminderMinutes]. */
export function describeReminder(minutes: number, allDay: boolean): Reminder {
  if (!allDay) return { minutes_before: minutes };
  const days = Math.ceil(minutes / minutesPerDay);
  const time = days * minutesPerDay - minutes;
  const two = (n: number) => String(n).padStart(2, '0');
  return {
    days_before: days,
    time: `${two(Math.floor(time / 60))}:${two(time % 60)}`,
  };
}

/** Cách lặp hợp với tên, giống app: chỉ xét chữ đầu. */
function repeatByTitle(title: string): Repeat {
  const name = title.trimStart().toLowerCase().normalize('NFC');
  if (/^((đám|ngày) )?giỗ/.test(name)) return 'lunar_yearly';
  if (/^(ngày )?sinh nhật/.test(name)) return 'yearly';
  return 'none';
}

const dayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

type RuleColumns = Pick<
  EventData,
  | 'recurrenceType'
  | 'rrule'
  | 'lunarDay'
  | 'lunarMonth'
  | 'lunarLeap'
  | 'lunarFreq'
  | 'lunarIncludeLeap'
  | 'lunarUntil'
>;

const noRule: RuleColumns = {
  recurrenceType: 'none',
  rrule: null,
  lunarDay: null,
  lunarMonth: null,
  lunarLeap: null,
  lunarFreq: null,
  lunarIncludeLeap: false,
  lunarUntil: null,
};

interface RuleChoice {
  repeat: Repeat;
  weekdays: number[];
  until: Day | null;
  includeLeap: boolean;
  /** Ngày âm người dùng nói, có thể là 30 dù năm nay tháng chỉ có 29 ngày. */
  lunar?: { day: number; month: number; leap: boolean } | undefined;
}

/** Quy tắc lặp cho sự kiện bắt đầu ngày [start]. */
function ruleFor(choice: RuleChoice, start: Day): RuleColumns {
  const { repeat, until } = choice;
  if (repeat === 'none') return noRule;
  if (until !== null && until < start) {
    throw new PlannerError('repeat_until sớm hơn ngày bắt đầu');
  }
  if (repeat === 'lunar_monthly' || repeat === 'lunar_yearly') {
    const lunar = choice.lunar ?? solarToLunar(start);
    const yearly = repeat === 'lunar_yearly';
    return {
      ...noRule,
      recurrenceType: 'lunar',
      lunarDay: lunar.day,
      lunarMonth: yearly ? lunar.month : null,
      lunarLeap: yearly && lunar.leap,
      lunarFreq: yearly ? 'yearly' : 'monthly',
      lunarIncludeLeap: !yearly || choice.includeLeap,
      lunarUntil: until === null ? null : dateOfDay(until).toISOString(),
    };
  }
  const date = dateOfDay(start);
  const dayOfMonth = date.getUTCDate();
  const leapDay =
    repeat === 'yearly' && date.getUTCMonth() === 1 && dayOfMonth === 29;
  const parts = [`RRULE:FREQ=${repeat.toUpperCase()}`];
  if (repeat === 'weekly') {
    const days = new Set([weekdayOf(start), ...choice.weekdays]);
    parts.push(
      `BYDAY=${dayCodes.filter((_, i) => days.has(i + 1)).join(',')}`,
    );
  }
  // Tháng không có ngày 29, 30, 31 thì lùi về ngày cuối tháng, không bỏ qua.
  if (leapDay) parts.push('BYMONTH=2');
  if (leapDay || (repeat === 'monthly' && dayOfMonth > 28)) {
    const days = [28, 29, 30, 31].filter((d) => d <= dayOfMonth);
    parts.push(`BYMONTHDAY=${days.join(',')}`, 'BYSETPOS=-1');
  }
  if (until !== null) {
    parts.push(`UNTIL=${isoDay(until).replaceAll('-', '')}T235959Z`);
  }
  return { ...noRule, recurrenceType: 'solar', rrule: parts.join(';') };
}

const tidy = (text: string) =>
  text.replaceAll('\0', '').toWellFormed().trim();

/** Đọc lại quy tắc thành lựa chọn, null nếu phức tạp hơn app tạo được. */
export function choiceOf(event: EventData): RuleChoice | null {
  const base = { weekdays: [], until: null, includeLeap: false };
  if (event.recurrenceType === 'none') return { ...base, repeat: 'none' };
  const start = ruleStartDay(event);
  if (event.recurrenceType === 'lunar') {
    return {
      ...base,
      repeat: event.lunarFreq === 'monthly' ? 'lunar_monthly' : 'lunar_yearly',
      until: event.lunarUntil ? dayOfDate(new Date(event.lunarUntil)) : null,
      includeLeap: event.lunarIncludeLeap,
      lunar: {
        day: event.lunarDay!,
        month: event.lunarMonth ?? solarToLunar(start).month,
        leap: event.lunarLeap ?? false,
      },
    };
  }
  const { freq, until, byweekday, count } = RRule.parseString(
    event.rrule!.replace(/^RRULE:/, ''),
  );
  const names: Repeat[] = ['yearly', 'monthly', 'weekly', 'daily'];
  const repeat = freq === undefined ? undefined : names[freq];
  if (!repeat || count) return null;
  const listed = [byweekday ?? []].flat() as { weekday?: number }[];
  const choice: RuleChoice = {
    ...base,
    repeat,
    weekdays:
      repeat === 'weekly' ? listed.map((day) => (day.weekday ?? 0) + 1) : [],
    until: until ? dayOfDate(until) : null,
  };
  // Tạo lại mà ra cùng các ngày thì mới chắc là không mất gì.
  const again = { ...event, ...ruleFor({ ...choice, until: null }, start) };
  const plain = {
    ...event,
    rrule: event.rrule!.replace(/;?UNTIL=[^;]*/, ''),
  };
  const days = (e: EventData) => ruleDays(e, start, start + 1500).join();
  return days(again) === days(plain) ? choice : null;
}

/** Những gì quyết định các ngày lặp, không tính ngày kết thúc. */
const scheduleOf = (e: EventData) =>
  JSON.stringify([
    ruleStartDay(e),
    e.recurrenceType,
    e.rrule?.replace(/;UNTIL=[^;]*/g, ''),
    e.lunarDay,
    e.lunarMonth,
    e.lunarLeap,
    e.lunarFreq,
    e.lunarIncludeLeap,
  ]);

interface Span {
  allDay: boolean;
  startAt: Date;
  endAt: Date;
}

const exceptionId = (eventId: string, day: Day) =>
  `${eventId}/${dateOfDay(day).toISOString()}`;

/** Toàn bộ lịch của một người, đọc trong một giao dịch. */
class Planner {
  readonly events = new Map<string, EventData>();
  readonly tasks = new Map<string, TaskData>();
  private readonly exceptions = new Map<string, ExceptionData[]>();
  private readonly exceptionById = new Map<string, ExceptionData>();
  private readonly reminders: ReminderData[] = [];
  readonly changes = new Map<string, Change>();
  readonly now: Date;
  readonly zone: string;

  constructor(
    rows: { kind: Kind; id: string; data: unknown }[],
    now: Date,
    zone: string,
  ) {
    this.now = now;
    this.zone = zone;
    for (const { kind, id, data } of rows) {
      if (kind === 'exception') {
        const row = data as ExceptionData;
        this.exceptionById.set(id, row);
        const list = this.exceptions.get(row.eventId) ?? [];
        this.exceptions.set(row.eventId, [...list, row]);
      } else if (kind === 'event') this.events.set(id, data as EventData);
      else if (kind === 'task') this.tasks.set(id, data as TaskData);
      else if (kind === 'reminder') this.reminders.push(data as ReminderData);
    }
  }

  get today(): Day {
    return wallTime(this.now, this.zone).day;
  }

  private write(kind: Kind, id: string, data: object, deleted = false) {
    this.changes.set(`${kind}/${id}`, {
      kind,
      id,
      updatedAt: this.now,
      deletedAt: deleted ? this.now : null,
      data: data as Record<string, unknown>,
    });
  }

  event(id: string): EventData {
    const event = this.events.get(id);
    if (!event) throw new PlannerError('Không có sự kiện với id này');
    return event;
  }

  task(id: string): TaskData {
    const task = this.tasks.get(id);
    if (!task) throw new PlannerError('Không có công việc với id này');
    return task;
  }

  remindersOf(id: string): number[] {
    return this.reminders
      .filter((r) => r.ownerId === id)
      .map((r) => r.minutesBefore)
      .sort((a, b) => a - b);
  }

  occurrencesOf(event: EventData, first: Day, last: Day): Occurrence[] {
    try {
      return expandEvent(
        event,
        this.exceptions.get(event.id) ?? [],
        first,
        last,
        this.zone,
      );
    } catch {
      // Một quy tắc hỏng không được làm mất cả lịch.
      return [];
    }
  }

  /** Cả ngày đứng trước, rồi theo giờ bắt đầu. */
  occurrences(first: Day, last: Day): Occurrence[] {
    return [...this.events.values()]
      .flatMap((event) => this.occurrencesOf(event, first, last))
      .sort(
        (a, b) =>
          a.firstDay - b.firstDay ||
          Number(b.allDay) - Number(a.allDay) ||
          a.startAt.getTime() - b.startAt.getTime() ||
          a.title.localeCompare(b.title, 'vi'),
      );
  }

  private startDay(when: When): Day | undefined {
    const { start_date, lunar_date } = when;
    if (start_date && lunar_date) {
      throw new PlannerError('Chỉ dùng một trong start_date và lunar_date');
    }
    if (start_date) return parseDay(start_date);
    if (!lunar_date) return undefined;
    const { day, month, year, leap = false } = lunar_date;
    if (year !== undefined) {
      const found = lunarToSolar({ day, month, year, leap });
      if (found === null) throw new PlannerError('Ngày âm này không có thật');
      return found;
    }
    // Không nói năm thì lấy lần tới. Tính như một ngày giỗ, để ngày 30 tháng
    // thiếu lùi về 29 và tháng nhuận dùng tạm tháng thường.
    const rule = {
      allDay: true,
      startAt: dateOfDay(this.today).toISOString(),
      ...noRule,
      recurrenceType: 'lunar',
      lunarDay: day,
      lunarMonth: month,
      lunarLeap: leap,
      lunarFreq: 'yearly',
    } as EventData;
    return ruleDays(rule, this.today, this.today + 800)[0];
  }

  /** Ghép ngày giờ mới vào khoảng thời gian cũ. */
  private span(input: EventInput, old: Span | null): Span {
    const wall = (at: Date) => wallTime(at, this.zone);
    const oldStart = old
      ? old.allDay
        ? { day: dayOfDate(old.startAt), second: undefined }
        : wall(old.startAt)
      : undefined;
    const day = this.startDay(input) ?? oldStart?.day;
    if (day === undefined) {
      throw new PlannerError('Cần start_date hoặc lunar_date');
    }
    const allDay =
      input.all_day ??
      (input.start_time || input.end_time ? false : (old?.allDay ?? true));
    if (allDay) {
      if (input.start_time || input.end_time) {
        throw new PlannerError('Đã chọn cả ngày thì không ghi giờ');
      }
      const oldDays = !old
        ? 1
        : old.allDay
          ? dayOfDate(old.endAt) - dayOfDate(old.startAt)
          : 1;
      const end = input.end_date ? parseDay(input.end_date) + 1 : day + oldDays;
      if (end <= day) throw new PlannerError('Ngày kết thúc trước ngày bắt đầu');
      return { allDay, startAt: dateOfDay(day), endAt: dateOfDay(end) };
    }
    const second = input.start_time
      ? parseTime(input.start_time)
      : oldStart?.second;
    if (second === undefined) throw new PlannerError('Cần start_time');
    const startAt = instantOf(day, second, this.zone);
    // Không nói giờ kết thúc thì giữ độ dài cũ, mục mới là một tiếng.
    let endAt = new Date(
      startAt.getTime() +
        (old && !old.allDay
          ? old.endAt.getTime() - old.startAt.getTime()
          : 3_600_000),
    );
    if (input.end_time || input.end_date) {
      const end = wall(endAt);
      const endSecond = input.end_time ? parseTime(input.end_time) : end.second;
      const endDay = input.end_date ? parseDay(input.end_date) : day;
      endAt = instantOf(endDay, endSecond, this.zone);
      if (endAt < startAt) {
        throw new PlannerError(
          'Giờ kết thúc trước giờ bắt đầu; qua nửa đêm thì ghi thêm end_date',
        );
      }
    }
    return { allDay, startAt, endAt };
  }

  private choice(
    input: EventInput,
    old: EventData | null,
    title: string,
    start: Day,
  ): RuleChoice {
    const kept = old ? choiceOf(old) : null;
    const repeat =
      input.repeat ?? (old ? kept?.repeat : repeatByTitle(title)) ?? 'none';
    const moved = old !== null && start !== ruleStartDay(old);
    const said = input.lunar_date;
    // Dời ngày thì ngày âm và thứ lặp đi theo ngày mới.
    const lunar = said
      ? { day: said.day, month: said.month, leap: said.leap ?? false }
      : moved
        ? undefined
        : kept?.lunar;
    const oldWeekday = old ? weekdayOf(ruleStartDay(old)) : 0;
    return {
      repeat,
      weekdays:
        input.weekdays ??
        (kept?.weekdays ?? []).filter((d) => !moved || d !== oldWeekday),
      until: input.repeat_until
        ? parseDay(input.repeat_until)
        : input.repeat
          ? null
          : (kept?.until ?? null),
      includeLeap: input.include_leap_month ?? kept?.includeLeap ?? false,
      lunar,
    };
  }

  /** Thêm mới, hoặc sửa mọi lần nếu có [old]. */
  saveEvent(input: EventInput, old: EventData | null = null): EventData {
    const title = tidy(input.title ?? old?.title ?? '');
    if (!title) throw new PlannerError('Cần title');
    const span = this.span(
      input,
      old && {
        allDay: old.allDay,
        startAt: new Date(old.startAt),
        endAt: new Date(old.endAt),
      },
    );
    const start = span.allDay
      ? dayOfDate(span.startAt)
      : wallTime(span.startAt, this.zone).day;

    const timeChanged =
      !old ||
      span.allDay !== old.allDay ||
      span.startAt.getTime() !== new Date(old.startAt).getTime();
    const ruleChanged =
      input.repeat !== undefined ||
      input.weekdays !== undefined ||
      input.include_leap_month !== undefined ||
      input.repeat_until !== undefined ||
      input.lunar_date !== undefined;
    let rule: RuleColumns;
    if (old && !timeChanged && !ruleChanged) {
      const { recurrenceType, rrule, lunarDay, lunarMonth } = old;
      const { lunarLeap, lunarFreq, lunarIncludeLeap, lunarUntil } = old;
      rule = { recurrenceType, rrule, lunarDay, lunarMonth, lunarLeap,
        lunarFreq, lunarIncludeLeap, lunarUntil };
    } else {
      if (old && !input.repeat && !choiceOf(old)) {
        throw new PlannerError(
          'Sự kiện này có quy tắc lặp nhập từ app khác. Muốn đổi ngày giờ thì ' +
            'ghi rõ repeat mới, hoặc sửa riêng từng lần với scope "one"',
        );
      }
      const choice = this.choice(input, old, title, start);
      rule = ruleFor(choice, start);
    }

    const event: EventData = {
      id: old?.id ?? randomUUID(),
      title,
      note: tidy(input.note ?? old?.note ?? ''),
      location: tidy(input.location ?? old?.location ?? ''),
      startAt: span.startAt.toISOString(),
      endAt: span.endAt.toISOString(),
      allDay: span.allDay,
      // Chỉ sửa chữ thì giữ múi giờ gốc của sự kiện.
      timezone: old && !timeChanged && !ruleChanged ? old.timezone : this.zone,
      calendarId: old?.calendarId ?? 'default',
      ...rule,
      createdAt: old?.createdAt ?? this.now.toISOString(),
    };
    // Đổi ngày hay quy tắc lặp thì các lần sửa riêng không còn khớp ngày.
    if (old && scheduleOf(old) !== scheduleOf(event)) {
      for (const change of this.exceptions.get(old.id) ?? []) {
        const day = dayOfDate(new Date(change.originalDate));
        this.write('exception', exceptionId(old.id, day), change, true);
      }
      this.exceptions.delete(old.id);
    }
    this.events.set(event.id, event);
    this.write('event', event.id, event);

    if (input.reminders) {
      this.saveReminders('event', event.id, input.reminders, event.allDay);
    } else if (!old) {
      const early =
        event.recurrenceType === 'lunar' ||
        (event.rrule?.startsWith('RRULE:FREQ=YEARLY') &&
          repeatByTitle(title) === 'yearly');
      this.setReminders(
        'event',
        event.id,
        !event.allDay ? [15] : early ? [minutesPerDay - 8 * 60] : [],
      );
    } else if (old.allDay !== event.allDay) {
      // "15 phút trước" vô nghĩa với mục cả ngày, nên đổi sang lời nhắc hợp.
      const had = this.remindersOf(event.id).length > 0;
      this.setReminders(
        'event',
        event.id,
        !had ? [] : event.allDay ? [minutesPerDay - 8 * 60] : [15],
      );
    }
    return event;
  }

  private saveReminders(
    type: 'event' | 'task',
    id: string,
    reminders: Reminder[],
    allDay: boolean,
  ) {
    this.setReminders(
      type,
      id,
      reminders.map((r) => reminderMinutes(r, allDay)),
    );
  }

  private setReminders(type: 'event' | 'task', id: string, minutes: number[]) {
    const kept = new Set<number>();
    for (const row of [...this.reminders]) {
      if (row.ownerId !== id || row.ownerType !== type) continue;
      if (minutes.includes(row.minutesBefore)) {
        kept.add(row.minutesBefore);
        continue;
      }
      this.reminders.splice(this.reminders.indexOf(row), 1);
      this.write('reminder', row.id, row, true);
    }
    for (const minutesBefore of new Set(minutes)) {
      if (kept.has(minutesBefore)) continue;
      const row = { id: randomUUID(), ownerType: type, ownerId: id, minutesBefore };
      this.reminders.push(row);
      this.write('reminder', row.id, row);
    }
  }

  /** Lần diễn ra vào [date], theo ngày đang hiện trên lịch. */
  occurrenceOn(event: EventData, date: string | undefined): Occurrence {
    if (!date) {
      throw new PlannerError(
        'Sửa hoặc xoá một lần của sự kiện lặp thì cần occurrence_date',
      );
    }
    const day = parseDay(date);
    const found = this.occurrencesOf(event, day, day);
    const exact = found.find((o) => o.firstDay === day) ?? found[0];
    if (!exact) throw new PlannerError(`Không có lần nào vào ${date}`);
    return exact;
  }

  /** Sửa riêng một lần. */
  saveOccurrence(at: Occurrence, input: EventInput): Occurrence {
    for (const key of [
      'repeat',
      'weekdays',
      'include_leap_month',
      'repeat_until',
      'reminders',
    ] as const) {
      if (input[key] !== undefined) {
        throw new PlannerError(`Không đổi ${key} cho riêng một lần được`);
      }
    }
    const { event } = at;
    const span = this.span(input, at);
    const text = (key: 'title' | 'note' | 'location') => {
      const value = tidy(input[key] ?? at[key]);
      return value === event[key] ? null : value;
    };
    if (input.title !== undefined && !tidy(input.title)) {
      throw new PlannerError('title không được trống');
    }
    const sameTime =
      span.allDay === at.allDay &&
      span.startAt.getTime() === at.startAt.getTime() &&
      span.endAt.getTime() === at.endAt.getTime();
    const old = this.exceptionById.get(exceptionId(event.id, at.originalDay));
    this.setException(at, {
      title: text('title'),
      note: text('note'),
      location: text('location'),
      startAt: sameTime ? (old?.startAt ?? null) : span.startAt.toISOString(),
      endAt: sameTime ? (old?.endAt ?? null) : span.endAt.toISOString(),
      allDay: sameTime ? (old?.allDay ?? null) : span.allDay,
    });
    const day = span.allDay
      ? dayOfDate(span.startAt)
      : wallTime(span.startAt, this.zone).day;
    return this.occurrencesOf(event, day, day).find(
      (o) => o.originalDay === at.originalDay,
    )!;
  }

  cancelOccurrence(at: Occurrence) {
    this.setException(at, { cancelled: true });
  }

  private setException(at: Occurrence, values: Partial<ExceptionData>) {
    const id = exceptionId(at.event.id, at.originalDay);
    const row: ExceptionData = {
      eventId: at.event.id,
      originalDate: dateOfDay(at.originalDay).toISOString(),
      cancelled: false,
      title: null,
      note: null,
      location: null,
      startAt: null,
      endAt: null,
      allDay: null,
      ...this.exceptionById.get(id),
      ...values,
    };
    this.exceptionById.set(id, row);
    const others = (this.exceptions.get(row.eventId) ?? []).filter(
      (x) => x.originalDate !== row.originalDate,
    );
    this.exceptions.set(row.eventId, [...others, row]);
    this.write('exception', id, row);
  }

  deleteEvent(event: EventData) {
    this.events.delete(event.id);
    this.write('event', event.id, event, true);
  }

  saveTask(input: TaskInput, old: TaskData | null = null): TaskData {
    const title = tidy(input.title ?? old?.title ?? '');
    if (!title) throw new PlannerError('Cần title');
    let dueAt = old?.dueAt ?? null;
    let dueAllDay = old?.dueAllDay ?? true;
    if (input.no_due) {
      if (input.due_date || input.due_time) {
        throw new PlannerError('no_due không đi cùng due_date, due_time');
      }
      dueAt = null;
      dueAllDay = true;
    } else if (input.due_date || input.due_time) {
      const before = dueAt && new Date(dueAt);
      const wall = before && !dueAllDay ? wallTime(before, this.zone) : null;
      const day = input.due_date
        ? parseDay(input.due_date)
        : (wall?.day ?? (before && dayOfDate(before)));
      if (typeof day !== 'number') throw new PlannerError('Cần due_date');
      const second = input.due_time ? parseTime(input.due_time) : wall?.second;
      dueAllDay = second === undefined;
      dueAt = (
        second === undefined
          ? dateOfDay(day)
          : instantOf(day, second, this.zone)
      ).toISOString();
    }
    const task: TaskData = {
      id: old?.id ?? randomUUID(),
      title,
      note: tidy(input.note ?? old?.note ?? ''),
      dueAt,
      dueAllDay,
      doneAt: old?.doneAt ?? null,
      priority: Number(input.important ?? (old?.priority ?? 0) > 0),
      createdAt: old?.createdAt ?? this.now.toISOString(),
    };
    this.tasks.set(task.id, task);
    this.write('task', task.id, task);
    if (input.reminders) {
      if (!dueAt && input.reminders.length > 0) {
        throw new PlannerError('Công việc không có hạn thì không nhắc được');
      }
      this.saveReminders('task', task.id, input.reminders, dueAllDay);
    } else if (!dueAt || (old && old.dueAllDay !== dueAllDay)) {
      // Lời nhắc cũ tính theo kiểu hạn cũ, để lại sẽ kêu sai giờ.
      this.setReminders('task', task.id, []);
    }
    return task;
  }

  setTaskDone(old: TaskData, done: boolean): TaskData {
    const doneAt = done ? (old.doneAt ?? this.now.toISOString()) : null;
    const task = { ...old, doneAt };
    this.tasks.set(task.id, task);
    this.write('task', task.id, task);
    return task;
  }

  deleteTask(task: TaskData) {
    this.tasks.delete(task.id);
    this.write('task', task.id, task, true);
  }

  base(event: EventData): Occurrence {
    return baseOccurrence(event, this.zone);
  }
}

export type { Planner };

/** Mở lịch của [userId], chạy [run], rồi ghi những gì đã đổi. */
export function withPlanner<T>(
  db: Db,
  userId: string,
  zone: string,
  run: (planner: Planner) => T,
): Promise<T> {
  return transaction(db, async (tx) => {
    const state = await lockUser(tx, userId);
    const { rows } = await tx.query<{
      kind: Kind;
      id: string;
      data: unknown;
    }>(
      `SELECT kind, id, data FROM records
       WHERE user_id = $1 AND deleted_at IS NULL ORDER BY seq`,
      [userId],
    );
    const planner = new Planner(rows, state.now, zone);
    const result = run(planner);
    if (planner.changes.size > 0) {
      await store(tx, userId, state, [...planner.changes.values()]);
    }
    return result;
  });
}
