import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'days.dart';

/// Nội dung người dùng nhập cho một sự kiện.
class EventDraft {
  /// Sự kiện có giờ; [start] và [end] theo giờ của máy.
  EventDraft.timed({
    required this.title,
    required DateTime start,
    required DateTime end,
    this.location = '',
    this.note = '',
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
  }) : allDay = true,
       startAt = dayOf(firstDay),
       endAt = addDays(lastDay, 1);

  final String title;
  final String location;
  final String note;
  final bool allDay;
  final DateTime startAt;
  final DateTime endAt;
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

  /// Sự kiện diễn ra trong các ngày từ [first] đến hết [last].
  Stream<List<Event>> watchEvents(DateTime first, DateTime last) {
    // Lấy dư một ngày mỗi đầu cho mọi múi giờ, rồi lọc đúng theo ngày.
    final query = _db.select(_db.events)
      ..where(
        (e) =>
            e.deletedAt.isNull() &
            e.startAt.isSmallerThanValue(addDays(last, 2)) &
            e.endAt.isBiggerOrEqualValue(addDays(first, -1)),
      )
      ..orderBy([
        (e) => OrderingTerm.desc(e.allDay),
        (e) => OrderingTerm.asc(e.startAt),
        (e) => OrderingTerm.asc(e.title),
      ]);
    return query.watch().map(
      (events) => [
        for (final e in events)
          if (!e.firstDay.isAfter(last) && !e.lastDay.isBefore(first)) e,
      ],
    );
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

  /// Thêm mới, hoặc sửa nếu có [id].
  Future<void> saveEvent(EventDraft draft, {String? id}) async {
    final now = _utcNow;
    final values = EventsCompanion(
      title: Value(draft.title),
      note: Value(draft.note),
      location: Value(draft.location),
      allDay: Value(draft.allDay),
      startAt: Value(draft.startAt),
      endAt: Value(draft.endAt),
      timezone: Value(await _timezone()),
      updatedAt: Value(now),
    );
    if (id != null) {
      await _updateEvent(id, values);
      return;
    }
    await _db
        .into(_db.events)
        .insert(
          values.copyWith(
            id: Value(const Uuid().v4()),
            calendarId: const Value(defaultCalendarId),
            createdAt: Value(now),
          ),
        );
  }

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
