import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/database.dart';
import 'package:lichta/data/days.dart';
import 'package:lichta/data/occurrence.dart';
import 'package:lichta/data/planner_repository.dart';

import 'test_database.dart';

void main() {
  late AppDatabase db;
  late PlannerRepository repo;
  var now = DateTime.utc(2026, 12, 25, 2);

  setUp(() {
    now = DateTime.utc(2026, 12, 25, 2);
    db = testDatabase();
    repo = PlannerRepository(
      db,
      timezone: () async => 'Asia/Ho_Chi_Minh',
      now: () => now,
    );
  });
  tearDown(() => db.close());

  final day = DateTime.utc(2026, 12, 25);
  Future<List<Occurrence>> on(DateTime d) => repo.watchOccurrences(d, d).first;

  test('Sự kiện có giờ: ghi, đọc lại đúng giờ', () async {
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Họp',
        start: DateTime(2026, 12, 25, 9, 30),
        end: DateTime(2026, 12, 25, 10),
        location: 'Quán',
      ),
    );
    final event = (await on(day)).single;
    expect(event.startAt.toLocal(), DateTime(2026, 12, 25, 9, 30));
    expect(event.startAt.isUtc, isTrue);
    expect(event.event.timezone, 'Asia/Ho_Chi_Minh');
    expect(event.event.recurrenceType, RecurrenceType.none);
    expect(await on(addDays(day, 1)), isEmpty);
    expect(await on(addDays(day, -1)), isEmpty);
  });

  test('Sự kiện sát nửa đêm nằm đúng ngày', () async {
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Khuya',
        start: DateTime(2026, 12, 25, 23),
        end: DateTime(2026, 12, 26),
      ),
    );
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Qua đêm',
        start: DateTime(2026, 12, 25, 23, 30),
        end: DateTime(2026, 12, 26, 1),
      ),
    );
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Đúng 0 giờ',
        start: DateTime(2026, 12, 26),
        end: DateTime(2026, 12, 26),
      ),
    );
    expect((await on(day)).map((e) => e.title), ['Khuya', 'Qua đêm']);
    expect((await on(addDays(day, 1))).map((e) => e.title), [
      'Qua đêm',
      'Đúng 0 giờ',
    ]);
  });

  test('Sự kiện cả ngày nhiều ngày, xếp trước sự kiện có giờ', () async {
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Sáng sớm',
        start: DateTime(2026, 12, 25, 0, 5),
        end: DateTime(2026, 12, 25, 1),
      ),
    );
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Đi chơi',
        firstDay: day,
        lastDay: addDays(day, 2),
      ),
    );
    expect((await on(day)).map((e) => e.title), ['Đi chơi', 'Sáng sớm']);
    expect(await on(addDays(day, 2)), hasLength(1));
    expect(await on(addDays(day, 3)), isEmpty);
    expect(await on(addDays(day, -1)), isEmpty);
  });

  test('Sửa giữ nguyên id và ngày tạo; xoá mềm và hoàn tác', () async {
    EventDraft draft(String title) =>
        EventDraft.allDay(title: title, firstDay: day, lastDay: day);
    await repo.saveEvent(draft('Cũ'));
    final before = (await on(day)).single;
    now = now.add(const Duration(hours: 1));
    await repo.saveEvent(draft('Mới'), id: before.event.id);
    final after = (await on(day)).single;
    expect(after.title, 'Mới');
    expect(after.event.id, before.event.id);
    expect(after.event.createdAt, before.event.createdAt);
    expect(after.event.updatedAt.isAfter(before.event.updatedAt), isTrue);

    await repo.setEventDeleted(after.event.id, true);
    expect(await on(day), isEmpty);
    expect(await db.select(db.events).get(), hasLength(1));
    await repo.setEventDeleted(after.event.id, false);
    expect(await on(day), hasLength(1));
  });

  test('Công việc: xếp theo hạn, xong, xoá', () async {
    await repo.saveTask(TaskDraft(title: 'Không hạn'));
    await repo.saveTask(TaskDraft(title: 'Mai', due: addDays(day, 1)));
    await repo.saveTask(TaskDraft(title: 'Hôm nay', due: day));
    await repo.saveTask(
      TaskDraft(title: 'Gấp hôm nay', due: day, important: true),
    );
    var tasks = await repo.watchTasks().first;
    expect(tasks.map((t) => t.title), [
      'Gấp hôm nay',
      'Hôm nay',
      'Mai',
      'Không hạn',
    ]);
    await repo.setTaskDone(tasks.first.id, true);
    await repo.setTaskDeleted(tasks.last.id, true);
    tasks = await repo.watchTasks().first;
    expect(tasks, hasLength(3));
    expect(tasks.first.doneAt, now);
    await repo.setTaskDone(tasks.first.id, false);
    expect((await repo.watchTasks().first).first.doneAt, isNull);
  });

  test('Quá hạn', () async {
    await repo.saveTask(TaskDraft(title: 'a', due: day));
    await repo.saveTask(
      TaskDraft(title: 'b', due: DateTime(2026, 12, 25, 10), dueAllDay: false),
    );
    final [a, b] = await repo.watchTasks().first;
    expect(a.isOverdue(DateTime(2026, 12, 25, 23)), isFalse);
    expect(a.isOverdue(DateTime(2026, 12, 26)), isTrue);
    expect(b.dueDay, day);
    expect(b.isOverdue(DateTime(2026, 12, 25, 9)), isFalse);
    expect(b.isOverdue(DateTime(2026, 12, 25, 11)), isTrue);
  });
}
