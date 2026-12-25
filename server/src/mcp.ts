/** Các lệnh Claude dùng để đọc và sửa lịch. */
import {
  createMcpHandler,
  McpServer,
  type CallToolResult,
} from '@modelcontextprotocol/server';
import type { Context } from 'hono';
import * as z from 'zod';

import type { User } from './accounts.ts';
import type { Db } from './db.ts';
import {
  canChiOfDay,
  canChiOfMonth,
  canChiOfYear,
  dayOfDate,
  isoDay,
  lunarMonthLength,
  lunarToSolar,
  solarToLunar,
  weekdayOf,
  type Day,
} from './lunar.ts';
import { baseUrl, userOfAccess } from './oauth.ts';
import {
  instantOf,
  wallTime,
  type EventData,
  type Occurrence,
} from './occurrences.ts';
import {
  checkZone,
  choiceOf,
  describeReminder,
  parseDay,
  PlannerError,
  withPlanner,
  type Planner,
  type TaskData,
} from './planner.ts';

/** Claude chỉ đọc được chừng 150 nghìn chữ mỗi lần. */
const maxOutput = 60_000;

const weekdays = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ nhật',
];

function describeDay(day: Day) {
  const lunar = solarToLunar(day);
  return {
    date: isoDay(day),
    weekday: weekdays[weekdayOf(day) - 1],
    lunar:
      `${lunar.day}/${lunar.month}${lunar.leap ? ' nhuận' : ''} âm lịch, ` +
      `năm ${canChiOfYear(lunar.year)} (${lunar.year})`,
  };
}

const clock = (second: number) => {
  const two = (n: number) => String(n).padStart(2, '0');
  return `${two(Math.floor(second / 3600))}:${two(Math.floor(second / 60) % 60)}`;
};

function describeRepeat(event: EventData) {
  if (event.recurrenceType === 'none') return undefined;
  const choice = choiceOf(event);
  if (!choice) return { repeat: 'custom', rule: event.rrule };
  const { repeat, lunar } = choice;
  return {
    repeat,
    ...(repeat === 'weekly' && { weekdays: choice.weekdays }),
    ...(repeat === 'lunar_monthly' && { lunar_day: lunar!.day }),
    ...(repeat === 'lunar_yearly' && {
      lunar_date: lunar,
      include_leap_month: choice.includeLeap,
    }),
    ...(choice.until !== null && { repeat_until: isoDay(choice.until) }),
  };
}

function describeOccurrence(planner: Planner, o: Occurrence) {
  const end = o.lastDay === o.firstDay ? undefined : describeDay(o.lastDay);
  const wall = (at: Date) => clock(wallTime(at, planner.zone).second);
  const repeat = describeRepeat(o.event);
  return {
    id: o.event.id,
    title: o.title,
    start: describeDay(o.firstDay),
    ...(o.allDay
      ? { all_day: true }
      : { start_time: wall(o.startAt), end_time: wall(o.endAt) }),
    ...(end && { end }),
    ...(o.location && { location: o.location }),
    ...(o.note && { note: o.note }),
    ...repeat,
    reminders: planner
      .remindersOf(o.event.id)
      .map((minutes) => describeReminder(minutes, o.event.allDay)),
  };
}

function describeTask(planner: Planner, task: TaskData) {
  const due = task.dueAt === null ? null : new Date(task.dueAt);
  const wall = due && !task.dueAllDay ? wallTime(due, planner.zone) : null;
  return {
    id: task.id,
    title: task.title,
    done: task.doneAt !== null,
    ...(due && { due: describeDay(wall?.day ?? dayOfDate(due)) }),
    ...(wall && { due_time: clock(wall.second) }),
    ...(task.priority > 0 && { important: true }),
    ...(task.note && { note: task.note }),
    reminders: planner
      .remindersOf(task.id)
      .map((minutes) => describeReminder(minutes, task.dueAllDay)),
  };
}

/** Lấy tới khi đủ dài thì thôi. */
function fit<T>(items: T[]): { items: T[]; truncated: boolean } {
  let size = 0;
  const end = items.findIndex(
    (item) => (size += JSON.stringify(item).length) > maxOutput,
  );
  return end < 0
    ? { items, truncated: false }
    : { items: items.slice(0, Math.max(end, 1)), truncated: true };
}

/** Bỏ dấu để tìm "gio ong" cũng ra "Giỗ ông". */
const plain = (text: string) =>
  text
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/gi, 'd')
    .toLowerCase();

const date = z.string().max(10).describe('Ngày dương, dạng YYYY-MM-DD');
const time = z.string().max(5).describe('Giờ 24h, dạng HH:MM');
const id = z.string().min(1).max(200);
const timezone = z
  .string()
  .max(60)
  .optional()
  .describe('Tên múi giờ IANA. Bỏ trống là Asia/Ho_Chi_Minh.');
const text = (max: number) => z.string().max(max).optional();
const lunarDate = z.object({
  day: z.int().min(1).max(30),
  month: z.int().min(1).max(12),
  year: z.int().min(1899).max(2100).optional(),
  leap: z.boolean().optional().describe('true nếu là tháng nhuận'),
});
const reminders = z
  .array(
    z.object({
      minutes_before: z
        .int()
        .min(0)
        .max(40_000)
        .optional()
        .describe('Dùng cho mục có giờ'),
      days_before: z
        .int()
        .min(0)
        .max(60)
        .optional()
        .describe('Dùng cho mục cả ngày, đi với time'),
      time: time.optional(),
    }),
  )
  .max(10)
  .optional();

const eventFields = {
  start_date: date.optional(),
  lunar_date: lunarDate
    .optional()
    .describe(
      'Ngày bắt đầu theo ngày âm, thay cho start_date. Bỏ year thì lấy lần tới.',
    ),
  start_time: time.optional().describe('Bỏ trống là cả ngày. Dạng HH:MM.'),
  end_date: date.optional().describe('Ngày cuối, tính cả ngày đó'),
  end_time: time.optional().describe('Bỏ trống là một tiếng. Dạng HH:MM.'),
  all_day: z.boolean().optional(),
  location: text(1000),
  note: text(20_000),
  repeat: z
    .enum([
      'none',
      'daily',
      'weekly',
      'monthly',
      'yearly',
      'lunar_monthly',
      'lunar_yearly',
    ])
    .optional()
    .describe(
      'yearly là theo ngày dương (sinh nhật), lunar_yearly là theo ngày âm ' +
        '(giỗ), lunar_monthly là mỗi tháng âm (rằm, mùng 1)',
    ),
  weekdays: z
    .array(z.int().min(1).max(7))
    .max(7)
    .optional()
    .describe('Cho weekly: 1 là thứ Hai, 7 là Chủ nhật'),
  include_leap_month: z
    .boolean()
    .optional()
    .describe('Cho lunar_yearly: năm nhuận đúng tháng đó thì lặp cả hai tháng'),
  repeat_until: date.optional().describe('Ngày cuối còn lặp'),
  reminders,
  timezone,
};
const scope = z
  .enum(['one', 'all'])
  .optional()
  .describe(
    'Bắt buộc với sự kiện lặp: "one" chỉ lần vào occurrence_date, "all" mọi lần',
  );
const occurrence_date = date
  .optional()
  .describe('Ngày của lần muốn sửa khi scope là "one"');

const reads = { readOnlyHint: true, openWorldHint: false };
const adds = {
  readOnlyHint: false,
  destructiveHint: false,
  openWorldHint: false,
};
const changes = {
  readOnlyHint: false,
  destructiveHint: true,
  openWorldHint: false,
};

const instructions = `Lịch Ta là lịch cá nhân của người dùng, có ngày dương và ngày âm Việt Nam.
- Đừng tự tính ngày âm hay thứ trong tuần, dùng convert_date hoặc ngày trong kết quả.
- Muốn biết hôm nay là ngày nào thì xem today trong kết quả.
- Giỗ lặp theo ngày âm, sinh nhật theo ngày dương, trừ khi người dùng nói khác.
- Trước khi sửa hay xoá, tìm bằng search_events hoặc list_events để lấy id.
- Sự kiện lặp: nếu chưa rõ người dùng muốn đổi một lần hay mọi lần thì hỏi.
- Thay đổi hiện trên điện thoại sau lần đồng bộ kế tiếp.`;

function createServer(db: Db, user: User): McpServer {
  const server = new McpServer(
    { name: 'lich-ta', title: 'Lịch Ta', version: '1.0.0' },
    { instructions },
  );

  /** Chạy một lệnh; lỗi do yêu cầu sai thì báo cho Claude tự sửa. */
  async function answer(run: () => Promise<object>): Promise<CallToolResult> {
    try {
      return {
        content: [{ type: 'text', text: JSON.stringify(await run()) }],
      };
    } catch (error) {
      if (!(error instanceof PlannerError)) {
        console.error('mcp:', error);
        return {
          isError: true,
          content: [{ type: 'text', text: 'Máy chủ gặp lỗi, thử lại sau.' }],
        };
      }
      return {
        isError: true,
        content: [{ type: 'text', text: error.message }],
      };
    }
  }

  const withCalendar = (
    zone: string | undefined,
    run: (planner: Planner) => object,
  ) =>
    answer(async () => {
      const timezone = checkZone(zone);
      return withPlanner(db, user.id, timezone, (planner) => ({
        timezone,
        today: describeDay(planner.today),
        ...run(planner),
      }));
    });

  function range(from: string, to: string, max: number): [Day, Day] {
    const [first, last] = [parseDay(from), parseDay(to)];
    if (last < first) throw new PlannerError('to sớm hơn from');
    if (last - first >= max) {
      throw new PlannerError(`Mỗi lần xem nhiều nhất ${max} ngày`);
    }
    return [first, last];
  }

  /** Sự kiện vừa sửa, ở lần gần nhất từ hôm nay. */
  function nextOf(planner: Planner, event: EventData): Occurrence {
    const { today } = planner;
    return (
      planner.occurrencesOf(event, today, today + 800)[0] ?? planner.base(event)
    );
  }

  function needScope(event: EventData, scope: 'one' | 'all' | undefined) {
    if (event.recurrenceType === 'none') return 'all';
    if (!scope) {
      throw new PlannerError(
        'Sự kiện này lặp lại, cần scope là "one" hoặc "all"',
      );
    }
    return scope;
  }

  server.registerTool(
    'list_events',
    {
      title: 'Xem lịch',
      description:
        'Mọi sự kiện diễn ra trong khoảng ngày, kể cả các lần lặp. ' +
        'Nhiều nhất 366 ngày.',
      inputSchema: z.object({ from: date, to: date, timezone }),
      annotations: { title: 'Xem lịch', ...reads },
    },
    ({ from, to, timezone }) =>
      withCalendar(timezone, (planner) => {
        const [first, last] = range(from, to, 366);
        const { items, truncated } = fit(
          planner
            .occurrences(first, last)
            .map((o) => describeOccurrence(planner, o)),
        );
        return {
          events: items,
          ...(truncated && {
            truncated: `Còn nữa, xem tiếp từ ${items.at(-1)!.start.date}`,
          }),
        };
      }),
  );

  server.registerTool(
    'search_events',
    {
      title: 'Tìm sự kiện',
      description:
        'Tìm theo chữ trong tên, địa điểm, ghi chú; không cần gõ dấu. ' +
        'Mỗi sự kiện hiện một lần, ở lần diễn ra gần nhất từ hôm nay.',
      inputSchema: z.object({
        query: z.string().min(1).max(200),
        timezone,
      }),
      annotations: { title: 'Tìm sự kiện', ...reads },
    },
    ({ query, timezone }) =>
      withCalendar(timezone, (planner) => {
        const words = plain(query).split(/\s+/).filter(Boolean);
        const found = [...planner.events.values()]
          .map((event) => nextOf(planner, event))
          .filter((o) => {
            const text = plain(
              [o.title, o.location, o.note, o.event.title].join(' '),
            );
            return words.every((word) => text.includes(word));
          })
          // Sắp tới đứng trước, rồi tới những cái đã qua, mới nhất trước.
          .sort((a, b) => {
            const past = (o: Occurrence) => Number(o.lastDay < planner.today);
            return (
              past(a) - past(b) ||
              (past(a) ? b.firstDay - a.firstDay : a.firstDay - b.firstDay)
            );
          });
        const { items, truncated } = fit(
          found.map((o) => describeOccurrence(planner, o)),
        );
        return {
          events: items,
          ...(truncated && { truncated: 'Còn nữa, tìm bằng chữ cụ thể hơn' }),
        };
      }),
  );

  server.registerTool(
    'create_event',
    {
      title: 'Thêm sự kiện',
      description:
        'Thêm một sự kiện. Cần start_date hoặc lunar_date. Bỏ trống repeat thì ' +
        'tên bắt đầu bằng "Giỗ" tự lặp theo ngày âm, "Sinh nhật" theo ngày ' +
        'dương, còn lại không lặp. Bỏ trống reminders thì mục có giờ nhắc ' +
        'trước 15 phút, giỗ và sinh nhật nhắc trước 1 ngày lúc 08:00.',
      inputSchema: z.object({
        title: z.string().min(1).max(500),
        ...eventFields,
      }),
      annotations: { title: 'Thêm sự kiện', ...adds },
    },
    ({ timezone, ...input }) =>
      withCalendar(timezone, (planner) => ({
        created: describeOccurrence(
          planner,
          planner.base(planner.saveEvent(input)),
        ),
      })),
  );

  server.registerTool(
    'update_event',
    {
      title: 'Sửa sự kiện',
      description:
        'Sửa sự kiện, chỉ gửi những gì cần đổi. Với scope "all", start_date ' +
        'là ngày bắt đầu của cả chuỗi. reminders thay toàn bộ lời nhắc cũ.',
      inputSchema: z.object({
        id,
        scope,
        occurrence_date,
        title: text(500),
        ...eventFields,
      }),
      annotations: { title: 'Sửa sự kiện', ...changes },
    },
    ({ id, scope, occurrence_date, timezone, ...input }) =>
      withCalendar(timezone, (planner) => {
        const event = planner.event(id);
        const updated =
          needScope(event, scope) === 'one' && event.recurrenceType !== 'none'
            ? planner.saveOccurrence(
                planner.occurrenceOn(event, occurrence_date),
                input,
              )
            : nextOf(planner, planner.saveEvent(input, event));
        return { updated: describeOccurrence(planner, updated) };
      }),
  );

  server.registerTool(
    'delete_event',
    {
      title: 'Xoá sự kiện',
      description: 'Xoá sự kiện, hoặc bỏ riêng một lần của sự kiện lặp.',
      inputSchema: z.object({ id, scope, occurrence_date, timezone }),
      annotations: { title: 'Xoá sự kiện', ...changes },
    },
    ({ id, scope, occurrence_date, timezone }) =>
      withCalendar(timezone, (planner) => {
        const event = planner.event(id);
        if (
          needScope(event, scope) === 'one' &&
          event.recurrenceType !== 'none'
        ) {
          const at = planner.occurrenceOn(event, occurrence_date);
          const deleted = describeOccurrence(planner, at);
          planner.cancelOccurrence(at);
          return { deleted_one: deleted };
        }
        const deleted = describeOccurrence(planner, nextOf(planner, event));
        planner.deleteEvent(event);
        return { deleted };
      }),
  );

  server.registerTool(
    'list_tasks',
    {
      title: 'Xem công việc',
      description: 'Công việc chưa làm, gần hạn trước.',
      inputSchema: z.object({
        include_done: z.boolean().optional(),
        due_before: date.optional().describe('Chỉ lấy việc có hạn tới ngày này'),
        timezone,
      }),
      annotations: { title: 'Xem công việc', ...reads },
    },
    ({ include_done, due_before, timezone }) =>
      withCalendar(timezone, (planner) => {
        const last = due_before === undefined ? null : parseDay(due_before);
        const due = (task: TaskData) => task.dueAt ?? '9999';
        const tasks = [...planner.tasks.values()]
          .filter((task) => include_done || task.doneAt === null)
          .sort(
            (a, b) =>
              due(a).localeCompare(due(b)) ||
              b.priority - a.priority ||
              a.createdAt.localeCompare(b.createdAt),
          )
          .map((task) => describeTask(planner, task))
          .filter(
            (task) =>
              last === null || (task.due && parseDay(task.due.date) <= last),
          );
        const { items, truncated } = fit(tasks);
        return { tasks: items, ...(truncated && { truncated: 'Còn nữa' }) };
      }),
  );

  const taskFields = {
    due_date: date.optional().describe('Hạn, dạng YYYY-MM-DD'),
    due_time: time.optional().describe('Giờ hạn nếu có, dạng HH:MM'),
    important: z.boolean().optional(),
    note: text(20_000),
    reminders,
    timezone,
  };

  server.registerTool(
    'create_task',
    {
      title: 'Thêm công việc',
      description: 'Thêm một việc cần làm, có hạn hoặc không.',
      inputSchema: z.object({
        title: z.string().min(1).max(500),
        ...taskFields,
      }),
      annotations: { title: 'Thêm công việc', ...adds },
    },
    ({ timezone, ...input }) =>
      withCalendar(timezone, (planner) => ({
        created: describeTask(planner, planner.saveTask(input)),
      })),
  );

  server.registerTool(
    'update_task',
    {
      title: 'Sửa công việc',
      description: 'Sửa một việc, chỉ gửi những gì cần đổi.',
      inputSchema: z.object({
        id,
        title: text(500),
        no_due: z.boolean().optional().describe('true để bỏ hạn'),
        ...taskFields,
      }),
      annotations: { title: 'Sửa công việc', ...changes },
    },
    ({ id, timezone, ...input }) =>
      withCalendar(timezone, (planner) => ({
        updated: describeTask(
          planner,
          planner.saveTask(input, planner.task(id)),
        ),
      })),
  );

  server.registerTool(
    'complete_task',
    {
      title: 'Đánh dấu làm xong',
      description: 'Đánh dấu một việc đã xong, hoặc chưa xong với done false.',
      inputSchema: z.object({ id, done: z.boolean().optional(), timezone }),
      annotations: { title: 'Đánh dấu làm xong', ...adds },
    },
    ({ id, done, timezone }) =>
      withCalendar(timezone, (planner) => ({
        updated: describeTask(
          planner,
          planner.setTaskDone(planner.task(id), done ?? true),
        ),
      })),
  );

  server.registerTool(
    'delete_task',
    {
      title: 'Xoá công việc',
      description: 'Xoá hẳn một việc. Làm xong thì dùng complete_task.',
      inputSchema: z.object({ id, timezone }),
      annotations: { title: 'Xoá công việc', ...changes },
    },
    ({ id, timezone }) =>
      withCalendar(timezone, (planner) => {
        const task = planner.task(id);
        const deleted = describeTask(planner, task);
        planner.deleteTask(task);
        return { deleted };
      }),
  );

  server.registerTool(
    'find_free_time',
    {
      title: 'Tìm giờ trống',
      description:
        'Các khoảng trống đủ dài, nhiều nhất 31 ngày. Sự kiện cả ngày không ' +
        'tính là bận nhưng được kể riêng trong all_day_events.',
      inputSchema: z.object({
        from: date,
        to: date,
        duration_minutes: z.int().min(5).max(1440),
        day_start: time.optional().describe('Bỏ trống là 08:00'),
        day_end: time.optional().describe('Bỏ trống là 22:00'),
        timezone,
      }),
      annotations: { title: 'Tìm giờ trống', ...reads },
    },
    ({ from, to, duration_minutes, day_start, day_end, timezone }) =>
      withCalendar(timezone, (planner) => {
        const [first, last] = range(from, to, 31);
        const [opens, closes] = [day_start ?? '08:00', day_end ?? '22:00'].map(
          (text) => {
            const [hour, minute] = text.split(':').map(Number);
            const second = hour! * 3600 + minute! * 60;
            if (!/^\d\d:\d\d$/.test(text) || second > 86_400 || minute! > 59) {
              throw new PlannerError(`Giờ "${text}" sai, cần dạng HH:MM`);
            }
            return second;
          },
        );
        if (closes! <= opens!) {
          throw new PlannerError('day_end phải sau day_start');
        }
        const all = planner.occurrences(first, last);
        const busy = all
          .filter((o) => !o.allDay)
          .sort((a, b) => a.startAt.getTime() - b.startAt.getTime());
        const free: object[] = [];
        for (let day = first; day <= last; day++) {
          const end = instantOf(day, closes!, planner.zone).getTime();
          let start = Math.max(
            instantOf(day, opens!, planner.zone).getTime(),
            // Hôm nay thì bỏ phần đã qua, làm tròn lên năm phút.
            Math.ceil(planner.now.getTime() / 300_000) * 300_000,
          );
          const add = (until: number) => {
            if (until - start < duration_minutes * 60_000) return;
            const wall = (at: number) =>
              at === end
                ? clock(closes!)
                : clock(wallTime(new Date(at), planner.zone).second);
            free.push({
              ...describeDay(day),
              start_time: wall(start),
              end_time: wall(until),
            });
          };
          for (const o of busy) {
            if (o.startAt.getTime() >= end) break;
            if (o.endAt.getTime() <= start) continue;
            add(o.startAt.getTime());
            start = Math.max(start, o.endAt.getTime());
          }
          add(end);
        }
        return {
          free,
          all_day_events: all
            .filter((o) => o.allDay)
            .map((o) => ({ title: o.title, start: describeDay(o.firstDay) })),
        };
      }),
  );

  server.registerTool(
    'convert_date',
    {
      title: 'Đổi ngày âm dương',
      description:
        'Đổi ngày dương sang âm hoặc ngược lại, kèm thứ và can chi. Gửi một ' +
        'trong solar_date và lunar_date. Bỏ year ở lunar_date thì lấy lần tới.',
      inputSchema: z.object({
        solar_date: date.optional(),
        lunar_date: lunarDate.optional(),
      }),
      annotations: { title: 'Đổi ngày âm dương', ...reads },
    },
    ({ solar_date, lunar_date }) =>
      answer(async () => {
        if (!solar_date === !lunar_date) {
          throw new PlannerError('Gửi một trong solar_date và lunar_date');
        }
        const zone = checkZone();
        const today = wallTime(new Date(), zone).day;
        let day: Day | null;
        if (solar_date) day = parseDay(solar_date);
        else {
          const { day: d, month, leap = false, year } = lunar_date!;
          const thisYear = solarToLunar(today).year;
          const years = year ? [year] : [0, 1, 2].map((n) => thisYear + n);
          day =
            years
              .map((year) => lunarToSolar({ day: d, month, year, leap }))
              .find((found) => found !== null && (year || found >= today)) ??
            null;
          if (day === null) {
            throw new PlannerError(
              'Ngày âm này không có thật: tháng đó chỉ có 29 ngày, hoặc năm ' +
                'đó không nhuận tháng này. Thử ngày 29 hoặc leap false.',
            );
          }
        }
        const lunar = solarToLunar(day);
        return {
          timezone: zone,
          today: describeDay(today),
          ...describeDay(day),
          lunar_date: lunar,
          lunar_month_days: lunarMonthLength(day),
          can_chi: {
            day: canChiOfDay(day),
            month: canChiOfMonth(lunar),
            year: canChiOfYear(lunar.year),
          },
          days_from_today: day - today,
        };
      }),
  );

  return server;
}

export function mcpRoute(db: Db) {
  const handler = createMcpHandler(
    ({ authInfo }) => createServer(db, authInfo!.extra!.user as User),
    { onerror: (error) => console.error('mcp:', error.message) },
  );
  return async (c: Context) => {
    const token = /^Bearer ([\w-]{43})$/.exec(
      c.req.header('Authorization') ?? '',
    )?.[1];
    const user = token ? await userOfAccess(db, token) : null;
    if (!token || !user) {
      const metadata = `${baseUrl(c)}/.well-known/oauth-protected-resource/mcp`;
      c.header(
        'WWW-Authenticate',
        `Bearer resource_metadata="${metadata}", scope="calendar"` +
          (token ? ', error="invalid_token"' : ''),
      );
      return c.json({ error: 'signed_out' }, 401);
    }
    return handler.fetch(c.req.raw, {
      authInfo: { token, clientId: 'claude', scopes: ['calendar'], extra: { user } },
    });
  };
}
