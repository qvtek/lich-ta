/**
 * Tính các lần diễn ra của sự kiện. Chép từ app/lib/recurrence/ và
 * app/lib/data/occurrence.dart, phải khớp shared/occurrence-test-vectors.json.
 */
import rrulePackage from 'rrule';

import {
  dateOfDay,
  dayFrom,
  dayOfDate,
  lunarMonthLength,
  solarToLunar,
  type Day,
  type LunarDate,
} from './lunar.ts';

const { RRule } = rrulePackage;

export const defaultZone = 'Asia/Ho_Chi_Minh';

/** Sự kiện đúng như app lưu và gửi lên. Giờ là chuỗi ISO, UTC. */
export interface EventData {
  id: string;
  title: string;
  note: string;
  location: string;
  /** Cả ngày thì là 0 giờ UTC mang đúng ngày trên lịch. */
  startAt: string;
  /** Cả ngày thì là ngày kế sau ngày cuối. */
  endAt: string;
  allDay: boolean;
  timezone: string;
  calendarId: string;
  recurrenceType: 'none' | 'solar' | 'lunar';
  rrule: string | null;
  lunarDay: number | null;
  lunarMonth: number | null;
  lunarLeap: boolean | null;
  lunarFreq: 'monthly' | 'yearly' | null;
  lunarIncludeLeap: boolean;
  lunarUntil: string | null;
  createdAt: string;
}

/** Một lần bị bỏ hoặc sửa riêng. null là giữ như sự kiện gốc. */
export interface ExceptionData {
  eventId: string;
  originalDate: string;
  cancelled: boolean;
  title: string | null;
  note: string | null;
  location: string | null;
  startAt: string | null;
  endAt: string | null;
  allDay: boolean | null;
}

export interface Occurrence {
  event: EventData;
  /** Ngày theo quy tắc lặp, trước khi bị sửa riêng. */
  originalDay: Day;
  title: string;
  note: string;
  location: string;
  allDay: boolean;
  startAt: Date;
  endAt: Date;
  /** Ngày đầu và ngày cuối, theo múi giờ đang xem. */
  firstDay: Day;
  lastDay: Day;
}

const formats = new Map<string, Intl.DateTimeFormat>();

function formatOf(zone: string): Intl.DateTimeFormat {
  let format = formats.get(zone);
  if (!format) {
    format = new Intl.DateTimeFormat('en-US', {
      timeZone: zone,
      hourCycle: 'h23',
      year: 'numeric',
      month: 'numeric',
      day: 'numeric',
      hour: 'numeric',
      minute: 'numeric',
      second: 'numeric',
    });
    formats.set(zone, format);
  }
  return format;
}

export function isZone(zone: string): boolean {
  try {
    formatOf(zone);
    return true;
  } catch {
    return false;
  }
}

/** Tên múi giờ lạ thì coi như giờ Việt Nam. */
const knownZone = (zone: string) => (isZone(zone) ? zone : defaultZone);

/** Giờ trên đồng hồ ở [zone]: ngày, và số giây từ 0 giờ. */
export function wallTime(at: Date, zone: string): { day: Day; second: number } {
  const parts: Record<string, number> = {};
  for (const { type, value } of formatOf(zone).formatToParts(at)) {
    parts[type] = Number(value);
  }
  return {
    day: dayFrom(parts.year!, parts.month!, parts.day!),
    second: parts.hour! * 3600 + parts.minute! * 60 + parts.second!,
  };
}

/** Ngược lại với [wallTime]. */
export function instantOf(day: Day, second: number, zone: string): Date {
  const wall = dateOfDay(day).getTime() + second * 1000;
  const offset = (time: number) => {
    const seen = wallTime(new Date(time), zone);
    return dateOfDay(seen.day).getTime() + seen.second * 1000 - time;
  };
  const guess = wall - offset(wall);
  return new Date(wall - offset(guess));
}

/** Ngày gốc của sự kiện theo múi giờ của chính nó. */
export const ruleStartDay = (event: EventData): Day =>
  event.allDay
    ? dayOfDate(new Date(event.startAt))
    : wallTime(new Date(event.startAt), knownZone(event.timezone)).day;

/** Các ngày lặp trong [from] đến hết [to], không sớm hơn ngày gốc. */
export function ruleDays(event: EventData, from: Day, to: Day): Day[] {
  const start = ruleStartDay(event);
  if (to < start) return [];
  const first = Math.max(from, start);
  if (event.recurrenceType === 'solar') {
    const options = RRule.parseString(event.rrule!.replace(/^RRULE:/, ''));
    if (options.freq === undefined || options.freq > RRule.DAILY) {
      throw new Error('Không lặp theo giờ');
    }
    return new RRule({ ...options, dtstart: dateOfDay(start) })
      .between(dateOfDay(first), dateOfDay(to), true)
      .map(dayOfDate);
  }
  const until = event.lunarUntil && dayOfDate(new Date(event.lunarUntil));
  const last = typeof until === 'number' ? Math.min(until, to) : to;
  const days: Day[] = [];
  if (last < first) return days;
  let monthStart = first + 1 - solarToLunar(first).day;
  while (monthStart <= last) {
    const length = lunarMonthLength(monthStart);
    const next = monthStart + length;
    if (lunarMatches(event, solarToLunar(monthStart), solarToLunar(next))) {
      // Tháng thiếu không có ngày 30 thì lùi về 29.
      const day = monthStart + Math.min(event.lunarDay!, length) - 1;
      if (day >= first && day <= last) days.push(day);
    }
    monthStart = next;
  }
  return days;
}

function lunarMatches(event: EventData, current: LunarDate, next: LunarDate) {
  if (event.lunarFreq === 'monthly') return true;
  if (current.month !== event.lunarMonth) return false;
  if (event.lunarIncludeLeap) return true;
  const isLeap = event.lunarLeap ?? false;
  if (current.leap) return isLeap;
  // Tháng nhuận nằm ngay sau tháng thường cùng số.
  return !isLeap || !(next.leap && next.month === event.lunarMonth);
}

/** Lần gốc, đúng như lưu trong sự kiện. */
export const baseOccurrence = (event: EventData, zone: string): Occurrence =>
  occurrence(
    event,
    ruleStartDay(event),
    undefined,
    new Date(event.startAt),
    new Date(event.endAt),
    event.allDay,
    zone,
  );

function occurrence(
  event: EventData,
  originalDay: Day,
  change: ExceptionData | undefined,
  startAt: Date,
  endAt: Date,
  allDay: boolean,
  zone: string,
): Occurrence {
  const firstDay = allDay ? dayOfDate(startAt) : wallTime(startAt, zone).day;
  const lastDay = allDay
    ? dayOfDate(endAt) - 1
    : endAt <= startAt
      ? firstDay
      : // Kết thúc đúng nửa đêm thì không tính sang ngày sau.
        wallTime(new Date(endAt.getTime() - 1), zone).day;
  return {
    event,
    originalDay,
    title: change?.title ?? event.title,
    note: change?.note ?? event.note,
    location: change?.location ?? event.location,
    allDay,
    startAt,
    endAt,
    firstDay,
    lastDay,
  };
}

/** Các lần diễn ra chạm vào các ngày từ [first] đến hết [last] ở [zone]. */
export function expandEvent(
  event: EventData,
  exceptions: ExceptionData[],
  first: Day,
  last: Day,
  zone: string,
): Occurrence[] {
  const touches = (o: Occurrence) => o.firstDay <= last && o.lastDay >= first;
  if (event.recurrenceType === 'none') {
    return [baseOccurrence(event, zone)].filter(touches);
  }
  const changes = new Map(
    exceptions.map((x) => [dayOfDate(new Date(x.originalDate)), x]),
  );
  const startAt = new Date(event.startAt);
  const length = new Date(event.endAt).getTime() - startAt.getTime();
  const eventZone = knownZone(event.timezone);
  const { second } = wallTime(startAt, eventZone);
  const result: Occurrence[] = [];

  // Lùi thêm độ dài sự kiện và một ngày lệch múi giờ, rồi lọc lại.
  const back = Math.floor(length / 86_400_000) + 2;
  for (const day of ruleDays(event, first - back, last + 1)) {
    const change = changes.get(day);
    if (change && (change.cancelled || change.startAt)) continue;
    // Giữ nguyên giờ trên đồng hồ ở múi giờ của sự kiện.
    const start = event.allDay
      ? dateOfDay(day)
      : instantOf(day, second, eventZone);
    const end = new Date(start.getTime() + length);
    result.push(
      occurrence(event, day, change, start, end, event.allDay, zone),
    );
  }
  // Lần bị dời có thể rơi vào khoảng đang xem dù ngày gốc nằm ngoài.
  for (const [day, change] of changes) {
    if (change.cancelled || !change.startAt) continue;
    result.push(
      occurrence(
        event,
        day,
        change,
        new Date(change.startAt),
        new Date(change.endAt!),
        change.allDay ?? event.allDay,
        zone,
      ),
    );
  }
  return result.filter(touches);
}
