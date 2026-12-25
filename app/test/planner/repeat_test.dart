import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/calendar/month_grid.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/planner/day_agenda.dart';
import 'package:lichta/recurrence/recurrence.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';

void main() {
  DateTime now() => DateTime(2026, 12, 25, 9, 20);
  final today = DateTime.utc(2026, 12, 25);

  Finder inAgenda(String text) =>
      find.descendant(of: find.byType(DayAgenda), matching: find.text(text));
  Set<int> markedDays(WidgetTester tester) => {
    for (final c in tester.widgetList<DayCell>(find.byType(DayCell)))
      if (c.hasItems && c.inMonth) c.date.day,
  };
  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  // Danh sách dài, mục cần chọn nằm phía trên mục đang chọn.
  Future<void> pickAbove(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      -60,
      scrollable: find.byType(Scrollable).last,
    );
    await tapText(tester, text);
  }

  Future<void> newEvent(WidgetTester tester, String title) async {
    await tester.tap(find.byTooltip('Thêm'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Sự kiện');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), title);
  }

  testWidgets('Giỗ: chọn thẳng ngày âm, lịch nhảy tới lần gần nhất', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await newEvent(tester, 'Giỗ ông');
    await tapText(tester, 'Lặp lại');
    await tapText(tester, 'Hằng năm theo ngày âm (giỗ)');
    expect(find.text('Ngày 17 tháng 11'), findsOneWidget);
    await tapText(tester, 'Ngày âm');
    await tapText(tester, '17');
    await pickAbove(tester, 'mùng 10');
    await tapText(tester, '11');
    await pickAbove(tester, '3');
    await tapText(tester, 'Xong');
    expect(find.text('Ngày mùng 10 tháng 3'), findsOneWidget);
    expect(find.text('Bắt đầu: T6, 16/4/2027'), findsOneWidget);
    await tapText(tester, 'Lưu');
    expect(find.text('Tháng 4, 2027'), findsOneWidget);
    expect(inAgenda('Giỗ ông'), findsOneWidget);
    expect(inAgenda('Cả ngày'), findsOneWidget);
    expect(markedDays(tester), {16});
  });

  testWidgets('Hằng tuần nhiều thứ, có ngày kết thúc', (tester) async {
    await pumpApp(tester, now: now);
    await newEvent(tester, 'Đi bơi');
    await tapText(tester, 'Lặp lại');
    await tapText(tester, 'Hằng tuần');
    await tapText(tester, 'T2');
    await tapText(tester, 'Lặp đến');
    await tapText(tester, '30');
    await tapText(tester, 'OK');
    await tapText(tester, 'Lưu');
    expect(markedDays(tester), {25, 28});
  });

  testWidgets('Sửa và bỏ một lần, sửa mọi lần, xoá hết', (tester) async {
    final repository = await pumpApp(tester, now: now);
    await repository.saveEvent(
      EventDraft.allDay(
        title: 'Tập',
        firstDay: DateTime.utc(2026, 12, 21),
        lastDay: DateTime.utc(2026, 12, 21),
        recurrence: SolarRecurrence.simple(
          SolarFrequency.daily,
          until: DateTime.utc(2026, 12, 27),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(markedDays(tester), {21, 22, 23, 24, 25, 26, 27});

    await tapText(tester, 'Tập');
    await tapText(tester, 'Sửa lần này');
    expect(find.text('Lặp lại'), findsNothing);
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), 'Nghỉ');
    await tapText(tester, 'Lưu');
    expect(inAgenda('Nghỉ'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey(DateTime.utc(2026, 12, 26))));
    await tester.pumpAndSettle();
    expect(inAgenda('Tập'), findsOneWidget);
    await tapText(tester, 'Tập');
    await tapText(tester, 'Sửa lần này');
    await tester.tap(find.byTooltip('Xoá'));
    await tester.pumpAndSettle();
    expect(markedDays(tester), {21, 22, 23, 24, 25, 27});
    await tapText(tester, 'Hoàn tác');
    expect(markedDays(tester), contains(26));

    await tapText(tester, 'Tập');
    await tapText(tester, 'Sửa mọi lần');
    expect(find.text('Bắt đầu: T2, 21/12/2026'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), 'Gym');
    await tapText(tester, 'Lưu');
    // Ở lại ngày đang xem; lần đã sửa riêng giữ tên của nó.
    expect(find.text('Thứ Bảy, 26 tháng 12, 2026'), findsOneWidget);
    expect(inAgenda('Gym'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey(today)));
    await tester.pumpAndSettle();
    expect(inAgenda('Nghỉ'), findsOneWidget);

    await tapText(tester, 'Nghỉ');
    await tapText(tester, 'Sửa mọi lần');
    await tester.tap(find.byTooltip('Xoá'));
    await tester.pumpAndSettle();
    expect(markedDays(tester), isEmpty);
  });

  testWidgets('Ngày kết thúc lặp trước ngày bắt đầu thì không lưu', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await newEvent(tester, 'Sai');
    await tapText(tester, 'Lặp lại');
    await tapText(tester, 'Hằng ngày');
    await tapText(tester, 'Lặp đến');
    await tapText(tester, '20');
    await tapText(tester, 'OK');
    expect(
      find.text('Ngày kết thúc lặp phải sau ngày bắt đầu'),
      findsOneWidget,
    );
    await tapText(tester, 'Lưu');
    expect(find.text('Thêm sự kiện'), findsOneWidget);
  });

  testWidgets('Máy khác múi giờ: sửa tên không đổi các thứ đã chọn', (
    tester,
  ) async {
    // Thứ Tư 1 giờ sáng Việt Nam, là thứ Ba ở máy chạy giờ UTC.
    final repository = await pumpApp(tester, now: now);
    await repository.saveEvent(
      EventDraft.timed(
        title: 'Trực',
        start: DateTime.utc(2026, 12, 22, 18),
        end: DateTime.utc(2026, 12, 22, 19),
        recurrence: SolarRecurrence.simple(
          SolarFrequency.weekly,
          weekdays: {DateTime.wednesday},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = markedDays(tester);
    expect(before, hasLength(2));
    await tester.tap(
      find.byKey(ValueKey(DateTime.utc(2026, 12, before.first))),
    );
    await tester.pumpAndSettle();
    await tapText(tester, 'Trực');
    await tapText(tester, 'Sửa mọi lần');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), 'Gác');
    await tapText(tester, 'Lưu');
    expect(inAgenda('Gác'), findsOneWidget);
    expect(markedDays(tester), before);
  });
}
