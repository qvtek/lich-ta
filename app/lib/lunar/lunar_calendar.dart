/// Lịch âm Việt Nam (UTC+7) theo thuật toán của Hồ Ngọc Đức.
///
/// Dart thuần, không phụ thuộc Flutter. Bản mẫu: tools/lunar_reference.py.
library;

import 'dart:math';

/// Khoảng năm dương lịch đã đối chiếu với bảng dữ liệu.
const int minSupportedYear = 1900;
const int maxSupportedYear = 2100;

const int _timeZone = 7;
const double _synodicMonth = 29.530588853;
const double _firstNewMoon = 2415021.076998695;

/// Một ngày âm lịch.
class LunarDate {
  const LunarDate(this.day, this.month, this.year, {this.isLeap = false});

  final int day;
  final int month;
  final int year;

  /// Ngày thuộc tháng nhuận.
  final bool isLeap;

  @override
  bool operator ==(Object other) =>
      other is LunarDate &&
      other.day == day &&
      other.month == month &&
      other.year == year &&
      other.isLeap == isLeap;

  @override
  int get hashCode => Object.hash(day, month, year, isLeap);

  @override
  String toString() => '$day/$month${isLeap ? ' nhuận' : ''}/$year';
}

/// Số ngày Julius của ngày dương. Chỉ dùng năm, tháng, ngày của [date], nên
/// giờ và múi giờ của máy không làm lệch kết quả.
int julianDay(DateTime date) =>
    DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(1900)).inDays +
    2415021;

/// Ngày dương (UTC, 0 giờ) ứng với số ngày Julius.
DateTime dateFromJulianDay(int jd) => DateTime.utc(1900, 1, 1 + jd - 2415021);

/// Đổi ngày dương sang ngày âm.
LunarDate solarToLunar(DateTime date) {
  final n = julianDay(date);
  var k = ((n - _firstNewMoon) / _synodicMonth).floor() + 1;
  var monthStart = _newMoonDay(k);
  // Lùi một tháng có khi chưa đủ (07/05/2054, 09/04/2062), nên phải lặp.
  while (monthStart > n) {
    monthStart = _newMoonDay(--k);
  }

  var a11 = _month11Start(date.year);
  final int b11;
  int year;
  if (a11 >= monthStart) {
    year = date.year;
    b11 = a11;
    a11 = _month11Start(date.year - 1);
  } else {
    year = date.year + 1;
    b11 = _month11Start(date.year + 1);
  }

  final diff = (monthStart - a11) ~/ 29;
  var month = diff + 11;
  var isLeap = false;
  if (b11 - a11 > 365) {
    final leapOffset = _leapMonthOffset(a11);
    if (diff >= leapOffset) {
      month = diff + 10;
      isLeap = diff == leapOffset;
    }
  }
  if (month > 12) month -= 12;
  if (month >= 11 && diff < 4) year--;
  return LunarDate(n - monthStart + 1, month, year, isLeap: isLeap);
}

/// Đổi ngày âm sang ngày dương (UTC, 0 giờ).
///
/// Trả về null nếu ngày âm không tồn tại, ví dụ ngày 30 của tháng thiếu hay
/// tháng nhuận không có trong năm đó.
DateTime? lunarToSolar(LunarDate lunar) {
  if (lunar.day < 1 || lunar.day > 30 || lunar.month < 1 || lunar.month > 12) {
    return null;
  }
  // Tháng 11 và 12 mở đầu chu kỳ của năm; các tháng khác thuộc chu kỳ bắt đầu
  // từ tháng 11 năm trước.
  final startYear = lunar.month >= 11 ? lunar.year : lunar.year - 1;
  final a11 = _month11Start(startYear);
  final b11 = _month11Start(startYear + 1);
  var offset = (lunar.month + 1) % 12;
  if (b11 - a11 > 365) {
    final leapOffset = _leapMonthOffset(a11);
    if (lunar.isLeap || offset >= leapOffset) offset++;
  }
  final k = (0.5 + (a11 - _firstNewMoon) / _synodicMonth).floor();
  final date = dateFromJulianDay(_newMoonDay(k + offset) + lunar.day - 1);
  return solarToLunar(date) == lunar ? date : null;
}

/// Số ngày của tháng âm chứa [date]: 29 (thiếu) hoặc 30 (đủ).
int lunarMonthLength(DateTime date) {
  final start = julianDay(date) - solarToLunar(date).day + 1;
  return solarToLunar(dateFromJulianDay(start + 29)).day == 30 ? 30 : 29;
}

/// Ngày sóc thứ [k] theo giờ Việt Nam.
int _newMoonDay(int k) => (_newMoon(k) + 0.5 + _timeZone / 24).floor();

double _newMoon(int k) {
  final t = k / 1236.85;
  final t2 = t * t;
  final t3 = t2 * t;
  const r = pi / 180;
  final mean =
      2415020.75933 +
      29.53058868 * k +
      0.0001178 * t2 -
      0.000000155 * t3 +
      0.00033 * sin((166.56 + 132.87 * t - 0.009173 * t2) * r);
  final m = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3;
  final mp = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3;
  final f = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3;
  final c =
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
      0.0010 * sin(r * (2 * f - mp)) +
      0.0005 * sin(r * (2 * mp + m));
  final deltaT = t < -11
      ? 0.001 +
            0.000839 * t +
            0.0002261 * t2 -
            0.00000845 * t3 -
            0.000000081 * t * t3
      : -0.000278 + 0.000265 * t + 0.000262 * t2;
  return mean + c - deltaT;
}

/// Cung hoàng đạo (0 đến 11) của mặt trời lúc 0 giờ Việt Nam ngày [jd].
int _sunSector(int jd) => (_sunLongitude(jd) / pi * 6).floor();

/// Hoàng kinh của mặt trời lúc 0 giờ Việt Nam ngày [jd], từ 0 đến dưới 360 độ.
double sunLongitude(int jd) => _sunLongitude(jd) * 180 / pi;

double _sunLongitude(int jd) {
  final t = (jd - 2451545.5 - _timeZone / 24) / 36525;
  final t2 = t * t;
  const r = pi / 180;
  final m = 357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
  final mean = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
  final d =
      (1.914600 - 0.004817 * t - 0.000014 * t2) * sin(r * m) +
      (0.019993 - 0.000101 * t) * sin(2 * r * m) +
      0.000290 * sin(3 * r * m);
  final longitude = (mean + d) * r;
  return longitude - 2 * pi * (longitude / (2 * pi)).floor();
}

/// Ngày bắt đầu tháng 11 âm, tháng chứa đông chí, của năm dương [year].
int _month11Start(int year) {
  final k = ((julianDay(DateTime.utc(year, 12, 31)) - 2415021) / _synodicMonth)
      .floor();
  final start = _newMoonDay(k);
  return _sunSector(start) >= 9 ? _newMoonDay(k - 1) : start;
}

/// Vị trí tháng nhuận tính từ tháng 11 bắt đầu ngày [a11].
int _leapMonthOffset(int a11) {
  final k = ((a11 - _firstNewMoon) / _synodicMonth + 0.5).floor();
  var i = 1;
  var arc = _sunSector(_newMoonDay(k + 1));
  int last;
  do {
    last = arc;
    i++;
    arc = _sunSector(_newMoonDay(k + i));
  } while (arc != last && i < 14);
  return i - 1;
}
