import 'package:drift/drift.dart';

import 'database.dart';

/// Toàn bộ nội dung lịch, để sao lưu, khôi phục hoặc chuyển qua app khác.
class PlannerData {
  const PlannerData({
    this.calendars = const [],
    this.events = const [],
    this.exceptions = const [],
    this.tasks = const [],
    this.reminders = const [],
  });

  final List<Calendar> calendars;
  final List<Event> events;
  final List<EventException> exceptions;
  final List<Task> tasks;
  final List<Reminder> reminders;

  bool get isEmpty => events.isEmpty && tasks.isEmpty;
}

/// Đọc, ghi cả database một lượt.
class PlannerTransfer {
  PlannerTransfer(this._db);

  final AppDatabase _db;

  /// [deleted]: lấy cả những gì đã xoá mềm, chỉ dùng để hoàn tác.
  Future<PlannerData> readAll({bool deleted = false}) =>
      _db.transaction(() async {
        Future<List<R>> all<T extends Synced, R>(TableInfo<T, R> table) {
          final query = _db.select(table);
          if (!deleted) query.where((t) => t.deletedAt.isNull());
          return query.get();
        }

        final events = await all(_db.events);
        final tasks = await all(_db.tasks);
        final ids = {
          for (final e in events) (ReminderOwner.event, e.id),
          for (final t in tasks) (ReminderOwner.task, t.id),
        };
        return PlannerData(
          calendars: await all(_db.calendars),
          events: events,
          tasks: tasks,
          // Bỏ phần đi kèm của mục đã xoá.
          exceptions: [
            for (final x in await all(_db.eventExceptions))
              if (ids.contains((ReminderOwner.event, x.eventId))) x,
          ],
          reminders: [
            for (final r in await all(_db.reminders))
              if (ids.contains((r.ownerType, r.ownerId))) r,
          ],
        );
      });

  /// Thay hết những gì đang có. Hỏng giữa chừng thì giữ nguyên dữ liệu cũ.
  Future<void> replaceAll(PlannerData data) => _db.transaction(() async {
    await _db.delete(_db.reminders).go();
    await _db.delete(_db.eventExceptions).go();
    await _db.delete(_db.tasks).go();
    await _db.delete(_db.events).go();
    // Lịch mặc định phải luôn còn, nên không xoá bảng lịch.
    await _write(data);
  });

  /// Thêm những gì chưa có. Mục đang có thì giữ bản trong máy, mục đã xoá thì
  /// lấy lại từ [data]. Trả về số mục đã thêm và số mục đã có sẵn.
  Future<({int added, int existing})> addNew(PlannerData data) =>
      _db.transaction(() async {
        final events = {
          for (final e in await _db.select(_db.events).get())
            if (e.deletedAt == null) e.id,
        };
        final tasks = {
          for (final t in await _db.select(_db.tasks).get())
            if (t.deletedAt == null) t.id,
        };
        final fresh = PlannerData(
          events: [
            for (final e in data.events)
              if (!events.contains(e.id)) e,
          ],
          exceptions: [
            for (final x in data.exceptions)
              if (!events.contains(x.eventId)) x,
          ],
          tasks: [
            for (final t in data.tasks)
              if (!tasks.contains(t.id)) t,
          ],
          reminders: [
            for (final r in data.reminders)
              if (!(r.ownerType == ReminderOwner.event ? events : tasks)
                  .contains(r.ownerId))
                r,
          ],
        );
        // Mục từng bị xoá có thể còn lời nhắc và lần sửa riêng cũ.
        await _db.batch((b) {
          for (final e in fresh.events) {
            b.deleteWhere(_db.eventExceptions, (x) => x.eventId.equals(e.id));
            b.deleteWhere(_db.reminders, (r) => r.ownerId.equals(e.id));
          }
          for (final t in fresh.tasks) {
            b.deleteWhere(_db.reminders, (r) => r.ownerId.equals(t.id));
          }
        });
        await _write(fresh);
        final added = fresh.events.length + fresh.tasks.length;
        return (
          added: added,
          existing: data.events.length + data.tasks.length - added,
        );
      });

  Future<void> _write(PlannerData data) => _db.batch((b) {
    b.insertAllOnConflictUpdate(_db.calendars, data.calendars);
    b.insertAllOnConflictUpdate(_db.events, data.events);
    b.insertAllOnConflictUpdate(_db.eventExceptions, data.exceptions);
    b.insertAllOnConflictUpdate(_db.tasks, data.tasks);
    b.insertAllOnConflictUpdate(_db.reminders, data.reminders);
  });
}
