import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import {
  Client,
  StreamableHTTPClientTransport,
} from '@modelcontextprotocol/client';

import { dayOfDate, isoDay, lunarToSolar, solarToLunar } from '../src/lunar.ts';
import { connect } from './claude.ts';
import { host, testServer } from './helpers.ts';

const { ctx, call, request: send, person } = testServer();

/** Người mới đã nối Claude, dùng thư viện MCP chính thức thay cho Claude. */
async function claude() {
  const someone = await person();
  const { access_token } = await connect(send, someone.username);
  const client = new Client({ name: 'thu', version: '1' });
  await client.connect(
    new StreamableHTTPClientTransport(new URL(`https://${host}/mcp`), {
      requestInit: { headers: { Authorization: `Bearer ${access_token}` } },
      fetch: async (url, init) => {
        const { pathname } = new URL(String(url));
        const headers = Object.fromEntries(new Headers(init?.headers));
        return send(pathname, { ...init, headers } as RequestInit);
      },
    }),
  );
  const run = async (name: string, args: object) => {
    const result = (await client.callTool({
      name,
      arguments: args as Record<string, unknown>,
    })) as { isError?: boolean; content: { text: string }[] };
    return { failed: result.isError === true, text: result.content[0]!.text };
  };
  return {
    ...someone,
    client,
    /** Chạy một lệnh phải thành công. */
    async ok(name: string, args: object = {}) {
      const { failed, text } = await run(name, args);
      assert.equal(failed, false, text);
      return JSON.parse(text);
    },
    /** Chạy một lệnh phải bị từ chối, trả về câu báo. */
    async fails(name: string, args: object) {
      const { failed, text } = await run(name, args);
      assert.equal(failed, true, text);
      return text;
    },
    /** Những gì điện thoại nhận được khi đồng bộ. */
    async records(kind: string) {
      const { json } = await call(
        '/v1/sync',
        { since: '', changes: [] },
        someone.token,
      );
      return (json.changes as any[]).filter((c) => c.kind === kind);
    },
  };
}

const days = (result: any) => result.events.map((e: any) => e.start.date);
const today = dayOfDate(new Date(Date.now() + 7 * 3_600_000));

test('Các lệnh có đủ nhãn chỉ đọc, xoá, và tên tiếng Việt', async () => {
  const { client } = await claude();
  const { tools } = await client.listTools();
  const names = (check: (hints: any) => boolean) =>
    tools
      .filter((tool) => check(tool.annotations))
      .map((tool) => tool.name)
      .sort();
  assert.deepEqual(
    names((h) => h.readOnlyHint),
    ['convert_date', 'find_free_time', 'list_events', 'list_tasks', 'search_events'],
  );
  assert.deepEqual(
    names((h) => h.destructiveHint),
    ['delete_event', 'delete_task', 'update_event', 'update_task'],
  );
  assert.equal(tools.length, 12);
  for (const tool of tools) assert.ok(tool.title && tool.description);
});

test('Đổi ngày âm dương', async () => {
  const { ok, fails } = await claude();
  const christmas = await ok('convert_date', { solar_date: '2026-12-25' });
  assert.equal(christmas.weekday, 'Thứ Sáu');
  assert.deepEqual(christmas.lunar_date, {
    day: 17,
    month: 11,
    year: 2026,
    leap: false,
  });
  assert.deepEqual(christmas.can_chi, {
    day: 'Quý Dậu',
    month: 'Canh Tý',
    year: 'Bính Ngọ',
  });
  const tet = { day: 1, month: 1, year: 2027 };
  assert.equal(
    (await ok('convert_date', { lunar_date: tet })).date,
    '2027-02-06',
  );
  const next = await ok('convert_date', { lunar_date: { day: 1, month: 1 } });
  assert.ok(next.days_from_today >= 0 && next.days_from_today < 385);

  const leap = { day: 1, month: 6, year: 2026, leap: true };
  assert.match(await fails('convert_date', { lunar_date: leap }), /không có thật/);
  assert.match(await fails('convert_date', { solar_date: '2026-02-30' }), /không có thật/);
  assert.match(await fails('convert_date', {}), /Gửi một trong/);
});

test('Thêm giỗ, sinh nhật, họp: đúng dạng app lưu, đúng lời nhắc', async () => {
  const { ok, records } = await claude();
  const gio = await ok('create_event', {
    title: 'Giỗ ông nội',
    lunar_date: { day: 17, month: 11, year: 2026 },
  });
  assert.equal(gio.created.start.date, '2026-12-25');
  assert.equal(gio.created.repeat, 'lunar_yearly');
  assert.deepEqual(gio.created.reminders, [{ days_before: 1, time: '08:00' }]);
  const birthday = await ok('create_event', {
    title: 'Sinh nhật mẹ',
    start_date: '2026-05-12',
  });
  assert.equal(birthday.created.repeat, 'yearly');
  assert.deepEqual(birthday.created.reminders, [
    { days_before: 1, time: '08:00' },
  ]);
  const meeting = await ok('create_event', {
    title: 'Họp\0',
    start_date: '2026-12-28',
    start_time: '09:00',
    note: 'Mang giấy tờ',
  });
  assert.equal(meeting.created.end_time, '10:00');
  assert.deepEqual(meeting.created.reminders, [{ minutes_before: 15 }]);

  const list = await ok('list_events', { from: '2027-01-01', to: '2027-12-31' });
  assert.deepEqual(days(list), ['2027-05-12', '2027-12-14']);

  const vectors = JSON.parse(
    readFileSync(
      new URL('../../shared/occurrence-test-vectors.json', import.meta.url),
      'utf8',
    ),
  );
  const rows = await records('event');
  assert.equal(rows.length, 3);
  for (const { data } of rows) {
    assert.deepEqual(
      Object.keys(data).sort(),
      Object.keys(vectors[0].event).sort(),
    );
  }
  const stored = rows.find((r) => r.data.title === 'Họp').data;
  assert.equal(stored.startAt, '2026-12-28T02:00:00.000Z');
  assert.equal(stored.timezone, 'Asia/Ho_Chi_Minh');
  assert.equal(stored.calendarId, 'default');
  const day = rows.find((r) => r.data.title === 'Giỗ ông nội').data;
  assert.deepEqual(
    [day.startAt, day.endAt, day.lunarDay, day.lunarMonth, day.lunarFreq],
    ['2026-12-25T00:00:00.000Z', '2026-12-26T00:00:00.000Z', 17, 11, 'yearly'],
  );
  const reminders = (await records('reminder')).map((r) => r.data.minutesBefore);
  assert.deepEqual(reminders.sort(), [15, 960, 960].sort());
});

test('Ngày âm không ghi năm thì lấy lần tới, kể cả ngày 30', async () => {
  const { ok, records } = await claude();
  const { created } = await ok('create_event', {
    title: 'Giỗ bà',
    lunar_date: { day: 30, month: 1 },
  });
  const day = dayOfDate(new Date(created.start.date));
  assert.ok(day >= today && day < today + 400);
  assert.ok([29, 30].includes(solarToLunar(day).day));
  assert.equal(solarToLunar(day).month, 1);
  assert.equal((await records('event'))[0].data.lunarDay, 30);
});

test('Sửa và xoá một lần hay mọi lần của sự kiện lặp', async () => {
  const { ok, fails, records } = await claude();
  const { created } = await ok('create_event', {
    title: 'Học đàn',
    start_date: '2027-03-01',
    start_time: '18:00',
    end_time: '19:30',
    repeat: 'weekly',
    weekdays: [1, 4],
  });
  const { id } = created;
  const march = { from: '2027-03-01', to: '2027-03-14' };
  assert.deepEqual(days(await ok('list_events', march)), [
    '2027-03-01',
    '2027-03-04',
    '2027-03-08',
    '2027-03-11',
  ]);
  assert.match(await fails('update_event', { id, title: 'X' }), /cần scope/);
  assert.match(await fails('delete_event', { id }), /cần scope/);
  const one = { id, scope: 'one' };
  assert.match(await fails('delete_event', one), /occurrence_date/);
  assert.match(
    await fails('delete_event', { ...one, occurrence_date: '2027-03-02' }),
    /Không có lần nào/,
  );

  await ok('delete_event', { ...one, occurrence_date: '2027-03-04' });
  const moved = await ok('update_event', {
    ...one,
    occurrence_date: '2027-03-08',
    start_date: '2027-03-09',
    start_time: '20:00',
    title: 'Học bù',
  });
  assert.equal(moved.updated.end_time, '21:30');
  // Sửa tiếp lần đã dời: gọi theo ngày đang hiện.
  await ok('update_event', {
    ...one,
    occurrence_date: '2027-03-09',
    location: 'Nhà thầy',
  });
  const list = await ok('list_events', march);
  assert.deepEqual(days(list), ['2027-03-01', '2027-03-09', '2027-03-11']);
  assert.equal(list.events[1].title, 'Học bù');
  assert.equal(list.events[1].start_time, '20:00');
  assert.equal(list.events[1].location, 'Nhà thầy');
  assert.equal((await records('exception')).length, 2);

  // Chỉ sửa chữ cho mọi lần thì giữ các lần sửa riêng.
  await ok('update_event', { id, scope: 'all', title: 'Học guitar' });
  assert.equal((await ok('list_events', march)).events.length, 3);
  // Dời cả chuỗi từ thứ Hai sang thứ Ba: thứ Năm giữ nguyên, lần riêng bỏ.
  await ok('update_event', { id, scope: 'all', start_date: '2027-03-02' });
  assert.deepEqual(days(await ok('list_events', march)), [
    '2027-03-02',
    '2027-03-04',
    '2027-03-09',
    '2027-03-11',
  ]);
  assert.ok((await records('exception')).every((r) => r.deletedAt));

  await ok('delete_event', { id, scope: 'all' });
  assert.deepEqual(days(await ok('list_events', march)), []);
  const [event] = await records('event');
  assert.ok(event.deletedAt);
  assert.match(await fails('update_event', { id, title: 'X' }), /Không có sự kiện/);
});

test('Dời giỗ, đổi kiểu lặp, đặt ngày cuối', async () => {
  const { ok, fails, records } = await claude();
  const { created } = await ok('create_event', {
    title: 'Giỗ cụ',
    lunar_date: { day: 10, month: 3, year: 2027 },
  });
  const all = { id: created.id, scope: 'all' };
  const data = async () => (await records('event'))[0].data;
  await ok('update_event', {
    ...all,
    lunar_date: { day: 12, month: 3, year: 2027 },
  });
  assert.equal((await data()).lunarDay, 12);
  assert.equal(
    (await data()).startAt.slice(0, 10),
    isoDay(lunarToSolar({ day: 12, month: 3, year: 2027, leap: false })!),
  );
  await ok('update_event', { ...all, repeat_until: '2028-12-31' });
  const list = await ok('list_events', { from: '2028-01-01', to: '2028-12-31' });
  assert.equal(list.events[0].repeat_until, '2028-12-31');
  assert.equal(list.events[0].repeat, 'lunar_yearly');
  assert.deepEqual(
    days(await ok('list_events', { from: '2029-01-01', to: '2029-12-31' })),
    [],
  );
  assert.match(
    await fails('update_event', { ...all, repeat_until: '2020-01-01' }),
    /sớm hơn/,
  );
  await ok('update_event', { ...all, repeat: 'none' });
  const plain = await data();
  assert.equal(plain.recurrenceType, 'none');
  assert.equal(plain.lunarDay, null);
});

test('Quy tắc nhập từ app khác: sửa tên được, không làm hỏng quy tắc', async () => {
  const { ok, fails, records, token } = await claude();
  const { created } = await ok('create_event', {
    title: 'Họp tháng',
    start_date: '2027-01-29',
    start_time: '09:00',
    repeat: 'monthly',
  });
  const [row] = await records('event');
  const rrule = 'RRULE:FREQ=MONTHLY;BYDAY=-1FR;COUNT=10';
  await call(
    '/v1/sync',
    {
      since: '',
      changes: [
        {
          ...row,
          updatedAt: new Date().toISOString(),
          data: { ...row.data, rrule },
        },
      ],
    },
    token,
  );
  const all = { id: created.id, scope: 'all' };
  await ok('update_event', { ...all, title: 'Họp cuối tháng' });
  const [after] = await records('event');
  assert.equal(after.data.rrule, rrule);
  assert.equal(after.data.title, 'Họp cuối tháng');
  assert.match(
    await fails('update_event', { ...all, start_time: '10:00' }),
    /quy tắc lặp nhập từ app khác/,
  );
  const seen = await ok('list_events', { from: '2027-02-01', to: '2027-03-31' });
  assert.deepEqual(days(seen), ['2027-02-26', '2027-03-26']);
  assert.equal(seen.events[0].repeat, 'custom');
});

test('Tìm không dấu, sắp tới đứng trước', async () => {
  const { ok } = await claude();
  await ok('create_event', { title: 'Khám răng cũ', start_date: '2020-01-05' });
  await ok('create_event', {
    title: 'Khám răng',
    start_date: isoDay(today + 5),
    location: 'Đống Đa',
  });
  const titles = async (query: string) =>
    (await ok('search_events', { query })).events.map((e: any) => e.title);
  assert.deepEqual(await titles('kham rang'), ['Khám răng', 'Khám răng cũ']);
  assert.deepEqual(await titles('dong da KHÁM'), ['Khám răng']);
  assert.deepEqual(await titles('không có'), []);
});

test('Công việc: thêm, sửa hạn, xong, xoá', async () => {
  const { ok, fails, records } = await claude();
  const { created } = await ok('create_task', {
    title: 'Đóng tiền điện',
    due_date: '2027-01-10',
    reminders: [{ days_before: 0, time: '07:30' }],
    important: true,
  });
  const { id } = created;
  await ok('create_task', { title: 'Mua sách' });
  const list = await ok('list_tasks');
  assert.deepEqual(
    list.tasks.map((t: any) => t.title),
    ['Đóng tiền điện', 'Mua sách'],
  );
  assert.equal(list.tasks[0].due.weekday, 'Chủ nhật');
  assert.deepEqual(list.tasks[0].reminders, [{ days_before: 0, time: '07:30' }]);
  assert.equal((await records('reminder'))[0].data.minutesBefore, -450);
  assert.equal((await ok('list_tasks', { due_before: '2027-01-09' })).tasks.length, 0);

  const timed = await ok('update_task', { id, due_time: '17:00' });
  assert.equal(timed.updated.due.date, '2027-01-10');
  assert.equal(timed.updated.due_time, '17:00');
  assert.equal(timed.updated.important, true);
  assert.deepEqual(timed.updated.reminders, []);
  assert.equal((await ok('update_task', { id, no_due: true })).updated.due, undefined);

  await ok('complete_task', { id });
  assert.equal((await ok('list_tasks')).tasks.length, 1);
  assert.equal((await ok('list_tasks', { include_done: true })).tasks.length, 2);
  await ok('complete_task', { id, done: false });
  await ok('delete_task', { id });
  assert.match(await fails('complete_task', { id }), /Không có công việc/);
  assert.equal((await records('task')).filter((t) => t.deletedAt).length, 1);
});

test('Tìm giờ trống', async () => {
  const { ok, fails } = await claude();
  const add = (title: string, start_time?: string, end_time?: string) =>
    ok('create_event', { title, start_date: '2027-03-01', start_time, end_time });
  await add('Cả ngày');
  await add('Sáng', '09:00', '11:00');
  await add('Chồng lên', '10:00', '12:00');
  await add('Chiều', '14:00', '15:00');
  const ask = { from: '2027-03-01', to: '2027-03-01', duration_minutes: 60 };
  const spans = async (more = {}) =>
    (await ok('find_free_time', { ...ask, ...more })).free.map(
      (f: any) => `${f.start_time}-${f.end_time}`,
    );
  assert.deepEqual(await spans(), ['08:00-09:00', '12:00-14:00', '15:00-22:00']);
  assert.deepEqual(await spans({ duration_minutes: 120, day_end: '24:00' }), [
    '12:00-14:00',
    '15:00-24:00',
  ]);
  const result = await ok('find_free_time', ask);
  assert.deepEqual(result.all_day_events[0].title, 'Cả ngày');
  assert.match(
    await fails('find_free_time', { ...ask, day_start: '22:00', day_end: '08:00' }),
    /day_end/,
  );
});

test('Yêu cầu sai thì báo để Claude sửa, không ghi gì', async () => {
  const { ok, fails, records } = await claude();
  const add = (input: object) =>
    fails('create_event', { title: 'X', start_date: '2027-01-01', ...input });
  assert.match(await add({ start_date: '01/01/2027' }), /YYYY-MM-DD/);
  assert.match(await add({ start_date: '1800-01-01' }), /Chỉ hỗ trợ/);
  assert.match(await add({ start_date: undefined }), /Cần start_date/);
  assert.match(await add({ lunar_date: { day: 1, month: 1 } }), /một trong/);
  assert.match(await add({ start_time: '25:00' }), /HH:MM/);
  assert.match(await add({ start_time: '10:00', end_time: '09:00' }), /end_date/);
  assert.match(await add({ end_date: '2026-12-31' }), /trước ngày bắt đầu/);
  assert.match(await add({ all_day: true, start_time: '10:00' }), /cả ngày/);
  assert.match(await add({ timezone: 'Sao/Hoa' }), /múi giờ/);
  assert.match(await add({ title: '  ' }), /title/);
  assert.match(await add({ reminders: [{ minutes_before: 5 }] }), /days_before/);
  assert.match(
    await fails('list_events', { from: '2020-01-01', to: '2027-01-01' }),
    /366 ngày/,
  );
  assert.deepEqual(await records('event'), []);
  assert.deepEqual(await records('reminder'), []);
  const abroad = await ok('create_event', {
    title: 'Gọi cho Lan',
    start_date: '2027-01-01',
    start_time: '20:00',
    timezone: 'America/New_York',
  });
  assert.equal(abroad.created.start_time, '20:00');
  const home = await ok('list_events', { from: '2027-01-02', to: '2027-01-02' });
  assert.equal(home.events[0].start_time, '08:00');
});

test('Claude của người này không thấy, không sửa được lịch người kia', async () => {
  const [an, binh] = [await claude(), await claude()];
  const { created } = await an.ok('create_event', {
    title: 'Bí mật của An',
    start_date: '2027-01-01',
  });
  const task = await an.ok('create_task', { title: 'Việc của An' });
  const range = { from: '2027-01-01', to: '2027-01-02' };
  assert.deepEqual((await binh.ok('list_events', range)).events, []);
  assert.deepEqual(
    (await binh.ok('search_events', { query: 'bi mat' })).events,
    [],
  );
  assert.deepEqual((await binh.ok('list_tasks')).tasks, []);
  const { id } = created;
  await binh.fails('update_event', { id, title: 'Phá' });
  await binh.fails('delete_event', { id });
  await binh.fails('complete_task', { id: task.created.id });
  await binh.fails('delete_task', { id: task.created.id });
  assert.equal(
    (await an.ok('list_events', range)).events[0].title,
    'Bí mật của An',
  );
  const { rows } = await ctx.db.query(
    'SELECT count(*)::int AS n FROM records WHERE user_id = $1',
    [binh.id],
  );
  assert.equal(rows[0].n, 0);
});

test('Một mục hỏng không làm mất cả lịch; điện thoại sửa sau thì thắng', async () => {
  const { ok, records, token } = await claude();
  const { created } = await ok('create_event', {
    title: 'Tốt',
    start_date: '2027-01-01',
  });
  const [row] = await records('event');
  const phone = (item: object) =>
    call('/v1/sync', { since: '', changes: [item] }, token);
  await phone({
    ...row,
    id: 'hong',
    data: { ...row.data, id: 'hong', recurrenceType: 'solar', rrule: 'LUNG TUNG' },
  });
  const range = { from: '2027-01-01', to: '2027-01-02' };
  assert.equal((await ok('list_events', range)).events.length, 1);
  await phone({
    ...row,
    updatedAt: new Date(Date.now() + 1000).toISOString(),
    data: { ...row.data, title: 'Sửa trên điện thoại' },
  });
  await ok('update_event', { id: created.id, note: 'Claude ghi thêm' });
  const [last] = (await records('event')).filter((r) => r.id === created.id);
  assert.equal(last.data.title, 'Sửa trên điện thoại');
  assert.equal(last.data.note, 'Claude ghi thêm');
});
