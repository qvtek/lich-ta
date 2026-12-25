import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/lunar/can_chi.dart';
import 'package:lichta/lunar/lunar_calendar.dart';

void main() {
  final data = jsonDecode(
    File('../shared/lunar-test-vectors.json').readAsStringSync(),
  );
  final months = [
    for (final row in data['month_starts'] as List)
      (
        start: DateTime.parse('${row[0]}T00:00:00Z'),
        month: row[1] as int,
        year: row[2] as int,
        isLeap: row[3] == 1,
      ),
  ];

  test('Mọi ngày 1900-2100 khớp bảng, đổi xuôi và đổi ngược', () {
    expect(months, hasLength(2487));
    expect(months.first.start, DateTime.utc(1900));
    final end = DateTime.utc(2101);
    var checked = 0;
    for (var i = 0; i < months.length; i++) {
      final m = months[i];
      final next = i + 1 < months.length ? months[i + 1].start : end;
      final length = next.difference(m.start).inDays;
      if (i + 1 < months.length) {
        expect(length, anyOf(29, 30), reason: '${m.start}');
        expect(lunarMonthLength(m.start), length, reason: '${m.start}');
      }
      for (var d = 0; d < length; d++) {
        final solar = m.start.add(Duration(days: d));
        final lunar = LunarDate(d + 1, m.month, m.year, isLeap: m.isLeap);
        if (solarToLunar(solar) != lunar || lunarToSolar(lunar) != solar) {
          fail(
            '$solar: cần $lunar, ra ${solarToLunar(solar)}, '
            'đổi ngược ra ${lunarToSolar(lunar)}',
          );
        }
        checked++;
      }
    }
    expect(checked, end.difference(DateTime.utc(1900)).inDays);
  });

  final tet = {
    1968: DateTime.utc(1968, 1, 29),
    1985: DateTime.utc(1985, 1, 21),
    2007: DateTime.utc(2007, 2, 17),
    2025: DateTime.utc(2025, 1, 29),
    2026: DateTime.utc(2026, 2, 17),
    2027: DateTime.utc(2027, 2, 6),
    2028: DateTime.utc(2028, 1, 26),
    2030: DateTime.utc(2030, 2, 2),
  };
  tet.forEach((year, solar) {
    test('Mùng 1 Tết $year', () {
      expect(lunarToSolar(LunarDate(1, 1, year)), solar);
      expect(solarToLunar(solar), LunarDate(1, 1, year));
    });
  });

  final leapMonths = {
    (4, 2020): DateTime.utc(2020, 5, 23),
    (2, 2023): DateTime.utc(2023, 3, 22),
    (6, 2025): DateTime.utc(2025, 7, 25),
    (5, 2028): DateTime.utc(2028, 6, 23),
    (3, 2031): DateTime.utc(2031, 4, 21),
    (11, 2033): DateTime.utc(2033, 12, 22),
  };
  leapMonths.forEach((key, solar) {
    final (month, year) = key;
    test('Nhuận $month năm $year', () {
      final lunar = LunarDate(1, month, year, isLeap: true);
      expect(lunarToSolar(lunar), solar);
      expect(solarToLunar(solar), lunar);
    });
  });

  test('Ngày thường 25/12/2026', () {
    expect(
      solarToLunar(DateTime.utc(2026, 12, 25)),
      const LunarDate(17, 11, 2026),
    );
  });

  test('Giờ trong ngày và giờ máy không làm lệch ngày', () {
    for (final date in [
      DateTime(2026, 2, 17),
      DateTime(2026, 2, 17, 23, 59, 59),
      DateTime.utc(2026, 2, 17, 23, 59, 59),
    ]) {
      expect(solarToLunar(date), const LunarDate(1, 1, 2026));
    }
  });

  test('Ngày âm không tồn tại thì trả về null', () {
    // Năm 2026 không có tháng nhuận; năm 2025 nhuận tháng 6, không phải 5.
    expect(lunarToSolar(const LunarDate(1, 6, 2026, isLeap: true)), isNull);
    expect(lunarToSolar(const LunarDate(1, 5, 2025, isLeap: true)), isNull);
    // Tháng chạp Ất Tỵ chỉ có 29 ngày.
    expect(lunarToSolar(const LunarDate(30, 12, 2025)), isNull);
    expect(lunarToSolar(const LunarDate(0, 1, 2026)), isNull);
    expect(lunarToSolar(const LunarDate(31, 1, 2026)), isNull);
    expect(lunarToSolar(const LunarDate(1, 13, 2026)), isNull);
  });

  test('Can chi ngày, tháng, năm', () {
    expect(canChiOfYear(1984), (Can.giap, Chi.ty));
    expect(canChiOfYear(2026), (Can.binh, Chi.ngo));
    // 01/01/2000 là ngày Mậu Ngọ.
    expect(canChiOfDay(DateTime.utc(2000)), (Can.mau, Chi.ngo));
    // Năm Bính: tháng giêng là Canh Dần.
    expect(canChiOfMonth(const LunarDate(1, 1, 2026)), (Can.canh, Chi.dan));
    expect(canChiOfMonth(const LunarDate(1, 11, 2026)), (Can.canh, Chi.ty));
  });
}
