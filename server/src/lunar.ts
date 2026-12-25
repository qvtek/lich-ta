/**
 * Lịch âm Việt Nam (UTC+7) theo thuật toán của Hồ Ngọc Đức. Chép từ
 * app/lib/lunar/, phải khớp shared/lunar-test-vectors.json.
 *
 * Một "ngày" ở đây và trong cả máy chủ là số ngày tính từ 01/01/1970.
 */
export type Day = number;

export interface LunarDate {
  day: number;
  month: number;
  year: number;
  leap: boolean;
}

/** Khoảng năm dương lịch đã đối chiếu với bảng dữ liệu. */
export const minYear = 1900;
export const maxYear = 2100;

const msPerDay = 86_400_000;
const julianEpoch = 2440588;
const timeZone = 7;
const synodicMonth = 29.530588853;
const firstNewMoon = 2415021.076998695;
const { floor, sin, PI } = Math;

export const dayFrom = (year: number, month: number, day: number): Day =>
  Date.UTC(year, month - 1, day) / msPerDay;
export const dayOfDate = (date: Date): Day => floor(date.getTime() / msPerDay);
export const dateOfDay = (day: Day): Date => new Date(day * msPerDay);
export const isoDay = (day: Day): string =>
  dateOfDay(day).toISOString().slice(0, 10);
const yearOf = (day: Day) => dateOfDay(day).getUTCFullYear();
/** 1 là thứ Hai, 7 là Chủ nhật. */
export const weekdayOf = (day: Day): number =>
  dateOfDay(day).getUTCDay() || 7;

export function solarToLunar(date: Day): LunarDate {
  const n = date + julianEpoch;
  const solarYear = yearOf(date);
  let k = floor((n - firstNewMoon) / synodicMonth) + 1;
  let monthStart = newMoonDay(k);
  // Lùi một tháng có khi chưa đủ (07/05/2054, 09/04/2062), nên phải lặp.
  while (monthStart > n) monthStart = newMoonDay(--k);

  let a11 = month11Start(solarYear);
  let b11: number;
  let year: number;
  if (a11 >= monthStart) {
    year = solarYear;
    b11 = a11;
    a11 = month11Start(solarYear - 1);
  } else {
    year = solarYear + 1;
    b11 = month11Start(solarYear + 1);
  }
  const diff = floor((monthStart - a11) / 29);
  let month = diff + 11;
  let leap = false;
  if (b11 - a11 > 365) {
    const leapOffset = leapMonthOffset(a11);
    if (diff >= leapOffset) {
      month = diff + 10;
      leap = diff === leapOffset;
    }
  }
  if (month > 12) month -= 12;
  if (month >= 11 && diff < 4) year--;
  return { day: n - monthStart + 1, month, year, leap };
}

/** null nếu ngày âm không có thật, như ngày 30 của tháng thiếu. */
export function lunarToSolar(lunar: LunarDate): Day | null {
  const { day, month, year, leap } = lunar;
  if (day < 1 || day > 30 || month < 1 || month > 12) return null;
  const startYear = month >= 11 ? year : year - 1;
  const a11 = month11Start(startYear);
  const b11 = month11Start(startYear + 1);
  let offset = (month + 1) % 12;
  if (b11 - a11 > 365 && (leap || offset >= leapMonthOffset(a11))) offset++;
  const k = floor(0.5 + (a11 - firstNewMoon) / synodicMonth);
  const date = newMoonDay(k + offset) + day - 1 - julianEpoch;
  const back = solarToLunar(date);
  return back.day === day &&
    back.month === month &&
    back.year === year &&
    back.leap === leap
    ? date
    : null;
}

/** Số ngày của tháng âm chứa [date]: 29 (thiếu) hoặc 30 (đủ). */
export function lunarMonthLength(date: Day): number {
  const start = date - solarToLunar(date).day + 1;
  return solarToLunar(start + 29).day === 30 ? 30 : 29;
}

const newMoonDay = (k: number) => floor(newMoon(k) + 0.5 + timeZone / 24);

function newMoon(k: number): number {
  const t = k / 1236.85;
  const t2 = t * t;
  const t3 = t2 * t;
  const r = PI / 180;
  const mean =
    2415020.75933 +
    29.53058868 * k +
    0.0001178 * t2 -
    0.000000155 * t3 +
    0.00033 * sin((166.56 + 132.87 * t - 0.009173 * t2) * r);
  const m = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3;
  const mp = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3;
  const f = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3;
  const c =
    (0.1734 - 0.000393 * t) * sin(m * r) +
    0.0021 * sin(2 * r * m) -
    0.4068 * sin(mp * r) +
    0.0161 * sin(2 * r * mp) -
    0.0004 * sin(3 * r * mp) +
    0.0104 * sin(2 * r * f) -
    0.0051 * sin(r * (m + mp)) -
    0.0074 * sin(r * (m - mp)) +
    0.0004 * sin(r * (2 * f + m)) -
    0.0004 * sin(r * (2 * f - m)) -
    0.0006 * sin(r * (2 * f + mp)) +
    0.001 * sin(r * (2 * f - mp)) +
    0.0005 * sin(r * (2 * mp + m));
  const deltaT =
    t < -11
      ? 0.001 +
        0.000839 * t +
        0.0002261 * t2 -
        0.00000845 * t3 -
        0.000000081 * t * t3
      : -0.000278 + 0.000265 * t + 0.000262 * t2;
  return mean + c - deltaT;
}

/** Cung hoàng đạo (0 đến 11) của mặt trời lúc 0 giờ Việt Nam. */
function sunSector(jd: number): number {
  const t = (jd - 2451545.5 - timeZone / 24) / 36525;
  const t2 = t * t;
  const r = PI / 180;
  const m = 357.5291 + 35999.0503 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
  const mean = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
  const d =
    (1.9146 - 0.004817 * t - 0.000014 * t2) * sin(r * m) +
    (0.019993 - 0.000101 * t) * sin(2 * r * m) +
    0.00029 * sin(3 * r * m);
  const longitude = (mean + d) * r;
  const normalized = longitude - 2 * PI * floor(longitude / (2 * PI));
  return floor((normalized / PI) * 6);
}

/** Ngày bắt đầu tháng 11 âm, tháng chứa đông chí. */
function month11Start(year: number): number {
  const k = floor(
    (dayFrom(year, 12, 31) + julianEpoch - 2415021) / synodicMonth,
  );
  const start = newMoonDay(k);
  return sunSector(start) >= 9 ? newMoonDay(k - 1) : start;
}

/** Vị trí tháng nhuận tính từ tháng 11 bắt đầu ngày [a11]. */
function leapMonthOffset(a11: number): number {
  const k = floor((a11 - firstNewMoon) / synodicMonth + 0.5);
  let i = 1;
  let arc = sunSector(newMoonDay(k + 1));
  let last: number;
  do {
    last = arc;
    i++;
    arc = sunSector(newMoonDay(k + i));
  } while (arc !== last && i < 14);
  return i - 1;
}

const can = 'Giáp Ất Bính Đinh Mậu Kỷ Canh Tân Nhâm Quý'.split(' ');
const chi = 'Tý Sửu Dần Mão Thìn Tỵ Ngọ Mùi Thân Dậu Tuất Hợi'.split(' ');
const pair = (a: number, b: number) => `${can[a % 10]} ${chi[b % 12]}`;

export const canChiOfDay = (date: Day) =>
  pair(date + julianEpoch + 9, date + julianEpoch + 1);
/** Tháng nhuận mang can chi của tháng thường cùng số. */
export const canChiOfMonth = ({ year, month }: LunarDate) =>
  pair(year * 12 + month + 3, month + 1);
export const canChiOfYear = (year: number) => pair(year + 6, year + 8);
