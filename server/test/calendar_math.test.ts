import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

import {
  canChiOfDay,
  canChiOfMonth,
  canChiOfYear,
  dayFrom,
  dayOfDate,
  isoDay,
  lunarMonthLength,
  lunarToSolar,
  solarToLunar,
} from '../src/lunar.ts';
import {
  expandEvent,
  instantOf,
  wallTime,
  type EventData,
  type ExceptionData,
} from '../src/occurrences.ts';

const shared = (name: string) =>
  JSON.parse(readFileSync(new URL(`../../shared/${name}`, import.meta.url), 'utf8'));
const dayOf = (iso: string) => dayOfDate(new Date(iso));

test('Khớp toàn bộ bảng lịch âm, đổi xuôi ngược mọi ngày 1900 đến 2100', () => {
  const starts = shared('lunar-test-vectors.json').month_starts as [
    string,
    number,
    number,
    number,
  ][];
  assert.equal(starts.length, 2487);
  let row = -1;
  for (let day = dayFrom(1900, 1, 1); day <= dayFrom(2100, 12, 31); day++) {
    if (row + 1 < starts.length && isoDay(day) === starts[row + 1]![0]) row++;
    const [first, month, year, leap] = starts[row]!;
    const lunar = solarToLunar(day);
    assert.deepEqual(
      lunar,
      { day: day - dayOf(first) + 1, month, year, leap: leap === 1 },
      isoDay(day),
    );
    assert.equal(lunarToSolar(lunar), day);
  }
  assert.equal(row, starts.length - 1);
});

test('Ngày âm không có thật, tháng đủ thiếu, can chi', () => {
  const lunar = (day: number, month: number, year: number, leap = false) =>
    lunarToSolar({ day, month, year, leap });
  assert.equal(lunar(1, 6, 2026, true), null);
  assert.equal(isoDay(lunar(1, 6, 2025, true)!), '2025-07-25');
  const start = lunar(1, 1, 2027)!;
  assert.equal(isoDay(start), '2027-02-06');
  assert.equal(lunar(30, 1, 2027) !== null, lunarMonthLength(start) === 30);

  const christmas = dayFrom(2026, 12, 25);
  assert.equal(canChiOfDay(christmas), 'Quý Dậu');
  assert.equal(canChiOfMonth(solarToLunar(christmas)), 'Canh Tý');
  assert.equal(canChiOfYear(2026), 'Bính Ngọ');
});

test('Tính ngày lặp giống hệt app', () => {
  const cases = shared('occurrence-test-vectors.json') as {
    event: EventData;
    exceptions: ExceptionData[];
    from: string;
    to: string;
    result: unknown[];
  }[];
  assert.ok(cases.length >= 18);
  for (const { event, exceptions, from, to, result } of cases) {
    // Đáp án không phụ thuộc máy đang ở UTC hay giờ Việt Nam.
    for (const zone of ['UTC', 'Asia/Ho_Chi_Minh']) {
      const seen = expandEvent(event, exceptions, dayOf(from), dayOf(to), zone);
      assert.deepEqual(
        seen.map((o) => [
          isoDay(o.originalDay),
          o.startAt.toISOString(),
          o.endAt.toISOString(),
          o.allDay,
          o.title,
          o.location,
        ]),
        result,
        event.title,
      );
    }
  }
});

test('Giờ trên đồng hồ, kể cả lúc đổi giờ mùa hè', () => {
  for (const [zone, day, second, utc] of [
    ['Asia/Ho_Chi_Minh', '2026-12-25', 0, '2026-12-24T17:00:00.000Z'],
    ['America/New_York', '2026-07-01', 9 * 3600, '2026-07-01T13:00:00.000Z'],
    ['America/New_York', '2026-12-01', 9 * 3600, '2026-12-01T14:00:00.000Z'],
    ['America/New_York', '2026-11-01', 9 * 3600, '2026-11-01T14:00:00.000Z'],
  ] as const) {
    const at = instantOf(dayOf(day), second, zone);
    assert.equal(at.toISOString(), utc);
    assert.deepEqual(wallTime(at, zone), { day: dayOf(day), second });
  }
});
