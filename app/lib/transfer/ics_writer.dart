import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import '../data/database.dart';
import '../data/days.dart';
import '../data/occurrence.dart';
import '../data/planner_data.dart';
import '../recurrence/recurrence.dart';

/// Đuôi UID của mục do Lịch Ta tạo, để nhập lại thì nhận ra mục cũ.
const uidSuffix = '@lichta';

/// Quy tắc âm lịch gốc. App khác bỏ qua dòng này.
const lunarProperty = 'X-LICHTA-LUNAR';

/// Bản chép từng lần của sự kiện âm lịch, Lịch Ta bỏ qua khi nhập lại.
const copyProperty = 'X-LICHTA-COPY';

/// Ghi lịch ra chuẩn iCalendar.
///
/// Chuẩn này không có lặp theo âm lịch Việt Nam, nên giỗ, rằm được chép thành
/// từng ngày riêng: hằng năm tới 10 năm, hằng tháng tới 2 năm kể từ [now].
String writeIcs(PlannerData data, {required DateTime now}) =>
    _IcsWriter(data, now.toUtc()).write();

class _IcsWriter {
  _IcsWriter(this.data, this.now);

  final PlannerData data;
  final DateTime now;
  final _out = StringBuffer();

  String write() {
    _line('BEGIN:VCALENDAR');
    _line('VERSION:2.0');
    _line('PRODID:-//Lich Ta//VI');
    _line('CALSCALE:GREGORIAN');
    _line('X-WR-CALNAME:Lịch Ta');
    _timezones();
    for (final event in data.events) {
      _event(event);
    }
    for (final task in data.tasks) {
      _task(task);
    }
    _line('END:VCALENDAR');
    return _out.toString();
  }

  /// Mỗi dòng tối đa 75 byte, dài hơn thì xuống dòng và thụt một dấu cách.
  void _line(String text) {
    var width = 0;
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      final size = utf8.encode(char).length;
      if (width + size > 75) {
        _out.write('\r\n ');
        width = 1;
      }
      _out.write(char);
      width += size;
    }
    _out.write('\r\n');
  }

  void _text(String name, String value) {
    if (value.isEmpty) return;
    final escaped = value
        .replaceAll(r'\', r'\\')
        .replaceAll(';', r'\;')
        .replaceAll(',', r'\,')
        .replaceAll('\r\n', '\n')
        .replaceAll('\n', r'\n');
    _line('$name:$escaped');
  }

  static bool _needsZone(Event e) =>
      !e.allDay && e.recurrenceType == RecurrenceType.solar;

  void _timezones() {
    final starts = <String, DateTime>{};
    for (final e in data.events.where(_needsZone)) {
      final old = starts[e.timezone];
      if (old == null || e.startAt.isBefore(old)) {
        starts[e.timezone] = e.startAt;
      }
    }
    starts.forEach((name, first) {
      final location = timeZoneOf(name);
      void observance(tz.TimeZone zone, Duration from, String start) {
        final kind = zone.isDst ? 'DAYLIGHT' : 'STANDARD';
        _line('BEGIN:$kind');
        _line('DTSTART:$start');
        _line('TZOFFSETFROM:${_offset(from)}');
        _line('TZOFFSETTO:${_offset(zone.offset)}');
        _line('TZNAME:${zone.abbreviation}');
        _line('END:$kind');
      }

      _line('BEGIN:VTIMEZONE');
      _line('TZID:$name');
      var zone = location.timeZone(first.millisecondsSinceEpoch);
      observance(zone, zone.offset, '19000101T000000');
      for (final (i, at) in location.transitionAt.indexed) {
        if (at <= first.millisecondsSinceEpoch) continue;
        final next = location.zones[location.transitionZone[i]];
        final local = DateTime.fromMillisecondsSinceEpoch(
          at,
          isUtc: true,
        ).add(zone.offset);
        observance(next, zone.offset, _dateTime(local));
        zone = next;
      }
      _line('END:VTIMEZONE');
    });
  }

  static String _offset(Duration offset) {
    final minutes = offset.inMinutes.abs();
    return '${offset.isNegative ? '-' : '+'}'
        '${_two(minutes ~/ 60)}${_two(minutes % 60)}';
  }

  void _event(Event e) {
    final exceptions = [
      for (final x in data.exceptions)
        if (x.eventId == e.id) x,
    ];
    final recurrence = e.recurrence;
    final base = Occurrence.base(e);
    _begin(e, base, uid: e.id);
    if (recurrence is LunarRecurrence) {
      _line('$lunarProperty:${_lunar(recurrence, e.timezone)}');
    }
    if (recurrence is SolarRecurrence) {
      _line(_rrule(recurrence, e));
      for (final x in exceptions) {
        if (x.cancelled) _line(_at('EXDATE', e, x.originalDate));
      }
    }
    _reminders(ReminderOwner.event, e.id, e.title);
    _line('END:VEVENT');

    switch (recurrence) {
      case null:
        return;
      case SolarRecurrence():
        final changed = {
          for (final x in exceptions)
            if (!x.cancelled) x.originalDate: x,
        };
        for (final MapEntry(key: day, value: x) in changed.entries) {
          _begin(e, _changed(e, x), uid: e.id);
          _line(_at('RECURRENCE-ID', e, day));
          _reminders(ReminderOwner.event, e.id, x.title ?? e.title);
          _line('END:VEVENT');
        }
      case LunarRecurrence(:final month):
        final last = DateTime.utc(now.year + (month == null ? 2 : 10), 12, 31);
        for (final o in expandEvent(
          e,
          exceptions,
          addDays(base.firstDay, 1),
          last,
        )) {
          if (o.originalDay == base.originalDay) continue;
          _begin(e, o, uid: '${e.id}-${_date(o.originalDay)}');
          _line('$copyProperty:1');
          _reminders(ReminderOwner.event, e.id, o.title);
          _line('END:VEVENT');
        }
    }
  }

  /// Lần sửa riêng, kể cả khi chỉ đổi tên mà không đổi giờ.
  static Occurrence _changed(Event e, EventException x) {
    final start = x.startAt ?? _startOn(e, x.originalDate);
    return Occurrence(
      event: e,
      originalDay: x.originalDate,
      title: x.title ?? e.title,
      note: x.note ?? e.note,
      location: x.location ?? e.location,
      allDay: x.allDay ?? e.allDay,
      startAt: start,
      endAt: x.endAt ?? start.add(e.endAt.difference(e.startAt)),
    );
  }

  /// Lúc bắt đầu của lần lặp rơi vào [day], cùng giờ đồng hồ với lần gốc.
  static DateTime _startOn(Event e, DateTime day) {
    if (e.allDay) return day;
    final location = timeZoneOf(e.timezone);
    final wall = tz.TZDateTime.from(e.startAt, location);
    return tz.TZDateTime(
      location,
      day.year,
      day.month,
      day.day,
      wall.hour,
      wall.minute,
      wall.second,
    ).toUtc();
  }

  void _begin(Event e, Occurrence o, {required String uid}) {
    _line('BEGIN:VEVENT');
    _line('UID:$uid$uidSuffix');
    _line('DTSTAMP:${_utc(now)}');
    _line('CREATED:${_utc(e.createdAt)}');
    _line('LAST-MODIFIED:${_utc(e.updatedAt)}');
    if (o.allDay) {
      _line('DTSTART;VALUE=DATE:${_date(o.startAt)}');
      _line('DTEND;VALUE=DATE:${_date(o.endAt)}');
    } else if (_needsZone(e)) {
      final location = timeZoneOf(e.timezone);
      for (final (name, time) in [('DTSTART', o.startAt), ('DTEND', o.endAt)]) {
        final wall = tz.TZDateTime.from(time, location);
        _line('$name;TZID=${e.timezone}:${_dateTime(wall)}');
      }
    } else {
      _line('DTSTART:${_utc(o.startAt)}');
      _line('DTEND:${_utc(o.endAt)}');
    }
    // SUMMARY trống làm vài app hiện sự kiện không tên.
    _text('SUMMARY', o.title);
    _text('DESCRIPTION', o.note);
    _text('LOCATION', o.location);
  }

  /// Dòng chỉ tới lần lặp của ngày [day], cùng dạng với DTSTART.
  static String _at(String name, Event e, DateTime day) {
    if (e.allDay) return '$name;VALUE=DATE:${_date(day)}';
    final wall = tz.TZDateTime.from(_startOn(e, day), timeZoneOf(e.timezone));
    return '$name;TZID=${e.timezone}:${_dateTime(wall)}';
  }

  static String _rrule(SolarRecurrence recurrence, Event e) {
    final until = recurrence.until;
    if (until == null) return recurrence.rrule;
    final String value;
    if (e.allDay) {
      value = _date(until);
    } else {
      // Chuẩn .ics bắt buộc UNTIL là giờ UTC thật.
      value = _utc(
        tz.TZDateTime(
          timeZoneOf(e.timezone),
          until.year,
          until.month,
          until.day,
          23,
          59,
          59,
        ).toUtc(),
      );
    }
    return recurrence.rrule.replaceFirst(RegExp('UNTIL=[^;]*'), 'UNTIL=$value');
  }

  static String _lunar(LunarRecurrence r, String timezone) => [
    'DAY=${r.day}',
    if (r.month != null) ...[
      'MONTH=${r.month}',
      'LEAP=${r.isLeap ? 1 : 0}',
      'BOTH=${r.includeLeap ? 1 : 0}',
    ],
    if (r.until case final until?) 'UNTIL=${_date(until)}',
    'TZ=$timezone',
  ].join(';');

  void _task(Task t) {
    _line('BEGIN:VTODO');
    _line('UID:${t.id}$uidSuffix');
    _line('DTSTAMP:${_utc(now)}');
    _line('CREATED:${_utc(t.createdAt)}');
    _line('LAST-MODIFIED:${_utc(t.updatedAt)}');
    if (t.dueAt case final due?) {
      _line(t.dueAllDay ? 'DUE;VALUE=DATE:${_date(due)}' : 'DUE:${_utc(due)}');
    }
    _text('SUMMARY', t.title);
    _text('DESCRIPTION', t.note);
    if (t.priority > 0) _line('PRIORITY:1');
    if (t.doneAt case final done?) {
      _line('STATUS:COMPLETED');
      _line('COMPLETED:${_utc(done)}');
    }
    _reminders(ReminderOwner.task, t.id, t.title);
    _line('END:VTODO');
  }

  void _reminders(ReminderOwner type, String id, String title) {
    for (final r in data.reminders) {
      if (r.ownerType != type || r.ownerId != id) continue;
      final sign = r.minutesBefore > 0 ? '-' : '';
      // Công việc chỉ có hạn, không có giờ bắt đầu, nên tính từ hạn.
      final related = type == ReminderOwner.task ? ';RELATED=END' : '';
      _line('BEGIN:VALARM');
      _line('ACTION:DISPLAY');
      _line('TRIGGER$related:${sign}PT${r.minutesBefore.abs()}M');
      _text('DESCRIPTION', title);
      _line('END:VALARM');
    }
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';

  static String _dateTime(DateTime d) =>
      '${_date(d)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}';

  static String _utc(DateTime d) => '${_dateTime(d.toUtc())}Z';
}
