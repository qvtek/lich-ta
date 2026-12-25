import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/database.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/l10n/app_localizations.dart';
import 'package:lichta/recurrence/recurrence.dart';
import 'package:lichta/reminders/reminder_service.dart';
import 'package:lichta/reminders/reminder_time.dart';

import '../data/test_database.dart';
import 'fake_notifier.dart';

void main() {
  late AppDatabase db;
  late PlannerRepository repo;
  late FakeNotifier notifier;
  late ReminderService service;
  var now = DateTime(2026, 12, 25, 9);

  setUp(() {
    now = DateTime(2026, 12, 25, 9);
    db = testDatabase();
    repo = PlannerRepository(db, timezone: () async => 'Asia/Ho_Chi_Minh');
    notifier = FakeNotifier();
    service = ReminderService(
      repository: repo,
      notifier: notifier,
      l10n: lookupL10n(const Locale('vi')),
      now: () => now,
    );
  });
  tearDown(() => db.close());

  EventDraft meeting({List<int> reminders = const [15], int hour = 10}) =>
      EventDraft.timed(
        title: 'Họp',
        start: DateTime(2026, 12, 25, hour),
        end: DateTime(2026, 12, 25, hour + 1),
        location: 'Quán',
        reminders: reminders,
      );

  test('Đổi qua lại giờ nhắc của mục cả ngày', () {
    for (final (days, hour, minute) in [(0, 8, 0), (1, 8, 0), (3, 20, 30)]) {
      final m = allDayReminder(daysBefore: days, hour: hour, minute: minute);
      expect(splitAllDayReminder(m), (
        daysBefore: days,
        hour: hour,
        minute: minute,
      ));
    }
    expect(
      reminderTime(
        startAt: DateTime.utc(2027, 1, 1),
        allDay: true,
        minutesBefore: allDayReminder(daysBefore: 1),
      ),
      DateTime(2026, 12, 31, 8),
    );
  });

  test('Đặt đúng giờ, bỏ lời nhắc đã qua', () async {
    await repo.saveEvent(meeting(reminders: [0, 15, 120]));
    await service.sync();
    expect(notifier.inOrder.map((r) => r.fireAt), [
      DateTime(2026, 12, 25, 9, 45),
      DateTime(2026, 12, 25, 10),
    ]);
    expect(notifier.inOrder.first.title, 'Họp');
    expect(notifier.inOrder.first.body, 'Hôm nay · 10:00 · Quán');
  });

  test('Không đổi gì thì không đặt lại; đổi giờ, xoá thì dọn cái cũ', () async {
    await repo.saveEvent(meeting());
    await service.sync();
    await service.sync();
    expect(notifier.scheduleCalls, 1);

    final id = (await db.select(db.events).getSingle()).id;
    await repo.saveEvent(meeting(hour: 14), id: id);
    await service.sync();
    expect(notifier.inOrder.single.fireAt, DateTime(2026, 12, 25, 13, 45));

    await repo.setEventDeleted(id, true);
    await service.sync();
    expect(notifier.scheduled, isEmpty);
    await repo.setEventDeleted(id, false);
    await service.sync();
    expect(notifier.scheduled, hasLength(1));
  });

  test('App bị buộc dừng làm mất báo thức thì đặt lại', () async {
    await repo.saveEvent(meeting(reminders: [15, 30]));
    await service.sync();
    expect(notifier.scheduleCalls, 2);
    notifier.lost.add(notifier.inOrder.first.id);
    await service.sync();
    expect(notifier.scheduleCalls, 3);
    expect(notifier.lost, isEmpty);
    await service.sync();
    expect(notifier.scheduleCalls, 3);
  });

  test('Tự đồng bộ khi dữ liệu đổi', () async {
    service.start();
    await repo.saveEvent(meeting());
    await pumpEventQueue();
    expect(notifier.scheduled, hasLength(1));
    await service.dispose();
  });

  test('Giỗ nhắc 8 giờ sáng hôm trước, có ngày âm', () async {
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Giỗ ông',
        firstDay: DateTime.utc(2025, 1, 19),
        lastDay: DateTime.utc(2025, 1, 19),
        // 20/11 âm năm nay là 28/12/2026.
        recurrence: const LunarRecurrence.yearly(day: 20, month: 11),
        reminders: [allDayReminder(daysBefore: 1)],
      ),
    );
    await service.sync();
    final r = notifier.inOrder.single;
    expect(r.fireAt, DateTime(2026, 12, 27, 8));
    expect(r.body, 'Ngày mai · 20/11 âm lịch');
    expect(r.day, DateTime.utc(2026, 12, 28));
  });

  test('Lặp hằng ngày chỉ đặt 30 ngày tới, rồi nối thêm', () async {
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Uống thuốc',
        start: DateTime(2026, 12, 20, 20),
        end: DateTime(2026, 12, 20, 20),
        recurrence: SolarRecurrence.simple(SolarFrequency.daily),
        reminders: [0],
      ),
    );
    await service.sync();
    expect(notifier.scheduled, hasLength(30));
    final last = notifier.inOrder.last.fireAt;
    now = now.add(const Duration(days: 10));
    await service.sync();
    expect(notifier.inOrder.last.fireAt.isAfter(last), isTrue);
  });

  test('Nhắc trước 30 ngày vẫn tìm ra sự kiện ở xa', () async {
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Đám cưới',
        firstDay: DateTime.utc(2027, 2, 10),
        lastDay: DateTime.utc(2027, 2, 10),
        reminders: [allDayReminder(daysBefore: 30)],
      ),
    );
    await service.sync();
    expect(notifier.inOrder.single.fireAt, DateTime(2027, 1, 11, 8));
    expect(notifier.inOrder.single.body, startsWith('T4, 10/2/2027'));
  });

  test('Bỏ một lần thì lần đó không nhắc', () async {
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Tập',
        firstDay: DateTime.utc(2026, 12, 26),
        lastDay: DateTime.utc(2026, 12, 26),
        recurrence: SolarRecurrence.simple(
          SolarFrequency.daily,
          until: DateTime.utc(2026, 12, 28),
        ),
        reminders: [allDayReminder(daysBefore: 0)],
      ),
    );
    final day = DateTime.utc(2026, 12, 27);
    final one = (await repo.watchOccurrences(day, day).first).single;
    await repo.setOccurrenceCancelled(one, true);
    await service.sync();
    expect(notifier.inOrder.map((r) => r.fireAt.day), [26, 28]);
  });

  test('Công việc xong thì thôi nhắc', () async {
    await repo.saveTask(
      TaskDraft(
        title: 'Đóng tiền điện',
        due: DateTime(2026, 12, 26, 17),
        dueAllDay: false,
        reminders: [0],
      ),
    );
    await service.sync();
    expect(notifier.inOrder.single.fireAt, DateTime(2026, 12, 26, 17));
    final id = (await db.select(db.tasks).getSingle()).id;
    await repo.setTaskDone(id, true);
    await service.sync();
    expect(notifier.scheduled, isEmpty);
  });

  test('Không vượt giới hạn số báo thức', () async {
    for (var i = 0; i < 12; i++) {
      await repo.saveEvent(
        EventDraft.timed(
          title: 'Việc $i',
          start: DateTime(2026, 12, 25, 10 + i),
          end: DateTime(2026, 12, 25, 10 + i),
          recurrence: SolarRecurrence.simple(SolarFrequency.daily),
          reminders: [0],
        ),
      );
    }
    await service.sync();
    expect(notifier.scheduled, hasLength(ReminderService.maxPending));
    expect(notifier.inOrder.first.fireAt, DateTime(2026, 12, 25, 10));
  });

  test('Sửa lời nhắc: giữ cái còn, bỏ cái thừa', () async {
    await repo.saveEvent(meeting(reminders: [0, 15]));
    final id = (await db.select(db.events).getSingle()).id;
    await repo.saveEvent(meeting(reminders: [15, 60]), id: id);
    expect(await repo.remindersOf(ReminderOwner.event, id), [15, 60]);
    expect(await db.select(db.reminders).get(), hasLength(3));
  });

  test('Một lần đồng bộ hỏng thì lần sau vẫn chạy', () async {
    final report = FlutterError.onError;
    var errors = 0;
    FlutterError.onError = (_) => errors++;
    addTearDown(() => FlutterError.onError = report);
    await repo.saveEvent(meeting());
    notifier.fail = true;
    await service.sync();
    expect(errors, 1);
    notifier.fail = false;
    await service.sync();
    expect(notifier.scheduled, hasLength(1));
  });
}
