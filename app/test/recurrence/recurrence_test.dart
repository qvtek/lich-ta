import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/lunar/lunar_calendar.dart';
import 'package:lichta/recurrence/recurrence.dart';

void main() {
  DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);
  List<DateTime> days(
    Recurrence rule,
    DateTime start,
    DateTime from,
    DateTime to,
  ) => rule.days(start: start, from: from, to: to).toList();

  group('Dương lịch', () {
    test('Hằng ngày, có ngày kết thúc', () {
      final rule = SolarRecurrence.simple(
        SolarFrequency.daily,
        until: d(2026, 12, 27),
      );
      expect(days(rule, d(2026, 12, 25), d(2026, 12, 1), d(2027, 1, 31)), [
        d(2026, 12, 25),
        d(2026, 12, 26),
        d(2026, 12, 27),
      ]);
      expect(rule.until, d(2026, 12, 27));
    });

    test('Hằng tuần vào nhiều thứ', () {
      final rule = SolarRecurrence.simple(
        SolarFrequency.weekly,
        weekdays: {1, 5},
      );
      expect(days(rule, d(2026, 12, 25), d(2026, 12, 25), d(2027, 1, 4)), [
        d(2026, 12, 25),
        d(2026, 12, 28),
        d(2027, 1, 1),
        d(2027, 1, 4),
      ]);
      expect(rule.frequency, SolarFrequency.weekly);
      expect(rule.weekdays, {1, 5});
    });

    test('Ngày 31 bỏ qua tháng thiếu; 29/2 chỉ có năm nhuận', () {
      final monthly = SolarRecurrence.simple(SolarFrequency.monthly);
      expect(days(monthly, d(2026, 1, 31), d(2026, 1, 1), d(2026, 5, 31)), [
        d(2026, 1, 31),
        d(2026, 3, 31),
        d(2026, 5, 31),
      ]);
      final yearly = SolarRecurrence.simple(SolarFrequency.yearly);
      expect(days(yearly, d(2024, 2, 29), d(2025, 1, 1), d(2032, 12, 31)), [
        d(2028, 2, 29),
        d(2032, 2, 29),
      ]);
    });
  });

  group('Âm lịch', () {
    test('Giỗ 10/3 hằng năm', () {
      const rule = LunarRecurrence.yearly(day: 10, month: 3);
      expect(days(rule, d(2025, 1, 1), d(2025, 1, 1), d(2027, 12, 31)), [
        d(2025, 4, 7),
        d(2026, 4, 26),
        d(2027, 4, 16),
      ]);
    });

    test('Tháng nhuận: mặc định chỉ tháng thường, chọn thì cả hai', () {
      // Năm 2025 nhuận tháng 6: thường từ 25/06, nhuận từ 25/07.
      const normal = LunarRecurrence.yearly(day: 1, month: 6);
      expect(days(normal, d(2025, 1, 1), d(2025, 1, 1), d(2025, 12, 31)), [
        d(2025, 6, 25),
      ]);
      const both = LunarRecurrence.yearly(day: 1, month: 6, includeLeap: true);
      expect(days(both, d(2025, 1, 1), d(2025, 1, 1), d(2025, 12, 31)), [
        d(2025, 6, 25),
        d(2025, 7, 25),
      ]);
    });

    test('Gốc ở tháng nhuận: năm không nhuận thì dùng tháng thường', () {
      const rule = LunarRecurrence.yearly(day: 1, month: 6, isLeap: true);
      final result = days(rule, d(2025, 7, 25), d(2025, 1, 1), d(2036, 12, 31));
      expect(result.first, d(2025, 7, 25));
      // Mỗi năm âm đúng một lần.
      expect(result, hasLength(12));
      expect(result.map((x) => solarToLunar(x).year).toSet(), hasLength(12));
      expect(solarToLunar(result[1]), const LunarDate(1, 6, 2026));
    });

    test('Ngày 30 gặp tháng thiếu thì lùi về 29', () {
      const rule = LunarRecurrence.yearly(day: 30, month: 12);
      final result = days(rule, d(2024, 1, 1), d(2024, 1, 1), d(2027, 3, 1));
      // Chạp Quý Mão đủ; Giáp Thìn, Ất Tỵ và Bính Ngọ thiếu.
      expect(result.map(solarToLunar), [
        const LunarDate(30, 12, 2023),
        const LunarDate(29, 12, 2024),
        const LunarDate(29, 12, 2025),
        LunarDate(lunarMonthLength(d(2027, 2, 1)), 12, 2026),
      ]);
    });

    test('Rằm hằng tháng tính cả tháng nhuận', () {
      const rule = LunarRecurrence.monthly(day: 15);
      final result = days(rule, d(2025, 1, 29), d(2025, 1, 29), d(2026, 2, 16));
      expect(result, hasLength(13));
      expect(result.every((x) => solarToLunar(x).day == 15), isTrue);
      expect(result.where((x) => solarToLunar(x).isLeap), hasLength(1));
    });

    test('Không lặp trước ngày gốc, sau ngày kết thúc', () {
      final rule = LunarRecurrence.monthly(day: 1, until: d(2027, 2, 6));
      expect(days(rule, d(2026, 12, 9), d(2026, 1, 1), d(2027, 12, 31)), [
        d(2026, 12, 9),
        d(2027, 1, 8),
        d(2027, 2, 6),
      ]);
    });

    test('Đủ mỗi năm âm một lần suốt 1901-2100', () {
      for (final rule in const [
        LunarRecurrence.yearly(day: 30, month: 4),
        LunarRecurrence.yearly(day: 30, month: 4, isLeap: true),
        LunarRecurrence.yearly(day: 30, month: 11, isLeap: true),
      ]) {
        final years = [
          for (final x in days(
            rule,
            d(1901, 3, 1),
            d(1901, 3, 1),
            d(2100, 12, 31),
          ))
            solarToLunar(x).year,
        ];
        expect(years.toSet().length, years.length);
        for (var i = 1; i < years.length; i++) {
          expect(years[i], years[i - 1] + 1);
        }
      }
    });
  });

  group('Ngày không phải tháng nào cũng có', () {
    List<String> days(SolarFrequency f, DateTime start, DateTime to) {
      final rule = SolarRecurrence.simple(f, start: start);
      expect(rule.simplified(start)?.rrule, rule.rrule);
      final all = rule.days(start: start, from: start, to: to).toList();
      // Hỏi từ giữa chừng cũng phải ra cùng kết quả.
      final middle = all[1];
      expect(rule.days(start: start, from: middle, to: to), all.skip(1));
      return [for (final d in all) '${d.day}/${d.month}'];
    }

    test('Ngày 31, 30, 29 hằng tháng lùi về cuối tháng', () {
      final to = DateTime.utc(2027, 5, 31);
      expect(days(SolarFrequency.monthly, DateTime.utc(2026, 12, 31), to), [
        '31/12',
        '31/1',
        '28/2',
        '31/3',
        '30/4',
        '31/5',
      ]);
      expect(days(SolarFrequency.monthly, DateTime.utc(2027, 1, 30), to), [
        '30/1',
        '28/2',
        '30/3',
        '30/4',
        '30/5',
      ]);
      expect(
        days(
          SolarFrequency.monthly,
          DateTime.utc(2028, 1, 29),
          DateTime.utc(2028, 3, 31),
        ),
        ['29/1', '29/2', '29/3'],
      );
    });

    test('Sinh nhật 29/2: năm không nhuận là 28/2', () {
      expect(
        days(
          SolarFrequency.yearly,
          DateTime.utc(2024, 2, 29),
          DateTime.utc(2028, 12, 31),
        ),
        ['29/2', '28/2', '28/2', '28/2', '29/2'],
      );
    });

    test('Ngày thường thì quy tắc vẫn gọn', () {
      expect(
        SolarRecurrence.simple(
          SolarFrequency.monthly,
          start: DateTime.utc(2026, 12, 28),
        ).rrule,
        'RRULE:FREQ=MONTHLY',
      );
      expect(
        SolarRecurrence.simple(
          SolarFrequency.yearly,
          start: DateTime.utc(2026, 12, 31),
        ).rrule,
        'RRULE:FREQ=YEARLY',
      );
    });
  });
}
