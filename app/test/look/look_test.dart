import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/calendar/month_grid.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/look/look.dart';
import 'package:lichta/look/look_widgets.dart';
import 'package:lichta/recurrence/recurrence.dart';
import 'package:lichta/settings/app_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../pump_app.dart';

void main() {
  DateTime now() => DateTime(2026, 12, 25, 9, 20);
  final today = DateTime.utc(2026, 12, 25);

  Future<void> fill(PlannerRepository repo) async {
    for (final (i, title) in ['Đá bóng', 'Họp lớp', 'Tiệc'].indexed) {
      await repo.saveEvent(
        EventDraft.timed(
          title: title,
          start: DateTime(2026, 12, 25, 16 + i),
          end: DateTime(2026, 12, 25, 17 + i),
        ),
      );
    }
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Giỗ ông',
        firstDay: DateTime.utc(2026, 12, 30),
        lastDay: DateTime.utc(2026, 12, 30),
        recurrence: LunarRecurrence.yearly(day: 22, month: 11),
      ),
    );
    await repo.saveTask(TaskDraft(title: 'Mua quà', due: now()));
  }

  LookStyle style(WidgetTester tester) =>
      LookStyle.of(tester.element(find.byType(WeekdayHeader).first));
  Finder inCell(DateTime day, String text) =>
      find.descendant(of: find.byKey(ValueKey(day)), matching: find.text(text));
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final look in Look.values) {
    for (final brightness in ['light', 'dark']) {
      testWidgets(
        '${look.name} $brightness: mọi kiểu xem không tràn, kể cả màn '
        'nhỏ, xoay ngang, chữ to',
        (tester) async {
          for (final (size, scale) in [
            (const Size(390, 844), 1.0),
            (const Size(320, 568), 1.0),
            (const Size(844, 390), 1.0),
            (const Size(360, 640), 2.0),
          ]) {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.platformDispatcher.clearAllTestValues);
            for (final view in CalendarView.values) {
              await tester.pumpWidget(const SizedBox());
              final repo = await pumpApp(
                tester,
                now: now,
                size: size,
                settings: {
                  'look': look.name,
                  'brightness': brightness,
                  'calendarView': view.name,
                },
              );
              await fill(repo);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: '$size $view');
            }
            await tap(tester, find.text('Công việc').last);
            expect(find.text('Mua quà'), findsWidgets);
          }
        },
      );
    }
  }

  testWidgets('Chọn giao diện và sáng tối trong Cài đặt: đổi ngay, có lưu', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await tap(tester, find.byTooltip('Thêm mục khác'));
    await tap(tester, find.text('Cài đặt'));
    await tap(tester, find.text('Kính lỏng'));
    await tap(tester, find.text('Tối'));
    await tap(tester, find.byType(BackButton));
    expect(style(tester).look, Look.glass);
    expect(
      Theme.of(tester.element(find.byType(WeekdayHeader))).brightness,
      Brightness.dark,
    );
    final saved = await AppSettings.load();
    expect((saved.look, saved.brightness), (Look.glass, ThemeMode.dark));
  });

  testWidgets(
    'Kéo độ trong suốt của widget trong Cài đặt, màn nhỏ không tràn',
    (tester) async {
      for (final (size, scale) in [
        (const Size(390, 844), 1.0),
        (const Size(320, 568), 2.0),
      ]) {
        await tester.pumpWidget(const SizedBox());
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await pumpApp(tester, now: now, size: size);
        await tap(tester, find.byTooltip('Thêm mục khác'));
        await tap(tester, find.text('Cài đặt'));
        final option = find.byType(Slider);
        await tester.scrollUntilVisible(
          option,
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        expect(find.text('Theo giao diện'), findsOneWidget);
        await tap(tester, option);
        expect((await AppSettings.load()).widgetClarity, 50);
        expect(find.text('50%'), findsOneWidget);
        await Scrollable.ensureVisible(tester.element(option), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.drag(option, const Offset(-600, 0));
        await tester.pumpAndSettle();
        expect((await AppSettings.load()).widgetClarity, 0);
        expect(find.text('Theo giao diện'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Kính lỏng: thanh nổi chuyển thẻ được, nút thêm bấm được', (
    tester,
  ) async {
    await pumpApp(tester, now: now, settings: {'look': 'glass'});
    await tap(tester, find.byTooltip('Thêm'));
    expect(find.text('Sự kiện'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Công việc').last);
    expect(find.byTooltip('Thêm công việc').hitTestable(), findsOneWidget);
  });

  testWidgets('Gọn rõ: ô ngày ghi tên, hết chỗ thì báo còn mấy mục', (
    tester,
  ) async {
    final repo = await pumpApp(tester, now: now, settings: {'look': 'clean'});
    await fill(repo);
    await tester.pumpAndSettle();
    expect(inCell(DateTime.utc(2026, 12, 30), 'Giỗ ông'), findsOneWidget);
    expect(inCell(today, 'Giáng sinh'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(ValueKey(today)),
        matching: find.textContaining(RegExp(r'^\+\d$')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Lịch bloc: chọn ngày nào tờ lịch hiện ngày đó', (tester) async {
    await pumpApp(tester, now: now, settings: {'look': 'bloc'});
    expect(find.text('THỨ SÁU'), findsOneWidget);
    await tap(tester, find.byKey(ValueKey(DateTime.utc(2026, 12, 9))));
    expect(find.text('THỨ TƯ'), findsOneWidget);
    expect(find.text('Tháng 11'), findsOneWidget);
    expect(find.text('Năm Bính Ngọ'), findsWidgets);
  });

  test('Trăng: mùng 1 tối, rằm gần tròn, cuối tháng lại khuyết', () {
    expect(MoonPainter.phase(1), 0);
    expect(MoonPainter.phase(15), closeTo(0.5, 0.05));
    expect(MoonPainter.phase(30), greaterThan(0.95));
  });

  test('Chưa chọn hoặc giá trị lạ thì dùng Lịch bloc, theo máy', () async {
    for (final data in [
      <String, Object>{},
      {'look': 'lạ', 'brightness': 3},
    ]) {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData(data);
      final settings = await AppSettings.load();
      expect(
        (settings.look, settings.brightness),
        (Look.bloc, ThemeMode.system),
      );
    }
  });
}
