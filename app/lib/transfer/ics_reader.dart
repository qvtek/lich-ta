import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../data/days.dart';
import '../data/occurrence.dart';
import '../data/planner_data.dart';
import '../lunar/lunar_calendar.dart';
import '../recurrence/recurrence.dart';
import 'ics_writer.dart';

/// Kết quả đọc file .ics.
class IcsResult {
  const IcsResult(this.data, {required this.failed, required this.simplified});

  final PlannerData data;

  /// Số mục không đọc được, đã bỏ qua.
  final int failed;

  /// Số mục có kiểu lặp chưa hỗ trợ, chỉ lấy được lần đầu.
  final int simplified;
}

/// Đọc một hoặc nhiều file .ics. Giờ không ghi múi giờ thì theo [timezone].
///
/// Cùng một mục trong file luôn cho cùng id, nên nhập lại không bị nhân đôi.
IcsResult readIcs(
  List<String> texts, {
  required String timezone,
  required DateTime now,
}) {
  final reader = _IcsReader(timezone, now.toUtc());
  for (final text in texts) {
    reader.read(text);
  }
  return IcsResult(
    PlannerData(
      events: reader.events.values.toList(),
      exceptions: reader.exceptions.values.toList(),
      tasks: reader.tasks.values.toList(),
      reminders: reader.reminders.values.toList(),
    ),
    failed: reader.failed,
    simplified: reader.simplified,
  );
}

class _Property {
  _Property(this.name, this.params, this.value);

  final String name;
  final Map<String, String> params;
  final String value;
}

class _Component {
  _Component(this.name);

  final String name;
  final properties = <_Property>[];
  final children = <_Component>[];

  _Property? operator [](String name) =>
      properties.where((p) => p.name == name).firstOrNull;

  Iterable<_Property> all(String name) =>
      properties.where((p) => p.name == name);

  String text(String name) => _plain(_unescape(this[name]?.value ?? ''));
}

/// Một mốc trong file: ngày trên lịch, hoặc thời điểm UTC kèm múi giờ.
class _Moment {
  _Moment.date(this.at) : isDate = true, zone = null;
  _Moment.time(this.at, this.zone) : isDate = false;

  final DateTime at;
  final bool isDate;
  final String? zone;

  /// Ngày trên lịch khi nhìn từ múi giờ [name].
  DateTime dayIn(String name) =>
      dayOf(isDate ? at : tz.TZDateTime.from(at, timeZoneOf(name)));
}

class _IcsReader {
  _IcsReader(this.deviceZone, this.now);

  final String deviceZone;
  final DateTime now;

  final events = <String, Event>{};
  final exceptions = <(String, DateTime), EventException>{};
  final tasks = <String, Task>{};
  final reminders = <String, Reminder>{};
  int failed = 0;
  int simplified = 0;

  /// Múi giờ của file đang đọc.
  late String _zone;
  Map<String, String> _zones = {};

  void read(String text) {
    final root = _parse(text);
    for (final calendar in root.children.where((c) => c.name == 'VCALENDAR')) {
      _zone =
          findTimeZone(calendar['X-WR-TIMEZONE']?.value ?? '') ?? deviceZone;
      _zones = {
        for (final z in calendar.children.where((c) => c.name == 'VTIMEZONE'))
          z['TZID']?.value ?? '': _zoneOf(z),
      };
      final own = calendar.children
          .where((c) => c.name == 'VEVENT' && c[copyProperty] == null)
          .toList();
      // Mục đã có từ file trước trong cùng .zip thì bỏ cả phần sửa riêng.
      final seen = events.keys.toSet();
      for (final c in own.where((c) => c['RECURRENCE-ID'] == null)) {
        _try(() => _event(c));
      }
      for (final c in own.where((c) => c['RECURRENCE-ID'] != null)) {
        _try(() => _override(c, seen));
      }
      for (final c in calendar.children.where((c) => c.name == 'VTODO')) {
        _try(() => _task(c));
      }
    }
  }

  void _try(void Function() read) {
    try {
      read();
    } catch (_) {
      // Một mục viết sai không được làm hỏng cả file.
      failed++;
    }
  }

  static _Component _parse(String text) {
    final root = _Component('');
    final stack = [root];
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp('\n[ \t]'), '')
        .split('\n');
    for (final line in lines) {
      final p = _property(line);
      if (p == null) continue;
      if (p.name == 'BEGIN') {
        final child = _Component(p.value.trim().toUpperCase());
        stack.last.children.add(child);
        stack.add(child);
      } else if (p.name == 'END') {
        if (stack.length > 1) stack.removeLast();
      } else {
        stack.last.properties.add(p);
      }
    }
    return root;
  }

  static final _paramPattern = RegExp(';([^=;:]+)=((?:"[^"]*"|[^";:])*)');
  static final _linePattern = RegExp(
    '^([A-Za-z0-9-]+)((?:;[^=;:]+=(?:"[^"]*"|[^";:])*)*):(.*)\$',
  );

  static _Property? _property(String line) {
    final match = _linePattern.firstMatch(line);
    if (match == null) return null;
    return _Property(match[1]!.toUpperCase(), {
      for (final p in _paramPattern.allMatches(match[2]!))
        p[1]!.toUpperCase(): p[2]!.replaceAll('"', ''),
    }, match[3]!);
  }

  /// Tên múi giờ lạ thì đoán theo độ lệch giờ ghi trong file.
  String _zoneOf(_Component zone) {
    final known = findTimeZone(zone['TZID']?.value ?? '');
    if (known != null) return known;
    final standard = zone.children
        .where((c) => c.name == 'STANDARD')
        .lastOrNull;
    final match = RegExp(r'^([+-])(\d\d)(\d\d)')
        .firstMatch(standard?['TZOFFSETTO']?.value ?? '');
    if (match == null || match[3] != '00') return _zone;
    final hours = int.parse(match[2]!);
    if (match[1] == '+' && hours == 7) return 'Asia/Ho_Chi_Minh';
    if (hours == 0) return 'UTC';
    // Tên Etc/GMT ghi dấu ngược với cách viết thường.
    return findTimeZone('Etc/GMT${match[1] == '+' ? '-' : '+'}$hours') ?? _zone;
  }

  _Moment _moment(_Property p, {String? value}) {
    final match = RegExp(r'^(\d{4})(\d\d)(\d\d)(?:T(\d\d)(\d\d)(\d\d)?(Z)?)?$')
        .firstMatch((value ?? p.value).trim());
    if (match == null) throw FormatException(p.value);
    int n(int group) => int.parse(match[group] ?? '0');
    if (match[4] == null) {
      return _Moment.date(DateTime.utc(n(1), n(2), n(3)));
    }
    if (match[7] != null) {
      return _Moment.time(
        DateTime.utc(n(1), n(2), n(3), n(4), n(5), n(6)),
        'UTC',
      );
    }
    final id = p.params['TZID'];
    final zone = id == null ? _zone : _zones[id] ?? findTimeZone(id) ?? _zone;
    return _Moment.time(
      _utc(tz.TZDateTime(timeZoneOf(zone), n(1), n(2), n(3), n(4), n(5), n(6))),
      zone,
    );
  }

  static DateTime _utc(DateTime time) => DateTime.fromMillisecondsSinceEpoch(
    time.millisecondsSinceEpoch,
    isUtc: true,
  );

  static String _id(String uid) => uid.endsWith(uidSuffix)
      ? uid.substring(0, uid.length - uidSuffix.length)
      : const Uuid().v5(Namespace.url.value, 'ics:$uid');

  static String _uid(_Component c, DateTime start) =>
      c['UID']?.value.trim() ?? '${c.text('SUMMARY')}|$start';

  /// Giờ bắt đầu và kết thúc theo quy ước của bảng Events.
  ({_Moment start, DateTime end}) _span(_Component c) {
    final start = _moment(c['DTSTART']!);
    final endProperty = c['DTEND'];
    final duration = c['DURATION'];
    DateTime end;
    if (endProperty != null) {
      end = _moment(endProperty).at;
    } else if (duration != null) {
      end = start.at.add(Duration(minutes: _minutes(duration.value)));
    } else {
      end = start.at;
    }
    if (start.isDate) {
      end = dayOf(end);
      if (!end.isAfter(start.at)) end = addDays(start.at, 1);
    } else if (end.isBefore(start.at)) {
      end = start.at;
    }
    return (start: start, end: end);
  }

  void _event(_Component c) {
    if (c['STATUS']?.value.toUpperCase() == 'CANCELLED') return;
    var (:start, :end) = _span(c);
    final uid = _uid(c, start.at);
    final id = _id(uid);
    if (events.containsKey(id)) return;

    final ruleText = c['RRULE']?.value;
    // Sinh nhật không rõ năm hay được ghi từ năm 1604; dời lên năm nhuận đầu
    // tiên mà app hỗ trợ.
    if (ruleText != null && start.at.year < minSupportedYear) {
      final length = end.difference(start.at);
      final moved = start.at.copyWith(year: 1904);
      start = start.isDate
          ? _Moment.date(moved)
          : _Moment.time(moved, start.zone);
      end = moved.add(length);
    }
    if (start.at.year < minSupportedYear || start.at.year > maxSupportedYear) {
      throw const FormatException('ngoài phạm vi');
    }

    final lunar = _lunar(c[lunarProperty]?.value);
    final Recurrence? recurrence;
    var zone = start.zone ?? _zone;
    if (lunar != null) {
      recurrence = lunar.rule;
      zone = lunar.zone ?? zone;
    } else if (ruleText != null) {
      recurrence = _rule(ruleText, start, zone);
      if (recurrence == null) simplified++;
    } else {
      recurrence = null;
      // Giờ UTC của một lần duy nhất không nói lên múi giờ người dùng.
      if (zone == 'UTC') zone = _zone;
    }

    Event build(String id, DateTime start, DateTime end, Recurrence? rule) {
      final lunar = rule is LunarRecurrence ? rule : null;
      return Event(
        id: id,
        title: c.text('SUMMARY'),
        note: c.text('DESCRIPTION'),
        location: c.text('LOCATION'),
        startAt: start,
        endAt: end,
        allDay: c['DTSTART']!.value.trim().length == 8,
        timezone: zone,
        calendarId: defaultCalendarId,
        recurrenceType: switch (rule) {
          null => RecurrenceType.none,
          SolarRecurrence() => RecurrenceType.solar,
          LunarRecurrence() => RecurrenceType.lunar,
        },
        rrule: rule is SolarRecurrence ? rule.rrule : null,
        lunarDay: lunar?.day,
        lunarMonth: lunar?.month,
        lunarLeap: lunar?.isLeap,
        lunarFreq: lunar == null
            ? null
            : lunar.month == null
            ? LunarFrequency.monthly
            : LunarFrequency.yearly,
        lunarIncludeLeap: lunar?.includeLeap ?? false,
        lunarUntil: lunar?.until,
        createdAt: now,
        updatedAt: now,
      );
    }

    events[id] = build(id, start.at, end, recurrence);
    _alarms(c, ReminderOwner.event, id);

    for (final p in c.all('EXDATE')) {
      for (final value in p.value.split(',')) {
        final day = _moment(p, value: value).dayIn(zone);
        exceptions[(id, day)] = EventException(
          eventId: id,
          originalDate: day,
          cancelled: true,
          updatedAt: now,
        );
      }
    }
    // Các ngày liệt kê thêm thì thành sự kiện riêng.
    for (final p in c.all('RDATE')) {
      if (p.params['VALUE'] == 'PERIOD') continue;
      for (final value in p.value.split(',')) {
        final at = _moment(p, value: value);
        if (at.at == start.at) continue;
        final extra = _id('$uid|${at.at.toIso8601String()}');
        events[extra] = build(
          extra,
          at.at,
          at.at.add(end.difference(start.at)),
          null,
        );
        _alarms(c, ReminderOwner.event, extra);
      }
    }
  }

  /// null nếu app chưa hiểu quy tắc này.
  static SolarRecurrence? _rule(String text, _Moment start, String zone) {
    final parts = {
      for (final part in text.trim().split(';'))
        if (part.split('=') case [final key, final value])
          key.toUpperCase(): value.toUpperCase(),
    };
    // Giờ lấy theo DTSTART, app không lặp nhiều lần trong một ngày.
    parts
      ..remove('BYHOUR')
      ..remove('BYMINUTE')
      ..remove('BYSECOND');
    final until = parts.remove('UNTIL');
    final wall = tz.TZDateTime.from(start.at, timeZoneOf(zone));
    final startDay = start.dayIn(zone);
    if (until != null) {
      parts['UNTIL'] = '${_lastDay(until, start, wall, zone)}T235959Z';
    }
    try {
      final rule = SolarRecurrence(
        'RRULE:${[for (final e in parts.entries) '${e.key}=${e.value}'].join(';')}',
      );
      if (rule.frequency == null) return null;
      // Thử chạy, có quy tắc đọc được mà tính thì lỗi.
      rule
          .days(start: startDay, from: startDay, to: addDays(startDay, 400))
          .take(3)
          .toList();
      return rule.simplified(startDay) ?? rule;
    } catch (_) {
      return null;
    }
  }

  /// Ngày cuối còn lặp, theo lịch ở múi giờ của sự kiện, dạng yyyyMMdd.
  static String _lastDay(
    String until,
    _Moment start,
    DateTime startWall,
    String zone,
  ) {
    final match = RegExp(r'^(\d{4})(\d\d)(\d\d)(?:T(\d\d)(\d\d)(\d\d)(Z)?)?$')
        .firstMatch(until);
    if (match == null) throw FormatException(until);
    int n(int group) => int.parse(match[group] ?? '0');
    var day = DateTime.utc(n(1), n(2), n(3));
    if (match[4] != null && !start.isDate) {
      final time = DateTime.utc(n(1), n(2), n(3), n(4), n(5), n(6));
      final wall = match[7] == null
          ? time
          : tz.TZDateTime.from(time, timeZoneOf(zone));
      day = dayOf(wall);
      // Hết hạn trước giờ của sự kiện thì ngày đó không còn lặp.
      int seconds(DateTime t) => t.hour * 3600 + t.minute * 60 + t.second;
      if (seconds(wall) < seconds(startWall)) day = addDays(day, -1);
    }
    return day.toIso8601String().substring(0, 10).replaceAll('-', '');
  }

  static ({LunarRecurrence rule, String? zone})? _lunar(String? text) {
    if (text == null) return null;
    final parts = {
      for (final part in text.split(';'))
        if (part.split('=') case [final key, final value]) key: value,
    };
    final day = int.parse(parts['DAY']!);
    final month = int.tryParse(parts['MONTH'] ?? '');
    if (day < 1 || day > 30 || (month != null && (month < 1 || month > 12))) {
      throw FormatException(text);
    }
    final until = parts['UNTIL'];
    final last = until == null ? null : dayOf(DateTime.parse(until));
    return (
      zone: findTimeZone(parts['TZ'] ?? ''),
      rule: month == null
          ? LunarRecurrence.monthly(day: day, until: last)
          : LunarRecurrence.yearly(
              day: day,
              month: month,
              isLeap: parts['LEAP'] == '1',
              includeLeap: parts['BOTH'] == '1',
              until: last,
            ),
    );
  }

  void _override(_Component c, Set<String> seen) {
    final uid = _uid(c, now);
    final id = _id(uid);
    if (seen.contains(id)) return;
    final event = events[id];
    final original = _moment(c['RECURRENCE-ID']!);
    final cancelled = c['STATUS']?.value.toUpperCase() == 'CANCELLED';
    if (event == null || event.recurrenceType == RecurrenceType.none) {
      // Chỉ được mời một lần của chuỗi thì file không có sự kiện gốc.
      if (cancelled) return;
      c.properties
        ..removeWhere((p) => p.name == 'UID' || p.name == 'RRULE')
        ..add(_Property('UID', {}, '$uid|${original.at.toIso8601String()}'));
      _event(c);
      return;
    }
    final day = original.dayIn(event.timezone);
    final (:start, :end) = _span(c);
    String? changed(String value, String old) => value == old ? null : value;
    exceptions[(id, day)] = EventException(
      eventId: id,
      originalDate: day,
      cancelled: cancelled,
      title: changed(c.text('SUMMARY'), event.title),
      note: changed(c.text('DESCRIPTION'), event.note),
      location: changed(c.text('LOCATION'), event.location),
      startAt: start.at,
      endAt: end,
      allDay: start.isDate,
      updatedAt: now,
    );
  }

  void _task(_Component c) {
    final dueProperty = c['DUE'] ?? c['DTSTART'];
    final due = dueProperty == null ? null : _moment(dueProperty);
    final id = _id(_uid(c, due?.at ?? now));
    if (tasks.containsKey(id)) return;
    final completed = c['COMPLETED'];
    final done =
        completed != null || c['STATUS']?.value.toUpperCase() == 'COMPLETED';
    final priority = int.tryParse(c['PRIORITY']?.value ?? '') ?? 0;
    tasks[id] = Task(
      id: id,
      title: c.text('SUMMARY'),
      note: c.text('DESCRIPTION'),
      dueAt: due?.at,
      dueAllDay: due?.isDate ?? true,
      doneAt: !done
          ? null
          : completed == null
          ? now
          : _moment(completed).at,
      // Chuẩn .ics: 1 đến 4 là cao.
      priority: priority >= 1 && priority <= 4 ? 1 : 0,
      createdAt: now,
      updatedAt: now,
    );
    if (due != null) _alarms(c, ReminderOwner.task, id);
  }

  void _alarms(_Component c, ReminderOwner type, String ownerId) {
    for (final alarm in c.children.where((c) => c.name == 'VALARM')) {
      final trigger = alarm['TRIGGER'];
      if (trigger == null ||
          trigger.params['VALUE'] == 'DATE-TIME' ||
          alarm['ACTION']?.value.toUpperCase() == 'NONE') {
        continue;
      }
      // Tính từ lúc kết thúc thì app không có; riêng công việc chỉ có hạn.
      if (type == ReminderOwner.event && trigger.params['RELATED'] == 'END') {
        continue;
      }
      final int minutes;
      try {
        minutes = -_minutes(trigger.value);
      } on FormatException {
        continue;
      }
      final id = const Uuid().v5(Namespace.url.value, '$ownerId|$minutes');
      reminders[id] = Reminder(
        id: id,
        ownerType: type,
        ownerId: ownerId,
        minutesBefore: minutes,
        updatedAt: now,
      );
    }
  }

  static final _durationPattern = RegExp(
    r'^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:\d+S)?)?$',
  );

  /// Độ dài kiểu "-P1DT2H", tính bằng phút.
  static int _minutes(String text) {
    final match = _durationPattern.firstMatch(text.trim());
    if (match == null) throw FormatException(text);
    int n(int group) => int.parse(match[group] ?? '0');
    final total = ((n(2) * 7 + n(3)) * 24 + n(4)) * 60 + n(5);
    return match[1] == '-' ? -total : total;
  }
}

String _unescape(String text) => text.replaceAllMapped(
  RegExp(r'\\(.)'),
  (m) => m[1] == 'n' || m[1] == 'N' ? '\n' : m[1]!,
);

/// Google Lịch ghi mô tả bằng HTML; app chỉ hiện chữ thường.
String _plain(String text) {
  if (!RegExp(
    r'<(br|p|a|b|i|u|ul|ol|li|span|div|html-blob)\b[^>]*>',
    caseSensitive: false,
  ).hasMatch(text)) {
    return text.trim();
  }
  return text
      .replaceAll(
        RegExp(r'<br\s*/?>|</p>|</li>|</div>', caseSensitive: false),
        '\n',
      )
      .replaceAll(RegExp('<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .trim();
}
