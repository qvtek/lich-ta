import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../recurrence/recurrence.dart';
import 'database.dart';
import 'days.dart';

/// Một lần diễn ra của sự kiện. Sự kiện không lặp thì chỉ có một lần.
class Occurrence with DaySpan {
  Occurrence({
    required this.event,
    required this.originalDay,
    required this.title,
    required this.note,
    required this.location,
    required this.allDay,
    required this.startAt,
    required this.endAt,
  });

  /// Lần gốc, đúng như lưu trong [event].
  Occurrence.base(this.event)
    : originalDay = ruleStartDay(event),
      title = event.title,
      note = event.note,
      location = event.location,
      allDay = event.allDay,
      startAt = event.startAt,
      endAt = event.endAt;

  final Event event;

  /// Ngày theo quy tắc lặp, trước khi bị sửa riêng.
  final DateTime originalDay;
  final String title;
  final String note;
  final String location;
  @override
  final bool allDay;
  @override
  final DateTime startAt;
  @override
  final DateTime endAt;

  bool get isRecurring => event.recurrenceType != RecurrenceType.none;
}

extension EventRecurrence on Event {
  Recurrence? get recurrence => switch (recurrenceType) {
    RecurrenceType.none => null,
    RecurrenceType.solar => SolarRecurrence(rrule!),
    RecurrenceType.lunar when lunarFreq == LunarFrequency.monthly =>
      LunarRecurrence.monthly(day: lunarDay!, until: lunarUntil),
    RecurrenceType.lunar => LunarRecurrence.yearly(
      day: lunarDay!,
      month: lunarMonth!,
      isLeap: lunarLeap ?? false,
      includeLeap: lunarIncludeLeap,
      until: lunarUntil,
    ),
  };
}

/// Ngày gốc của [event] theo múi giờ của chính sự kiện.
DateTime ruleStartDay(Event event) => dayOf(
  event.allDay
      ? event.startAt
      : tz.TZDateTime.from(event.startAt, timeZoneOf(event.timezone)),
);

/// Các lần diễn ra của [event] chạm vào các ngày từ [first] đến hết [last].
List<Occurrence> expandEvent(
  Event event,
  List<EventException> exceptions,
  DateTime first,
  DateTime last,
) {
  final recurrence = event.recurrence;
  if (recurrence == null) {
    final base = Occurrence.base(event);
    return [if (base.overlaps(first, last)) base];
  }

  final changes = {for (final x in exceptions) dayOf(x.originalDate): x};
  final location = timeZoneOf(event.timezone);
  final wallStart = tz.TZDateTime.from(event.startAt, location);
  final length = event.endAt.difference(event.startAt);
  final result = <Occurrence>[];

  void add(DateTime day, DateTime start, DateTime end, bool allDay) {
    final change = changes[day];
    final occurrence = Occurrence(
      event: event,
      originalDay: day,
      title: change?.title ?? event.title,
      note: change?.note ?? event.note,
      location: change?.location ?? event.location,
      allDay: allDay,
      startAt: start,
      endAt: end,
    );
    if (occurrence.overlaps(first, last)) result.add(occurrence);
  }

  // Lùi thêm độ dài sự kiện và một ngày lệch múi giờ, rồi lọc lại khi thêm.
  final days = recurrence.days(
    start: ruleStartDay(event),
    from: addDays(first, -length.inDays - 2),
    to: addDays(last, 1),
  );
  for (final day in days) {
    final change = changes[day];
    if (change != null && (change.cancelled || change.startAt != null)) {
      continue;
    }
    // Giữ nguyên giờ trên đồng hồ ở múi giờ của sự kiện.
    final start = event.allDay
        ? day
        : DateTime.fromMicrosecondsSinceEpoch(
            tz.TZDateTime(
              location,
              day.year,
              day.month,
              day.day,
              wallStart.hour,
              wallStart.minute,
              wallStart.second,
            ).microsecondsSinceEpoch,
            isUtc: true,
          );
    add(day, start, start.add(length), event.allDay);
  }
  // Lần bị dời có thể rơi vào khoảng đang xem dù ngày gốc nằm ngoài.
  changes.forEach((day, change) {
    final start = change.startAt;
    if (change.cancelled || start == null) return;
    add(day, start, change.endAt!, change.allDay ?? event.allDay);
  });
  return result;
}

final Map<String, tz.Location> _locations = () {
  tz_data.initializeTimeZones();
  return tz.timeZoneDatabase.locations;
}();

/// Tên múi giờ lạ thì coi như giờ Việt Nam.
tz.Location timeZoneOf(String name) =>
    _locations[name] ?? _locations['Asia/Ho_Chi_Minh']!;

/// Tên Outlook và Windows hay ghi trong file lịch.
const _windowsZones = {
  'SE Asia Standard Time': 'Asia/Ho_Chi_Minh',
  'Singapore Standard Time': 'Asia/Singapore',
  'China Standard Time': 'Asia/Shanghai',
  'Tokyo Standard Time': 'Asia/Tokyo',
  'Korea Standard Time': 'Asia/Seoul',
  'AUS Eastern Standard Time': 'Australia/Sydney',
  'GMT Standard Time': 'Europe/London',
  'W. Europe Standard Time': 'Europe/Berlin',
  'Romance Standard Time': 'Europe/Paris',
  'Eastern Standard Time': 'America/New_York',
  'Central Standard Time': 'America/Chicago',
  'Pacific Standard Time': 'America/Los_Angeles',
};

/// Tên múi giờ chuẩn ứng với [name] trong file lịch, null nếu không nhận ra.
String? findTimeZone(String name) {
  final trimmed = name.trim();
  if (_locations.containsKey(trimmed)) return trimmed;
  final windows = _windowsZones[trimmed];
  if (windows != null) return windows;
  // Có app ghi kèm tiền tố, như "/mozilla.org/20050126_1/Asia/Ho_Chi_Minh".
  final parts = trimmed.split('/');
  if (parts.length < 3) return null;
  final short = parts.sublist(parts.length - 2).join('/');
  return _locations.containsKey(short) ? short : null;
}
