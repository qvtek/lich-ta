import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../recurrence/recurrence.dart';
import 'database.dart';
import 'days.dart';
import 'occurrence.dart';

/// Nội dung người dùng nhập cho một sự kiện.
class EventDraft {
  /// Sự kiện có giờ; [start] và [end] theo giờ của máy.
  EventDraft.timed({
    required this.title,
    required DateTime start,
    required DateTime end,
    this.location = '',
    this.note = '',
    this.recurrence,
  }) : allDay = false,
       startAt = start.toUtc(),
       endAt = end.toUtc();

  /// Sự kiện cả ngày, tính cả [lastDay].
  EventDraft.allDay({
    required this.title,
    required DateTime firstDay,
    required DateTime lastDay,
    this.location = '',
    this.note = '',
    this.recurrence,
  }) : allDay = true,
       startAt = dayOf(firstDay),
       endAt = addDays(lastDay, 1);

  final String title;
  final String location;
  final String note;
  final bool allDay;
  final DateTime startAt;
  final DateTime endAt;

  /// null là không lặp.
  final Recurrence? recurrence;
}

/// Nội dung người dùng nhập cho một công việc.
class TaskDraft {
  /// [due] theo giờ của máy; [dueAllDay] thì chỉ lấy phần ngày.
  TaskDraft({
    required this.title,
    DateTime? due,
    this.dueAllDay = true,
    this.important = false,
    this.note = '',
  }) : dueAt = due == null ? null : (dueAllDay ? dayOf(due) : due.toUtc());

  final String title;
  final String note;
  final DateTime? dueAt;
  final bool dueAllDay;
  final bool important;
}

/// Đọc và ghi sự kiện, công việc trong máy.
class PlannerRepository {
  PlannerRepository(
    this._db, {
    required this._timezone,
    this._now = DateTime.now,
  });

  final AppDatabase _db;
  final Future<String> Function() _timezone;
  final DateTime Function() _now;

  DateTime get _utcNow => _now().toUtc();

  /// Mọi lần diễn ra của sự kiện trong các ngày từ [first] đến hết [last].
  Stream<List<Occurrence>> watchOccurrences(DateTime first, DateTime last) {
    final events = _db.events;
    final exceptions = _db.eventExceptions;
    final query =
        _db.select(events).join([
          leftOuterJoin(
            exceptions,
            exceptions.eventId.equalsExp(events.id) &
                exceptions.deletedAt.isNull(),
          ),
        ])..where(
          events.deletedAt.isNull() &
              // Lấy dư một ngày mỗi đầu cho mọi múi giờ, lọc đúng ở dưới.
              (events.recurrenceType.equalsValue(RecurrenceType.none).not() |
                  (events.startAt.isSmallerThanValue(addDays(last, 2)) &
                      events.endAt.isBiggerOrEqualValue(addDays(first, -1)))),
        );
    return query.watch().map((rows) {
      final byEvent = <Event, List<EventException>>{};
      for (final row in rows) {
        final list = byEvent.putIfAbsent(row.readTable(events), () => []);
        final exception = row.readTableOrNull(exceptions);
        if (exception != null) list.add(exception);
      }
      return [
        for (final MapEntry(:key, :value) in byEvent.entries)
          ...expandEvent(key, value, first, last),
      ]..sort(_byTime);
    });
  }

  static int _byTime(Occurrence a, Occurrence b) {
    if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
    final byStart = a.startAt.compareTo(b.startAt);
    return byStart != 0 ? byStart : a.title.compareTo(b.title);
  }

  /// Mọi công việc: có hạn trước, gần nhất trước; cùng hạn thì quan trọng trước.
  Stream<List<Task>> watchTasks() {
    final query = _db.select(_db.tasks)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.asc(t.dueAt, nulls: NullsOrder.last),
        (t) => OrderingTerm.desc(t.priority),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);
    return query.watch();
  }

  /// Thêm mới, hoặc sửa nếu có [id]. Sự kiện lặp thì sửa mọi lần.
  Future<void> saveEvent(EventDraft draft, {String? id}) async {
    final now = _utcNow;
    final timezone = await _timezone();
    final values = _recurrenceColumns(draft.recurrence).copyWith(
      title: Value(draft.title),
      note: Value(draft.note),
      location: Value(draft.location),
      allDay: Value(draft.allDay),
      startAt: Value(draft.startAt),
      endAt: Value(draft.endAt),
      timezone: Value(timezone),
      updatedAt: Value(now),
    );
    if (id == null) {
      await _db
          .into(_db.events)
          .insert(
            values.copyWith(
              id: Value(const Uuid().v4()),
              calendarId: const Value(defaultCalendarId),
              createdAt: Value(now),
            ),
          );
      return;
    }
    await _db.transaction(() async {
      final old = await (_db.select(
        _db.events,
      )..where((e) => e.id.equals(id))).getSingle();
      final keepsRule =
          old.startAt == draft.startAt &&
          old.allDay == draft.allDay &&
          values.recurrenceType.value == old.recurrenceType &&
          values.rrule.value == old.rrule &&
          values.lunarDay.value == old.lunarDay &&
          values.lunarMonth.value == old.lunarMonth;
      // Không đổi giờ và ngày lặp thì giữ múi giờ gốc, để đi xa sửa tên không
      // làm lệch. Có đổi thì các thứ vừa chọn là theo giờ của máy.
      await _updateEvent(
        id,
        keepsRule ? values.copyWith(timezone: const Value.absent()) : values,
      );
      // Đổi ngày hay quy tắc lặp thì các lần sửa riêng không còn khớp ngày.
      final updated = await (_db.select(
        _db.events,
      )..where((e) => e.id.equals(id))).getSingle();
      if (_schedule(old) != _schedule(updated)) {
        await (_db.update(
          _db.eventExceptions,
        )..where((x) => x.eventId.equals(id) & x.deletedAt.isNull())).write(
          EventExceptionsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  static EventsCompanion _recurrenceColumns(Recurrence? recurrence) {
    final lunar = recurrence is LunarRecurrence ? recurrence : null;
    return EventsCompanion(
      recurrenceType: Value(switch (recurrence) {
        null => RecurrenceType.none,
        SolarRecurrence() => RecurrenceType.solar,
        LunarRecurrence() => RecurrenceType.lunar,
      }),
      rrule: Value(recurrence is SolarRecurrence ? recurrence.rrule : null),
      lunarDay: Value(lunar?.day),
      lunarMonth: Value(lunar?.month),
      lunarLeap: Value(lunar?.isLeap),
      lunarFreq: Value(switch (lunar) {
        null => null,
        LunarRecurrence(month: null) => LunarFrequency.monthly,
        _ => LunarFrequency.yearly,
      }),
      lunarIncludeLeap: Value(lunar?.includeLeap ?? false),
      lunarUntil: Value(lunar?.until),
    );
  }

  /// Những gì quyết định các ngày lặp, không tính ngày kết thúc.
  static Object _schedule(Event e) => (
    ruleStartDay(e),
    e.recurrenceType,
    e.rrule?.replaceAll(RegExp(';UNTIL=[^;]*'), ''),
    e.lunarDay,
    e.lunarMonth,
    e.lunarLeap,
    e.lunarFreq,
    e.lunarIncludeLeap,
  );

  /// Sửa riêng một lần của sự kiện lặp.
  Future<void> saveOccurrence(Occurrence occurrence, EventDraft draft) {
    final event = occurrence.event;
    Value<String?> changed(String value, String original) =>
        Value(value == original ? null : value);
    final sameTime =
        draft.allDay == occurrence.allDay &&
        draft.startAt == occurrence.startAt &&
        draft.endAt == occurrence.endAt;
    return _saveException(
      occurrence,
      EventExceptionsCompanion(
        title: changed(draft.title, event.title),
        note: changed(draft.note, event.note),
        location: changed(draft.location, event.location),
        startAt: sameTime ? const Value.absent() : Value(draft.startAt),
        endAt: sameTime ? const Value.absent() : Value(draft.endAt),
        allDay: sameTime ? const Value.absent() : Value(draft.allDay),
      ),
    );
  }

  /// Bỏ một lần của sự kiện lặp; [cancelled] false để hoàn tác.
  Future<void> setOccurrenceCancelled(Occurrence occurrence, bool cancelled) =>
      _saveException(
        occurrence,
        EventExceptionsCompanion(cancelled: Value(cancelled)),
      );

  Future<void> _saveException(
    Occurrence occurrence,
    EventExceptionsCompanion values,
  ) => _db
      .into(_db.eventExceptions)
      .insertOnConflictUpdate(
        values.copyWith(
          eventId: Value(occurrence.event.id),
          originalDate: Value(occurrence.originalDay),
          updatedAt: Value(_utcNow),
          deletedAt: const Value(null),
        ),
      );

  /// Thêm mới, hoặc sửa nếu có [id].
  Future<void> saveTask(TaskDraft draft, {String? id}) async {
    final now = _utcNow;
    final values = TasksCompanion(
      title: Value(draft.title),
      note: Value(draft.note),
      dueAt: Value(draft.dueAt),
      dueAllDay: Value(draft.dueAllDay),
      priority: Value(draft.important ? 1 : 0),
      updatedAt: Value(now),
    );
    if (id != null) {
      await _updateTask(id, values);
      return;
    }
    await _db
        .into(_db.tasks)
        .insert(
          values.copyWith(id: Value(const Uuid().v4()), createdAt: Value(now)),
        );
  }

  Future<void> setTaskDone(String id, bool done) => _updateTask(
    id,
    TasksCompanion(
      doneAt: Value(done ? _utcNow : null),
      updatedAt: Value(_utcNow),
    ),
  );

  /// Xoá mềm; gọi lại với [deleted] false để hoàn tác.
  Future<void> setEventDeleted(String id, bool deleted) => _updateEvent(
    id,
    EventsCompanion(
      deletedAt: Value(deleted ? _utcNow : null),
      updatedAt: Value(_utcNow),
    ),
  );

  /// Xoá mềm; gọi lại với [deleted] false để hoàn tác.
  Future<void> setTaskDeleted(String id, bool deleted) => _updateTask(
    id,
    TasksCompanion(
      deletedAt: Value(deleted ? _utcNow : null),
      updatedAt: Value(_utcNow),
    ),
  );

  Future<void> _updateEvent(String id, EventsCompanion values) =>
      (_db.update(_db.events)..where((e) => e.id.equals(id))).write(values);

  Future<void> _updateTask(String id, TasksCompanion values) =>
      (_db.update(_db.tasks)..where((t) => t.id.equals(id))).write(values);
}
