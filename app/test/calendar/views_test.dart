import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/calendar/agenda_list.dart';
import 'package:lichta/calendar/day_detail.dart';
import 'package:lichta/calendar/time_grid.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/recurrence/recurrence.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';

void main() {
  var now = DateTime(2026, 12, 25, 9, 20);
  setUp(() => now = DateTime(2026, 12, 25, 9, 20));

  Future<void> view(WidgetTester tester, String name) async {
    await tester.tap(find.widgetWithText(Tab, name));
    await tester.pumpAndSettle();
  }

  Finder cell(DateTime date) => find.byKey(ValueKey(date));
  // Chữ trong khối có thể kèm dòng giờ, nên tìm theo phần đầu.
  Finder block(String title) => find.descendant(
    of: find.byType(TimeGrid),
    matching: find.textContaining(title, findRichText: true),
  );
  Finder inList(String text) =>
      find.descendant(of: find.byType(AgendaList), matching: find.text(text));

  Future<void> fill(PlannerRepository repo) async {
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Họp',
        start: DateTime(2026, 12, 25, 10),
        end: DateTime(2026, 12, 25, 11, 30),
        location: 'Quán',
      ),
    );
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Khám răng',
        start: DateTime(2026, 12, 25, 10, 30),
        end: DateTime(2026, 12, 25, 11),
      ),
    );
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Giỗ ông',
        firstDay: DateTime.utc(2026, 12, 23),
        lastDay: DateTime.utc(2026, 12, 23),
        recurrence: const LunarRecurrence.yearly(day: 15, month: 11),
      ),
    );
    await repo.saveTask(
      TaskDraft(
        title: 'Đóng tiền điện',
        due: DateTime.utc(2026, 12, 26),
        dueAllDay: true,
      ),
    );
    await repo.saveTask(
      TaskDraft(
        title: 'Gọi thợ',
        due: DateTime(2026, 12, 25, 14),
        dueAllDay: false,
      ),
    );
  }

  testWidgets('Tuần: mục nằm đúng cột, đúng giờ, trùng giờ thì chia đôi', (
    tester,
  ) async {
    final repo = await pumpApp(tester, now: () => now);
    await fill(repo);
    await view(tester, 'Tuần');
    for (final (title, day) in [('Giỗ ông', 23), ('Đóng tiền', 26)]) {
      expect(
        tester.getCenter(block(title)).dx,
        moreOrLessEquals(
          tester.getCenter(cell(DateTime.utc(2026, 12, day))).dx,
          epsilon: 26,
        ),
      );
    }
    final a = tester.getTopLeft(block('Họp'));
    final b = tester.getTopLeft(block('Khám răng'));
    expect(b.dy - a.dy, moreOrLessEquals(26, epsilon: 1));
    expect(b.dx, greaterThan(a.dx));
  });

  testWidgets('Tuần: vuốt, về hôm nay, bấm ngày thì mở ngày đó', (
    tester,
  ) async {
    await pumpApp(tester, now: () => now);
    await view(tester, 'Tuần');
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(cell(DateTime.utc(2027, 1, 3)), findsOneWidget);
    await tester.tap(find.text('Hôm nay'));
    await tester.pumpAndSettle();
    await tester.tap(cell(DateTime.utc(2026, 12, 23)));
    await tester.pumpAndSettle();
    expect(find.text('Thứ Tư, 23 tháng 12, 2026'), findsOneWidget);
    expect(tester.widget<TimeGrid>(find.byType(TimeGrid)).days, [
      DateTime.utc(2026, 12, 23),
    ]);
  });

  testWidgets('Ngày: bấm khung giờ trống để thêm, bấm mục để sửa, đánh dấu', (
    tester,
  ) async {
    final repo = await pumpApp(tester, now: () => now);
    await fill(repo);
    await view(tester, 'Ngày');
    expect(find.text('Giáng sinh'), findsOneWidget);
    expect(block('10:00 – 11:30 · Quán'), findsOneWidget);

    // 12 giờ trưa: nửa dưới của khung ngay sau nhãn 12:00.
    final noon = tester.getCenter(find.text('12:00'));
    await tester.tapAt(noon + const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.textContaining('12:00'), findsWidgets);
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), 'Ăn');
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(block('12:00 – 13:00'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(TimeGrid),
        matching: find.byIcon(Icons.circle_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsWidgets);

    await tester.tap(block('Họp'));
    await tester.pumpAndSettle();
    expect(find.text('Sửa sự kiện'), findsOneWidget);
  });

  testWidgets('Ngày: vuốt giữ khung giờ đang xem', (tester) async {
    await pumpApp(tester, now: () => now);
    await view(tester, 'Ngày');
    final before = tester.getTopLeft(find.text('12:00')).dy;
    await tester.drag(find.byType(TimeGrid), const Offset(0, -100));
    await tester.pumpAndSettle();
    final scrolled = tester.getTopLeft(find.text('12:00')).dy;
    expect(scrolled, lessThan(before));
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Thứ Bảy, 26 tháng 12, 2026'), findsOneWidget);
    // Hôm nay có thêm dòng Giáng sinh nên so theo vị trí cuộn.
    expect(tester.getTopLeft(find.text('12:00')).dy, lessThan(before));
  });

  testWidgets('Danh sách: chỉ ngày có việc hoặc lễ, xem thêm được', (
    tester,
  ) async {
    final repo = await pumpApp(tester, now: () => now);
    await fill(repo);
    await view(tester, 'Danh sách');
    expect(inList('T6, 25/12/2026'), findsOneWidget);
    expect(inList('17/11 âm lịch'), findsOneWidget);
    expect(inList('Giáng sinh'), findsOneWidget);
    expect(inList('Họp'), findsOneWidget);
    expect(inList('T7, 26/12/2026'), findsOneWidget);
    expect(inList('CN, 27/12/2026'), findsNothing);
    expect(inList('Giỗ ông'), findsNothing);
    await tester.scrollUntilVisible(inList('T6, 1/1/2027'), 100);

    await tester.scrollUntilVisible(find.text('Xem thêm'), 300);
    expect(inList('Đã xem tới T4, 24/3/2027'), findsOneWidget);
    await tester.tap(find.text('Xem thêm'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Xem thêm'), 300);
    expect(inList('Đã xem tới T3, 22/6/2027'), findsOneWidget);
  });

  testWidgets('Danh sách: ngày trống vẫn ghi rõ, lưu xong không nhảy chỗ', (
    tester,
  ) async {
    now = DateTime(2026, 12, 28, 9);
    final repo = await pumpApp(tester, now: () => now);
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Về quê',
        firstDay: DateTime.utc(2026, 12, 30),
        lastDay: DateTime.utc(2026, 12, 30),
      ),
    );
    await view(tester, 'Danh sách');
    expect(inList('T2, 28/12/2026'), findsOneWidget);
    expect(inList('Không có gì'), findsOneWidget);
    await tester.tap(inList('Về quê'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(inList('T2, 28/12/2026'), findsOneWidget);
    expect(inList('Về quê'), findsOneWidget);
  });

  testWidgets('Đổi cách xem giữ ngày đang chọn', (tester) async {
    await pumpApp(tester, now: () => now);
    await tester.tap(cell(DateTime.utc(2026, 12, 9)));
    await tester.pumpAndSettle();
    await view(tester, 'Ngày');
    expect(find.text('Thứ Tư, 9 tháng 12, 2026'), findsOneWidget);
    await view(tester, 'Danh sách');
    expect(inList('T4, 9/12/2026'), findsOneWidget);
    await view(tester, 'Tháng');
    expect(
      find.descendant(
        of: find.byType(DayDetail),
        matching: find.text('Thứ Tư, 9 tháng 12, 2026'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Không tràn: màn nhỏ, xoay ngang, chữ to, hai đầu phạm vi', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    for (final (size, scale, date) in [
      (const Size(320, 568), 1.0, DateTime(2026, 12, 25, 9)),
      (const Size(844, 390), 1.0, DateTime(2026, 12, 25, 9)),
      (const Size(360, 640), 2.0, DateTime(2026, 12, 25, 9)),
      (const Size(390, 844), 1.0, DateTime(1900)),
      (const Size(390, 844), 1.0, DateTime(2100, 12, 31, 23, 50)),
    ]) {
      now = date;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(const SizedBox());
      await fill(await pumpApp(tester, now: () => now, size: size));
      for (final name in ['Tuần', 'Ngày', 'Danh sách', 'Tháng']) {
        await view(tester, name);
        expect(tester.takeException(), isNull, reason: '$name $size $scale');
      }
    }
  });
}
