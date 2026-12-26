import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/calendar/month_grid.dart';
import 'package:lichta/settings/app_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../pump_app.dart';

void main() {
  // Thứ Sáu.
  DateTime now() => DateTime(2026, 12, 25, 9, 20);

  double x(WidgetTester tester, DateTime day) =>
      tester.getCenter(find.byKey(ValueKey(day))).dx;

  double header(WidgetTester tester, String day) => tester
      .getCenter(
        find.descendant(
          of: find.byType(WeekdayHeader),
          matching: find.text(day),
        ),
      )
      .dx;

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> startOn(WidgetTester tester, String day) async {
    await tester.tap(find.byTooltip('Thêm mục khác'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Cài đặt');
    await tapText(tester, day);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  }

  final sunday = DateTime.utc(2026, 12, 20);
  final monday = DateTime.utc(2026, 12, 21);
  final saturday = DateTime.utc(2026, 12, 26);
  final nextSunday = DateTime.utc(2026, 12, 27);

  testWidgets('Đổi ngày đầu tuần: xem tháng đổi ngay, tên thứ khớp cột', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    expect(x(tester, monday), lessThan(x(tester, nextSunday)));
    expect(header(tester, 'T2'), x(tester, monday));

    await startOn(tester, 'Chủ Nhật');
    expect(x(tester, sunday), lessThan(x(tester, monday)));
    expect(header(tester, 'CN'), x(tester, sunday));
    expect(header(tester, 'T7'), x(tester, saturday));

    await startOn(tester, 'Thứ Hai');
    expect(header(tester, 'CN'), greaterThan(header(tester, 'T7')));
  });

  testWidgets('Xem tuần từ Chủ Nhật tới thứ Bảy, đổi lúc đang xem', (
    tester,
  ) async {
    await pumpApp(tester, now: now, settings: {'calendarView': 'week'});
    expect(find.byKey(ValueKey(sunday)), findsNothing);
    expect(find.byKey(ValueKey(nextSunday)), findsOneWidget);

    await startOn(tester, 'Chủ Nhật');
    expect(find.byKey(ValueKey(sunday)), findsOneWidget);
    expect(find.byKey(ValueKey(saturday)), findsOneWidget);
    expect(find.byKey(ValueKey(nextSunday)), findsNothing);
    expect(header(tester, 'CN'), x(tester, sunday));

    // Vuốt sang tuần sau.
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey(nextSunday)), findsOneWidget);
    expect(find.byKey(ValueKey(saturday)), findsNothing);
  });

  testWidgets('Bảng chọn ngày theo cùng ngày đầu tuần, vẫn tiếng Việt', (
    tester,
  ) async {
    for (final (setting, first) in [(1, 'T2'), (7, 'CN')]) {
      await pumpApp(tester, now: now, settings: {'weekStart': setting});
      final context = tester.element(find.byType(WeekdayHeader));
      final texts = MaterialLocalizations.of(context);
      expect(texts.firstDayOfWeekIndex, setting % 7, reason: first);
      expect(texts.cancelButtonLabel, 'Huỷ');
      expect(texts.formatMonthYear(monday), contains('2026'));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Mở lại app thì về đúng kiểu xem lần trước', (tester) async {
    await pumpApp(tester, now: now);
    await tapText(tester, 'Danh sách');
    final again = await AppSettings.load();
    expect(again.view, CalendarView.list);

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, now: now, settings: {'calendarView': 'list'});
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 3);
    expect(find.byType(WeekdayHeader), findsNothing);
  });

  testWidgets('Giới thiệu có số phiên bản và giấy phép các thư viện', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'Lịch',
      packageName: 'top.qvtek.lichta',
      version: '1.2.3',
      buildNumber: '4',
      buildSignature: '',
    );
    await pumpApp(tester, now: now);
    await tester.tap(find.byTooltip('Thêm mục khác'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Cài đặt');
    await tester.scrollUntilVisible(
      find.text('Giới thiệu'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Giới thiệu'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Giới thiệu');
    expect(find.text('1.2.3 (bản dựng 4)'), findsOneWidget);
    expect(find.textContaining('Hồ Ngọc Đức'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Xem giấy phép'), findsOneWidget);
  });

  test('Cài đặt được lưu; giá trị lạ thì về mặc định', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    (await AppSettings.load()).weekStart = DateTime.sunday;
    await pumpEventQueue();
    expect((await AppSettings.load()).weekStart, DateTime.sunday);

    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          'weekStart': 'hỏng',
          'calendarView': 'khác',
        });
    final broken = await AppSettings.load();
    expect(broken.weekStart, DateTime.monday);
    expect(broken.view, CalendarView.month);
  });
}
