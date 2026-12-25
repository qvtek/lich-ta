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
      if (c.marks.isNotEmpty && c.inMonth) c.date.day,
  };

  /// Đang cuộn xuống dưới thì cuộn về lịch rồi mới bấm.
  Future<void> tapDay(WidgetTester tester, DateTime day) async {
    await tester.ensureVisible(find.byType(WeekdayHeader));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(day)));
  }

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

  testWidgets('Giỗ lỡ lặp theo ngày dương: gợi ý đổi sang ngày âm', (
    tester,
  ) async {
    final repository = await pumpApp(tester, now: now);
    final start = DateTime(2026, 12, 30, 9);
    await repository.saveEvent(
      EventDraft.timed(
        title: 'Giỗ bà',
        start: start,
        end: start.add(const Duration(hours: 1)),
        recurrence: SolarRecurrence.simple(SolarFrequency.yearly),
      ),
    );
    Future<List<DateTime>> in2027() async => [
      for (final o in await repository.occurrences(
        DateTime.utc(2027),
        DateTime.utc(2027, 12, 31),
      ))
        o.originalDay,
    ];
    expect(await in2027(), [DateTime.utc(2027, 12, 30)]);

    await tester.pumpAndSettle();
    await tapDay(tester, DateTime.utc(2026, 12, 30));
    await tester.pumpAndSettle();
    await tapText(tester, 'Giỗ bà');
    await tapText(tester, 'Sửa mọi lần');
    expect(find.text('Hằng năm theo ngày dương'), findsOneWidget);
    expect(find.textContaining('Lặp ngày 22/11 âm lịch'), findsOneWidget);
    await tapText(tester, 'Lặp theo ngày âm');
    expect(find.textContaining('Giỗ thường tính'), findsNothing);
    expect(find.text('Hằng năm theo ngày âm (giỗ)'), findsOneWidget);
    await tapText(tester, 'Lưu');
    expect(await in2027(), [DateTime.utc(2027, 12, 19)]);
  });

  testWidgets('Tên giỗ tự lặp ngày âm, sinh nhật tự lặp ngày dương', (
    tester,
  ) async {
    final repository = await pumpApp(tester, now: now);
    Future<void> rename(String title) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), title);
      await tester.pumpAndSettle();
    }

    bool allDay() =>
        tester.widget<SwitchListTile>(find.byType(SwitchListTile).first).value;

    await newEvent(tester, 'Đám giỗ ông');
    await tester.pumpAndSettle();
    expect(find.text('Hằng năm theo ngày âm (giỗ)'), findsOneWidget);
    expect(find.text('Trước 1 ngày, lúc 08:00'), findsOneWidget);
    expect(allDay(), isTrue);

    await rename('Mua quà sinh nhật');
    expect(find.text('Không lặp'), findsOneWidget);
    expect(find.text('Trước 15 phút'), findsOneWidget);
    expect(allDay(), isFalse);

    await rename('Sinh nhật Nam');
    expect(find.text('Hằng năm theo ngày dương'), findsOneWidget);
    expect(allDay(), isTrue);
    await tapText(tester, 'Lưu');
    final next = await repository.occurrences(
      DateTime.utc(2027),
      DateTime.utc(2027, 12, 31),
    );
    expect(next.single.originalDay, DateTime.utc(2027, 12, 25));
  });

  testWidgets('Nút thêm Sinh nhật và Giỗ điền sẵn tên, lặp đúng lịch', (
    tester,
  ) async {
    final repository = await pumpApp(tester, now: now);
    for (final (kind, title, repeat) in [
      ('Sinh nhật', 'Sinh nhật mẹ', 'Hằng năm theo ngày dương'),
      ('Giỗ', 'Giỗ ông nội', 'Hằng năm theo ngày âm (giỗ)'),
    ]) {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, kind));
      await tester.pumpAndSettle();
      final name = find.widgetWithText(TextFormField, 'Tên');
      expect(tester.widget<TextFormField>(name).controller!.text, '$kind ');
      expect(find.text(repeat), findsOneWidget);
      await tester.enterText(name, title);
      await tester.pumpAndSettle();
      expect(find.text(repeat), findsOneWidget);
      expect(find.text('Trước 1 ngày, lúc 08:00'), findsOneWidget);
      await tapText(tester, 'Lưu');
    }
    final next = await repository.occurrences(
      DateTime.utc(2027),
      DateTime.utc(2027, 12, 31),
    );
    // 25/12/2026 là 17/11 âm, năm 2027 rơi vào 14/12.
    expect(
      {for (final o in next) o.title: o.originalDay},
      {
        'Sinh nhật mẹ': DateTime.utc(2027, 12, 25),
        'Giỗ ông nội': DateTime.utc(2027, 12, 14),
      },
    );
  });

  testWidgets('Đã tự chọn kiểu lặp thì gõ tên không đổi nữa', (tester) async {
    await pumpApp(tester, now: now);
    await newEvent(tester, 'Họp');
    await tapText(tester, 'Lặp lại');
    await tapText(tester, 'Hằng tuần');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tên'),
      'Sinh nhật',
    );
    await tester.pumpAndSettle();
    expect(find.text('Hằng tuần'), findsOneWidget);
  });

  testWidgets('Lặp ngày 31 hằng tháng: có ghi chú, tháng thiếu vẫn hiện', (
    tester,
  ) async {
    final repository = await pumpApp(tester, now: now);
    await tapDay(tester, DateTime.utc(2026, 12, 31));
    await tester.pumpAndSettle();
    await newEvent(tester, 'Đóng tiền nhà');
    await tapText(tester, 'Lặp lại');
    await tapText(tester, 'Hằng tháng theo ngày dương');
    expect(find.textContaining('không có ngày 31'), findsOneWidget);
    await tapText(tester, 'Lưu');
    final february = await repository.occurrences(
      DateTime.utc(2027, 2),
      DateTime.utc(2027, 2, 28),
    );
    expect(february.single.originalDay, DateTime.utc(2027, 2, 28));
    // Mở sửa lại vẫn nhận ra là hằng tháng.
    await tapText(tester, 'Đóng tiền nhà');
    await tapText(tester, 'Sửa mọi lần');
    expect(find.text('Hằng tháng theo ngày dương'), findsOneWidget);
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

    await tapDay(tester, DateTime.utc(2026, 12, 26));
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
    await tapDay(tester, today);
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
        title: 'Trực đêm',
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
    await tapDay(tester, DateTime.utc(2026, 12, before.first));
    await tester.pumpAndSettle();
    await tapText(tester, 'Trực đêm');
    await tapText(tester, 'Sửa mọi lần');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), 'Gác');
    await tapText(tester, 'Lưu');
    expect(inAgenda('Gác'), findsOneWidget);
    expect(markedDays(tester), before);
  });
}
