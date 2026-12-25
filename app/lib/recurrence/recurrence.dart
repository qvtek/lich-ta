import 'package:rrule/rrule.dart';

import '../lunar/lunar_calendar.dart';

/// Quy tắc lặp của sự kiện. Ngày luôn là 0 giờ UTC mang ngày trên lịch.
sealed class Recurrence {
  const Recurrence();

  /// Các ngày lặp trong [from] đến hết [to], không sớm hơn ngày gốc [start].
  Iterable<DateTime> days({
    required DateTime start,
    required DateTime from,
    required DateTime to,
  });
}

enum SolarFrequency { daily, weekly, monthly, yearly }

/// Lặp theo ngày dương, lưu dạng RRULE của chuẩn iCalendar.
///
/// UNTIL trong chuỗi là giờ trên đồng hồ ở múi giờ của sự kiện, không phải UTC
/// thật; phải đổi lại khi xuất ra file .ics.
class SolarRecurrence extends Recurrence {
  const SolarRecurrence(this.rrule);

  /// Quy tắc đơn giản tạo từ giao diện. [weekdays] từ 1 (thứ Hai) đến 7, chỉ
  /// dùng khi lặp hằng tuần. [until] là ngày cuối cùng còn lặp.
  ///
  /// [start] là ngày gốc: tháng không có ngày đó (29, 30, 31) thì lùi về ngày
  /// cuối tháng, không bỏ qua.
  factory SolarRecurrence.simple(
    SolarFrequency frequency, {
    Set<int> weekdays = const {},
    DateTime? until,
    DateTime? start,
  }) {
    final byDay = [
      for (var d = 1; d <= 7; d++)
        if (weekdays.contains(d)) _dayCodes[d - 1],
    ];
    String two(int n) => n.toString().padLeft(2, '0');
    return SolarRecurrence(
      [
        'RRULE:FREQ=${frequency.name.toUpperCase()}',
        if (frequency == SolarFrequency.weekly && byDay.isNotEmpty)
          'BYDAY=${byDay.join(',')}',
        if (start != null) ..._lastDayParts(frequency, start),
        if (until != null)
          'UNTIL=${until.year}${two(until.month)}${two(until.day)}T235959Z',
      ].join(';'),
    );
  }

  /// Phần thêm vào quy tắc để ngày gốc [start] không bị mất ở tháng thiếu:
  /// lấy ngày cuối cùng có thật trong các ngày từ 28 đến ngày gốc.
  static List<String> _lastDayParts(SolarFrequency frequency, DateTime start) {
    final monthly = frequency == SolarFrequency.monthly && start.day > 28;
    final leapDay =
        frequency == SolarFrequency.yearly &&
        start.month == DateTime.february &&
        start.day == 29;
    if (!monthly && !leapDay) return const [];
    return [
      if (leapDay) 'BYMONTH=2',
      'BYMONTHDAY=${[for (var d = 28; d <= start.day; d++) d].join(',')}',
      'BYSETPOS=-1',
    ];
  }

  static const _dayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  final String rrule;

  RecurrenceRule get _rule => RecurrenceRule.fromString(rrule);

  SolarFrequency? get frequency {
    final f = _rule.frequency;
    if (f == Frequency.daily) return SolarFrequency.daily;
    if (f == Frequency.weekly) return SolarFrequency.weekly;
    if (f == Frequency.monthly) return SolarFrequency.monthly;
    if (f == Frequency.yearly) return SolarFrequency.yearly;
    return null;
  }

  /// Viết lại theo đúng dạng giao diện tạo ra, cho sự kiện bắt đầu [start].
  ///
  /// null nếu quy tắc phức tạp hơn giao diện, như "hai tuần một lần".
  SolarRecurrence? simplified(DateTime start) {
    final parts = {
      for (final part in rrule.replaceFirst('RRULE:', '').split(';'))
        if (part.split('=') case [final key, final value]) key: value,
    };
    final f = frequency;
    final days = weekdays;
    final allowed = {
      'INTERVAL': '1',
      if (f == SolarFrequency.monthly || f == SolarFrequency.yearly)
        'BYMONTHDAY': '${start.day}',
      if (f == SolarFrequency.yearly) 'BYMONTH': '${start.month}',
    };
    final lastDay = f == null ? const <String>[] : _lastDayParts(f, start);
    for (final MapEntry(:key, :value) in parts.entries) {
      if (lastDay.contains('$key=$value')) continue;
      if (const {'FREQ', 'UNTIL', 'WKST'}.contains(key)) continue;
      if (key == 'BYDAY' &&
          f == SolarFrequency.weekly &&
          days.contains(start.weekday)) {
        continue;
      }
      if (allowed[key] != value) return null;
    }
    if (f == null) return null;
    return SolarRecurrence.simple(
      f,
      weekdays: {start.weekday, ...days},
      until: until,
      start: start,
    );
  }

  Set<int> get weekdays => {for (final d in _rule.byWeekDays) d.day};

  DateTime? get until {
    final until = _rule.until;
    return until == null
        ? null
        : DateTime.utc(until.year, until.month, until.day);
  }

  @override
  Iterable<DateTime> days({
    required DateTime start,
    required DateTime from,
    required DateTime to,
  }) {
    if (to.isBefore(start)) return const [];
    return _rule.getInstances(
      start: start,
      after: from.isAfter(start) ? from : start,
      includeAfter: true,
      before: to,
      includeBefore: true,
    );
  }
}

/// Lặp theo ngày âm. Chỉ lưu ngày âm gốc, ngày dương tính lại mỗi lần.
class LunarRecurrence extends Recurrence {
  /// Hằng tháng vào ngày âm [day], tính cả tháng nhuận.
  const LunarRecurrence.monthly({required this.day, this.until})
    : month = null,
      isLeap = false,
      includeLeap = true;

  /// Hằng năm vào [day]/[month] âm.
  ///
  /// [isLeap]: ngày gốc thuộc tháng nhuận; năm không nhuận tháng đó thì dùng
  /// tháng thường cùng số. [includeLeap]: năm có tháng nhuận cùng số thì lặp ở
  /// cả hai tháng.
  const LunarRecurrence.yearly({
    required this.day,
    required int this.month,
    this.isLeap = false,
    this.includeLeap = false,
    this.until,
  });

  final int day;

  /// null khi lặp hằng tháng.
  final int? month;
  final bool isLeap;
  final bool includeLeap;

  /// Ngày dương cuối cùng còn lặp.
  final DateTime? until;

  @override
  Iterable<DateTime> days({
    required DateTime start,
    required DateTime from,
    required DateTime to,
  }) sync* {
    final first = from.isAfter(start) ? from : start;
    final end = until;
    final last = end != null && end.isBefore(to) ? end : to;
    if (last.isBefore(first)) return;
    final firstLunar = solarToLunar(first);
    var monthStart = _add(first, 1 - firstLunar.day);
    while (!monthStart.isAfter(last)) {
      final length = lunarMonthLength(monthStart);
      final next = _add(monthStart, length);
      if (_matches(solarToLunar(monthStart), solarToLunar(next))) {
        // Tháng thiếu không có ngày 30 thì lùi về 29.
        final date = _add(monthStart, (day > length ? length : day) - 1);
        if (!date.isBefore(first) && !date.isAfter(last)) yield date;
      }
      monthStart = next;
    }
  }

  bool _matches(LunarDate current, LunarDate next) {
    if (month == null) return true;
    if (current.month != month) return false;
    if (includeLeap) return true;
    if (current.isLeap) return isLeap;
    // Tháng nhuận nằm ngay sau tháng thường cùng số.
    final leapFollows = next.isLeap && next.month == month;
    return !isLeap || !leapFollows;
  }

  static DateTime _add(DateTime day, int count) =>
      DateTime.utc(day.year, day.month, day.day + count);
}
