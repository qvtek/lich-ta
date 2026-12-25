import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/calendar/month_grid.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/planner/day_agenda.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';

void main() {
  DateTime now() => DateTime(2026, 12, 25, 9, 20);
  final today = DateTime.utc(2026, 12, 25);

  Finder field(String label) => find.widgetWithText(TextFormField, label);
  Finder inAgenda(String text) =>
      find.descendant(of: find.byType(DayAgenda), matching: find.text(text));
  bool marked(WidgetTester tester, DateTime day) =>
      tester.widget<DayCell>(find.byKey(ValueKey(day))).marks.isNotEmpty;

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> openAdd(WidgetTester tester, String kind) async {
    await tester.tap(find.byTooltip('Thêm'));
    await tester.pumpAndSettle();
    final item = find.widgetWithText(ListTile, kind);
    // Màn nhỏ, chữ to thì phải vuốt mới tới mục cuối.
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  testWidgets('Thêm, sửa, xoá, hoàn tác sự kiện', (tester) async {
    await pumpApp(tester, now: now);
    expect(marked(tester, today), isFalse);

    await openAdd(tester, 'Sự kiện');
    expect(find.text('17/11 âm lịch'), findsNWidgets(2));
    await tester.enterText(field('Tên'), 'Họp nhóm');
    await tester.enterText(field('Địa điểm'), 'Quán quen');
    await tapText(tester, 'Lưu');
    expect(inAgenda('Họp nhóm'), findsOneWidget);
    expect(inAgenda('10:00 – 11:00 · Quán quen'), findsOneWidget);
    expect(marked(tester, today), isTrue);

    await tapText(tester, 'Họp nhóm');
    expect(find.text('Sửa sự kiện'), findsOneWidget);
    await tester.enterText(field('Tên'), 'Họp lớp');
    await tapText(tester, 'Cả ngày');
    await tapText(tester, 'Lưu');
    expect(inAgenda('Họp lớp'), findsOneWidget);
    expect(inAgenda('Cả ngày · Quán quen'), findsOneWidget);

    await tapText(tester, 'Họp lớp');
    await tester.tap(find.byTooltip('Xoá'));
    await tester.pumpAndSettle();
    expect(inAgenda('Họp lớp'), findsNothing);
    expect(marked(tester, today), isFalse);
    await tapText(tester, 'Hoàn tác');
    expect(inAgenda('Họp lớp'), findsOneWidget);
  });

  testWidgets('Thiếu tên thì không lưu; bỏ dở thì hỏi lại', (tester) async {
    await pumpApp(tester, now: now);
    await openAdd(tester, 'Sự kiện');
    await tapText(tester, 'Lưu');
    expect(find.text('Nhập tên đã'), findsOneWidget);

    await tester.enterText(field('Tên'), 'Dở dang');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tapText(tester, 'Nhập tiếp');
    expect(find.text('Dở dang'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tapText(tester, 'Bỏ');
    expect(find.byType(DayAgenda), findsOneWidget);
    expect(inAgenda('Dở dang'), findsNothing);
  });

  testWidgets('Chưa nhập gì thì thoát luôn', (tester) async {
    await pumpApp(tester, now: now);
    await openAdd(tester, 'Sự kiện');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(DayAgenda), findsOneWidget);
  });

  testWidgets('Đổi ngày bắt đầu thì ngày kết thúc dời theo', (tester) async {
    await pumpApp(tester, now: now);
    await openAdd(tester, 'Sự kiện');
    await tester.enterText(field('Tên'), 'Dời');
    await tapText(tester, 'Bắt đầu: T6, 25/12/2026');
    await tapText(tester, '28');
    await tapText(tester, 'OK');
    expect(find.text('Kết thúc: T2, 28/12/2026'), findsOneWidget);
    // Kết thúc trước bắt đầu thì báo và không lưu.
    await tapText(tester, 'Kết thúc: T2, 28/12/2026');
    await tapText(tester, '27');
    await tapText(tester, 'OK');
    expect(find.text('Giờ kết thúc phải sau giờ bắt đầu'), findsOneWidget);
    await tapText(tester, 'Lưu');
    expect(find.text('Thêm sự kiện'), findsOneWidget);
    await tapText(tester, 'Kết thúc: CN, 27/12/2026');
    await tapText(tester, '28');
    await tapText(tester, 'OK');
    await tapText(tester, 'Lưu');
    // Lưu xong lịch nhảy tới ngày của sự kiện.
    expect(find.text('Thứ Hai, 28 tháng 12, 2026'), findsOneWidget);
    expect(inAgenda('Dời'), findsOneWidget);
  });

  testWidgets('Công việc trong lịch và trong thẻ công việc', (tester) async {
    await pumpApp(tester, now: now);
    await openAdd(tester, 'Công việc');
    await tester.enterText(field('Tên'), 'Đóng tiền điện');
    await tapText(tester, 'Quan trọng');
    await tapText(tester, 'Lưu');
    expect(inAgenda('Đóng tiền điện'), findsOneWidget);
    expect(marked(tester, today), isTrue);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(marked(tester, today), isFalse);

    await tapText(tester, 'Công việc');
    expect(find.text('Đã xong (1)'), findsOneWidget);

    await tester.tap(find.byTooltip('Thêm công việc'));
    await tester.pumpAndSettle();
    expect(find.text('Không có hạn'), findsOneWidget);
    await tester.enterText(field('Tên'), 'Mua sách');
    await tapText(tester, 'Lưu');
    expect(find.text('Mua sách'), findsOneWidget);
  });

  testWidgets('Quá hạn, đặt giờ, bỏ hạn', (tester) async {
    final repository = await pumpApp(tester, now: now);
    await repository.saveTask(
      TaskDraft(title: 'Trễ', due: DateTime.utc(2026, 12, 20)),
    );
    await tapText(tester, 'Công việc');
    expect(find.text('Quá hạn · CN, 20/12/2026'), findsOneWidget);
    await tapText(tester, 'Trễ');
    await tapText(tester, 'Thêm giờ');
    await tapText(tester, 'OK');
    expect(find.text('09:00'), findsOneWidget);
    await tapText(tester, 'Lưu');
    expect(find.text('Quá hạn · CN, 20/12/2026 · 09:00'), findsOneWidget);
    await tapText(tester, 'Trễ');
    await tapText(tester, 'Bỏ hạn');
    await tapText(tester, 'Lưu');
    expect(find.textContaining('Quá hạn'), findsNothing);
  });

  testWidgets('Màn nhỏ, chữ to không tràn', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpApp(tester, now: now, size: const Size(320, 568));
    await openAdd(tester, 'Sự kiện');
    await tester.enterText(field('Tên'), 'Tên rất dài ' * 8);
    await tapText(tester, 'Lưu');
    expect(find.byType(DayAgenda), findsOneWidget);
    await openAdd(tester, 'Công việc');
    expect(find.text('Thêm công việc'), findsOneWidget);
  });
}
