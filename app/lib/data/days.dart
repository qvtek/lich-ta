import 'database.dart';

/// Trong app, một "ngày" luôn là 0 giờ UTC mang năm, tháng, ngày trên lịch.
DateTime dayOf(DateTime date) => DateTime.utc(date.year, date.month, date.day);

DateTime addDays(DateTime day, int count) =>
    DateTime.utc(day.year, day.month, day.day + count);

/// Thời điểm bắt đầu [day] theo giờ của máy.
DateTime localMidnight(DateTime day) => DateTime(day.year, day.month, day.day);

extension EventDays on Event {
  DateTime get firstDay => allDay ? dayOf(startAt) : dayOf(startAt.toLocal());

  DateTime get lastDay {
    if (allDay) return addDays(dayOf(endAt), -1);
    if (!endAt.isAfter(startAt)) return firstDay;
    // Kết thúc đúng nửa đêm thì không tính sang ngày sau.
    return dayOf(endAt.toLocal().subtract(const Duration(microseconds: 1)));
  }

  bool occursOn(DateTime day) =>
      !day.isBefore(firstDay) && !day.isAfter(lastDay);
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
