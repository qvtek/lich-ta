import 'package:drift/drift.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:uuid/uuid.dart';

import '../recurrence/recurrence.dart';
import 'database.dart';
import 'days.dart';
import 'occurrence.dart';
import 'planner_data.dart';
import '../sync/sync_store.dart';

/// Múi giờ đang đặt trên máy, ví dụ Asia/Ho_Chi_Minh.
Future<String> deviceTimezone() async =>
    (await FlutterTimezone.getLocalTimezone()).identifier;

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
    this.reminders = const [],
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
    this.reminders = const [],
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

  /// Số phút nhắc trước, xem reminder_time.dart.
  final List<int> reminders;
}

/// Nội dung người dùng nhập cho một công việc.
class TaskDraft {
  /// [due] theo giờ của máy; [dueAllDay] thì chỉ lấy phần ngày.
  TaskDraft({
    required this.title,
    DateTime? due,
    this.dueAllDay = true,
    this.important = false,
    this.reminders = const [],
    this.note = '',
  }) : dueAt = due == null ? null : (dueAllDay ? dayOf(due) : due.toUtc());

  final String title;
  final String note;
  final DateTime? dueAt;
  final bool dueAllDay;
  final bool important;

  /// Số phút nhắc trước, xem reminder_time.dart.
  final List<int> reminders;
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

  /// Sao lưu, khôi phục, nhập và xuất.
  late final transfer = PlannerTransfer(_db);

  /// Phần đồng bộ với máy chủ.
  late final syncStore = SyncStore(_db);

  Future<String> timezone() => _timezone();

  DateTime get _utcNow => _now().toUtc();

  /// Mọi lần diễn ra của sự kiện trong các ngày từ [first] đến hết [last].
  Stream<List<Occurrence>> watchOccurrences(DateTime first, DateTime last) =>
      _occurrenceQuery(
        first,
        last,
      ).watch().map((rows) => _expandRows(rows, first, last));

  /// Như [watchOccurrences] nhưng chỉ đọc một lần.
  Future<List<Occurrence>> occurrences(DateTime first, DateTime last) async =>
      _expandRows(await _occurrenceQuery(first, last).get(), first, last);

  JoinedSelectStatement<HasResultSet, dynamic> _occurrenceQuery(
    DateTime first,
    DateTime last,
  ) {
    final events = _db.events;
    final exceptions = _db.eventExceptions;
    return _db.select(events).join([
      leftOuterJoin(
        exceptions,
        exceptions.eventId.equalsExp(events.id) & exceptions.deletedAt.isNull(),
      ),
    ])..where(
      events.deletedAt.isNull() &
          // Lấy dư một ngày mỗi đầu cho mọi múi giờ, lọc đúng khi trải ra.
          (events.recurrenceType.equalsValue(RecurrenceType.none).not() |
              (events.startAt.isSmallerThanValue(addDays(last, 2)) &
                  events.endAt.isBiggerOrEqualValue(addDays(first, -1)))),
    );
  }

  List<Occurrence> _expandRows(
    List<TypedResult> rows,
    DateTime first,
    DateTime last,
  ) {
    final byEvent = <Event, List<EventException>>{};
    for (final row in rows) {
      final list = byEvent.putIfAbsent(row.readTable(_db.events), () => []);
      final exception = row.readTableOrNull(_db.eventExceptions);
      if (exception != null) list.add(exception);
    }
    return [
      for (final MapEntry(:key, :value) in byEvent.entries)
        ...expandEvent(key, value, first, last),
    ]..sort(_byTime);
  }

  static int _byTime(Occurrence a, Occurrence b) {
    if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
    final byStart = a.startAt.compareTo(b.startAt);
    return byStart != 0 ? byStart : a.title.compareTo(b.title);
  }

  /// Mọi công việc: có hạn trước, gần nhất trước; cùng hạn thì quan trọng trước.
  Stream<List<Task>> watchTasks() => _taskQuery().watch();

  /// Như [watchTasks] nhưng chỉ đọc một lần.
  Future<List<Task>> tasks() => _taskQuery().get();

  Selectable<Task> _taskQuery() {
    final query = _db.select(_db.tasks)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.asc(t.dueAt, nulls: NullsOrder.last),
        (t) => OrderingTerm.desc(t.priority),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);
    return query;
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
    await _db.transaction(() async {
      if (id == null) {
        final newId = const Uuid().v4();
        await _db
            .into(_db.events)
            .insert(
              values.copyWith(
                id: Value(newId),
                calendarId: const Value(defaultCalendarId),
                createdAt: Value(now),
              ),
            );
        await _saveReminders(ReminderOwner.event, newId, draft.reminders);
        return;
      }
      await _saveReminders(ReminderOwner.event, id, draft.reminders);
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
    await _db.transaction(() async {
      final taskId = id ?? const Uuid().v4();
      if (id != null) {
        await _updateTask(id, values);
      } else {
        await _db
            .into(_db.tasks)
            .insert(values.copyWith(id: Value(taskId), createdAt: Value(now)));
      }
      await _saveReminders(ReminderOwner.task, taskId, draft.reminders);
    });
  }

  /// Báo mỗi khi có dữ liệu lịch thay đổi.
  Stream<void> get changes => _db.tableUpdates(
    TableUpdateQuery.onAllTables([
      _db.calendars,
      _db.events,
      _db.eventExceptions,
      _db.tasks,
      _db.reminders,
    ]),
  );

  Future<List<Reminder>> allReminders() =>
      (_db.select(_db.reminders)..where((r) => r.deletedAt.isNull())).get();

  /// Số phút nhắc trước của một mục, gần lúc bắt đầu nhất đứng trước.
  Future<List<int>> remindersOf(ReminderOwner type, String id) async {
    final rows =
        await (_db.select(_db.reminders)
              ..where((r) => _belongsTo(r, type, id))
              ..orderBy([(r) => OrderingTerm.asc(r.minutesBefore)]))
            .get();
    return [for (final r in rows) r.minutesBefore];
  }

  static Expression<bool> _belongsTo(
    $RemindersTable r,
    ReminderOwner type,
    String id,
  ) =>
      r.ownerType.equalsValue(type) &
      r.ownerId.equals(id) &
      r.deletedAt.isNull();

  Future<void> _saveReminders(
    ReminderOwner type,
    String id,
    List<int> minutes,
  ) async {
    final now = _utcNow;
    final old = await remindersOf(type, id);
    await (_db.update(_db.reminders)..where(
          (r) => _belongsTo(r, type, id) & r.minutesBefore.isNotIn(minutes),
        ))
        .write(
          RemindersCompanion(deletedAt: Value(now), updatedAt: Value(now)),
        );
    for (final m in minutes.toSet().difference(old.toSet())) {
      await _db
          .into(_db.reminders)
          .insert(
            RemindersCompanion.insert(
              id: const Uuid().v4(),
              ownerType: type,
              ownerId: id,
              minutesBefore: m,
              updatedAt: now,
            ),
          );
    }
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
