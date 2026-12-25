import 'database.dart';

/// Trong app, một "ngày" luôn là 0 giờ UTC mang năm, tháng, ngày trên lịch.
DateTime dayOf(DateTime date) => DateTime.utc(date.year, date.month, date.day);

DateTime addDays(DateTime day, int count) =>
    DateTime.utc(day.year, day.month, day.day + count);

/// Thời điểm bắt đầu [day] theo giờ của máy.
DateTime localMidnight(DateTime day) => DateTime(day.year, day.month, day.day);

/// Khoảng thời gian theo quy ước của bảng Events.
mixin DaySpan {
  bool get allDay;
  DateTime get startAt;
  DateTime get endAt;

  late final DateTime firstDay = dayOf(allDay ? startAt : startAt.toLocal());

  late final DateTime lastDay = _lastDay();

  DateTime _lastDay() {
    if (allDay) return addDays(dayOf(endAt), -1);
    if (!endAt.isAfter(startAt)) return firstDay;
    // Kết thúc đúng nửa đêm thì không tính sang ngày sau.
    return dayOf(endAt.toLocal().subtract(const Duration(microseconds: 1)));
  }

  bool occursOn(DateTime day) => overlaps(day, day);

  /// Có diễn ra trong các ngày từ [first] đến hết [last] không.
  bool overlaps(DateTime first, DateTime last) =>
      !firstDay.isAfter(last) && !lastDay.isBefore(first);
}

extension TaskDays on Task {
  DateTime? get dueDay {
    final due = dueAt;
    if (due == null) return null;
    return dayOf(dueAllDay ? due : due.toLocal());
  }

  bool isOverdue(DateTime now) {
    final due = dueAt;
    if (due == null || doneAt != null) return false;
    return dueAllDay ? dueDay!.isBefore(dayOf(now)) : due.isBefore(now);
  }
}
