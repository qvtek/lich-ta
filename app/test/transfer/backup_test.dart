import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/database.dart';
import 'package:lichta/data/planner_data.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/recurrence/recurrence.dart';
import 'package:lichta/transfer/backup_file.dart';
import 'package:lichta/transfer/file_gateway.dart';
import 'package:material_ui/material_ui.dart';

import '../data/test_database.dart';
import '../pump_app.dart';

class _FakeFiles implements FileGateway {
  Uint8List? toOpen;
  String? savedName;
  Uint8List? saved;

  @override
  Future<Uint8List?> open() async => toOpen;

  @override
  Future<bool> save(String name, String mimeType, Uint8List bytes) async {
    savedName = name;
    saved = bytes;
    return true;
  }
}

void main() {
  final now = DateTime(2026, 12, 25, 9, 20);
  final day = DateTime.utc(2026, 12, 25);

  Future<void> fill(PlannerRepository repo) async {
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Giỗ ông',
        firstDay: day,
        lastDay: day,
        recurrence: LunarRecurrence.yearly(
          day: 17,
          month: 11,
          until: DateTime.utc(2040),
        ),
        reminders: [960],
      ),
    );
    final one = (await repo.occurrences(day, day)).single;
    await repo.setOccurrenceCancelled(one, true);
    await repo.saveTask(TaskDraft(title: 'Việc', reminders: [0]));
  }

  String dump(PlannerData d) =>
      utf8.decode(encodeBackup(d, now)); // đủ mọi cột của mọi bảng

  test('Lưu rồi khôi phục sang máy khác: giống hệt', () async {
    final a = testDatabase();
    final b = testDatabase();
    addTearDown(a.close);
    addTearDown(b.close);
    final repoA = PlannerRepository(
      a,
      timezone: () async => 'Asia/Ho_Chi_Minh',
    );
    final repoB = PlannerRepository(b, timezone: () async => 'UTC');
    await fill(repoA);
    await repoB.saveTask(TaskDraft(title: 'Bị thay'));
    final before = await repoA.transfer.readAll();
    expect((before.exceptions.length, before.reminders.length), (1, 2));

    final file = openFile(encodeBackup(before, now)) as BackupFile;
    await repoB.transfer.replaceAll(file.data);
    expect(dump(await repoB.transfer.readAll()), dump(before));
  });

  test('Mục đã xoá không nằm trong file', () async {
    final db = testDatabase();
    addTearDown(db.close);
    final repo = PlannerRepository(db, timezone: () async => 'UTC');
    await fill(repo);
    final id = (await db.select(db.events).getSingle()).id;
    await repo.setEventDeleted(id, true);
    final data = await repo.transfer.readAll();
    expect(data.events, isEmpty);
    expect(data.exceptions, isEmpty);
    expect(data.reminders.single.ownerType, ReminderOwner.task);
    expect(dump(data), isNot(contains('Giỗ ông')));
  });

  test('File sai, hỏng, hoặc mới hơn thì báo lỗi, không ghi gì', () async {
    final db = testDatabase();
    addTearDown(db.close);
    final repo = PlannerRepository(db, timezone: () async => 'UTC');
    await fill(repo);
    final good = dump(await repo.transfer.readAll());
    Uint8List bytes(String s) => utf8.encode(s);
    for (final bad in [
      '',
      'ảnh chụp',
      '{}',
      '[1]',
      good.substring(0, good.length ~/ 2),
      good.replaceFirst('"allDay":true', '"allDay":"có"'),
      good.replaceFirst('"tasks":[', '"việc":['),
    ]) {
      expect(() => openFile(bytes(bad)), throwsFormatException);
    }
    expect(
      () => openFile(bytes(good.replaceFirst('"format":1', '"format":99'))),
      throwsA(isA<NewerBackupException>()),
    );
    expect(
      () => openFile(Uint8List.fromList([0x50, 0x4b, 3, 4, 9])),
      throwsA(anything),
    );

    // Trỏ tới lịch không có thật: ghi hỏng giữa chừng phải trả lại như cũ.
    final broken = openFile(
      bytes(good.replaceAll('"calendarId":"default"', '"calendarId":"x"')),
    ) as BackupFile;
    await expectLater(repo.transfer.replaceAll(broken.data), throwsA(anything));
    expect(dump(await repo.transfer.readAll()), good);
  });

  Future<void> openScreen(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Thêm mục khác'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sao lưu và chuyển lịch'));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Lưu ra file, khôi phục, hoàn tác', (tester) async {
    final files = _FakeFiles();
    final repo = await pumpApp(tester, now: () => now, files: files);
    await openScreen(tester);
    await tapText(tester, 'Lưu ra file');
    expect(find.text('Chưa có gì để lưu'), findsOneWidget);

    await fill(repo);
    await tapText(tester, 'Lưu ra file');
    expect(files.savedName, 'lich-ta-2026-12-25.json');
    files.toOpen = files.saved;
    await repo.saveTask(TaskDraft(title: 'Thêm sau khi lưu'));

    await tapText(tester, 'Khôi phục từ file');
    expect(find.textContaining('1 sự kiện, 2 công việc'), findsOneWidget);
    await tapText(tester, 'Thay hết');
    expect((await repo.tasks()).map((t) => t.title), ['Việc']);

    // Rời màn hình rồi vẫn hoàn tác được.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tapText(tester, 'Hoàn tác');
    expect(await repo.tasks(), hasLength(2));
  });

  testWidgets('Nhập .zip của Google Lịch, tự thêm lời nhắc', (tester) async {
    final ics = utf8.encode(
      'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20261225T080000Z\r\n'
      'DTEND:20261225T090000Z\r\nUID:g@google.com\r\nSUMMARY:Từ Google\r\n'
      'END:VEVENT\r\nEND:VCALENDAR\r\n',
    );
    final zip = Archive()..add(ArchiveFile.bytes('a@gmail.com.ics', ics));
    final files = _FakeFiles()..toOpen = ZipEncoder().encodeBytes(zip);
    final repo = await pumpApp(tester, now: () => now, files: files);
    await openScreen(tester);
    await tapText(tester, 'Nhập từ file');
    expect(find.textContaining('1 sự kiện, 0 công việc'), findsOneWidget);
    await tapText(tester, 'Nhập');
    expect(find.text('Đã nhập 1 mục, 0 mục có sẵn'), findsOneWidget);
    final r = (await repo.allReminders()).single;
    expect(r.minutesBefore, 15);

    files.toOpen = utf8.encode('không phải lịch');
    await tapText(tester, 'Nhập từ file');
    expect(find.textContaining('File này không phải'), findsOneWidget);
    await tapText(tester, 'Xuất ra file .ics');
    expect(utf8.decode(files.saved!), contains('SUMMARY:Từ Google'));
  });

  testWidgets('Màn hình sao lưu không tràn khi nhỏ và chữ to', (tester) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await pumpApp(tester, now: () => now, size: const Size(320, 568));
    await openScreen(tester);
    expect(tester.takeException(), isNull);
  });
}
