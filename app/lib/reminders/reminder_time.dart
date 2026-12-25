/// Lời nhắc lưu bằng số phút trước lúc bắt đầu. Mục cả ngày bắt đầu lúc 0 giờ,
/// nên nhắc 8 giờ sáng ngay hôm đó là số âm: -480.
library;

const _minutesPerDay = 24 * 60;

/// Giờ nhắc mặc định của mục cả ngày.
const defaultAllDayHour = 8;

int allDayReminder({
  required int daysBefore,
  int hour = defaultAllDayHour,
  int minute = 0,
}) => daysBefore * _minutesPerDay - hour * 60 - minute;

/// Ngược lại với [allDayReminder].
({int daysBefore, int hour, int minute}) splitAllDayReminder(
  int minutesBefore,
) {
  final daysBefore = (minutesBefore / _minutesPerDay).ceil();
  final time = daysBefore * _minutesPerDay - minutesBefore;
  return (daysBefore: daysBefore, hour: time ~/ 60, minute: time % 60);
}

/// Lúc phải nhắc, theo giờ của máy.
DateTime reminderTime({
  required DateTime startAt,
  required bool allDay,
  required int minutesBefore,
}) {
  if (!allDay) {
    return startAt.toLocal().subtract(Duration(minutes: minutesBefore));
  }
  final at = splitAllDayReminder(minutesBefore);
  return DateTime(
    startAt.year,
    startAt.month,
    startAt.day - at.daysBefore,
    at.hour,
    at.minute,
  );
}

/// Lời nhắc có sẵn khi tạo mới. [dayBefore] là loại cần biết sớm: giỗ, rằm,
/// sinh nhật.
List<int> defaultReminders({required bool allDay, bool dayBefore = false}) {
  if (!allDay) return const [15];
  return dayBefore ? [allDayReminder(daysBefore: 1)] : const [];
}
