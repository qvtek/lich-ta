import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/calendar/day_detail.dart';
import 'package:lichta/calendar/month_grid.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';

void main() {
  var now = DateTime(2026, 12, 25, 9);

  setUp(() => now = DateTime(2026, 12, 25, 9));

  Future<void> open(WidgetTester tester, {Size size = const Size(390, 844)}) =>
      pumpApp(tester, now: () => now, size: size);

  Finder cell(DateTime date) => find.byKey(ValueKey(date));
  Finder inDetail(String text) =>
      find.descendant(of: find.byType(DayDetail), matching: find.text(text));

  testWidgets('Mở app thấy hôm nay kèm ngày âm, can chi, ngày lễ', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Tháng 12, 2026'), findsOneWidget);
    expect(inDetail('Thứ Sáu, 25 tháng 12, 2026'), findsOneWidget);
    expect(inDetail('Ngày 17 tháng 11 năm Bính Ngọ'), findsOneWidget);
    expect(inDetail('Giáng sinh'), findsOneWidget);
    expect(inDetail('Tháng Canh Tý'), findsOneWidget);
    // Mùng 1 ghi kèm tháng.
    expect(
      find.descendant(
        of: cell(DateTime.utc(2026, 12, 9)),
        matching: find.text('1/11'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Lịch vạn niên và gợi ý theo ngày đang chọn', (tester) async {
    await open(tester, size: const Size(390, 1600));
    Finder row(String text) => find.textContaining(text, findRichText: true);
    expect(row('Quý Dậu (Kiếm Phong Kim)'), findsOneWidget);
    expect(find.text('Đông chí'), findsOneWidget);
    expect(row('Hoàng đạo (Minh Đường)'), findsOneWidget);
    expect(find.text('Mua bán'), findsOneWidget);
    expect(find.textContaining('Theo ngày trực Thu.'), findsOneWidget);
    await tester.tap(cell(DateTime.utc(2026, 12, 21)));
    await tester.pumpAndSettle();
    expect(find.text('Đại tuyết'), findsOneWidget);
    expect(row('Quý Dậu (Kiếm Phong Kim)'), findsNothing);
  });

  testWidgets('Tuần bắt đầu thứ Hai, ngày nằm đúng cột', (tester) async {
    await open(tester);
    final monday = tester.getCenter(find.text('T2')).dx;
    final sunday = tester.getCenter(find.text('CN')).dx;
    expect(monday, lessThan(sunday));
    expect(
      tester.getCenter(cell(DateTime.utc(2026, 12, 21))).dx,
      moreOrLessEquals(monday, epsilon: 1),
    );
    expect(
      tester.getCenter(cell(DateTime.utc(2026, 12, 27))).dx,
      moreOrLessEquals(sunday, epsilon: 1),
    );
  });

  test('Lưới đổi được ngày đầu tuần', () {
    final month = DateTime.utc(2026, 11); // 01/11/2026 là Chủ Nhật.
    expect(firstGridDay(month, DateTime.monday), DateTime.utc(2026, 10, 26));
    expect(firstGridDay(month, DateTime.sunday), DateTime.utc(2026, 11));
  });

  testWidgets('Bấm ngày, vuốt tháng, về hôm nay', (tester) async {
    await open(tester);
    await tester.tap(cell(DateTime.utc(2026, 12, 9)));
    await tester.pumpAndSettle();
    expect(inDetail('Ngày mùng 1 tháng 11 năm Bính Ngọ'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Tháng 1, 2027'), findsOneWidget);
    expect(inDetail('Tết Dương lịch'), findsOneWidget);

    await tester.tap(find.text('Hôm nay'));
    await tester.pumpAndSettle();
    expect(find.text('Tháng 12, 2026'), findsOneWidget);
    expect(inDetail('Thứ Sáu, 25 tháng 12, 2026'), findsOneWidget);
  });

  testWidgets('Bấm ngày mờ của tháng sau thì nhảy sang tháng đó', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(cell(DateTime.utc(2027, 1, 3)));
    await tester.pumpAndSettle();
    expect(find.text('Tháng 1, 2027'), findsOneWidget);
    expect(inDetail('Chủ Nhật, 3 tháng 1, 2027'), findsOneWidget);
  });

  testWidgets('Tháng nhuận ghi rõ', (tester) async {
    now = DateTime(2025, 7, 25);
    await open(tester);
    expect(inDetail('Ngày mùng 1 tháng 6 nhuận năm Ất Tỵ'), findsOneWidget);
    expect(find.text('1/6N'), findsOneWidget);
  });

  testWidgets('Mở lại app sang ngày mới thì hôm nay nhảy theo', (tester) async {
    now = DateTime(2026, 12, 31, 23);
    await open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    now = DateTime(2027, 1, 1, 7);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Tháng 1, 2027'), findsOneWidget);
    expect(inDetail('Thứ Sáu, 1 tháng 1, 2027'), findsOneWidget);
  });

  testWidgets('Không tràn: màn nhỏ, xoay ngang, chữ to, hai đầu phạm vi', (
    tester,
  ) async {
    await open(tester, size: const Size(320, 568));
    await open(tester, size: const Size(844, 390));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await open(tester, size: const Size(360, 640));
    for (final date in [DateTime(1900), DateTime(2100, 12, 31)]) {
      now = date;
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      expect(find.byType(DayDetail), findsOneWidget);
    }
  });

  testWidgets('Hộp chọn ngày bằng tiếng Việt', (tester) async {
    await open(tester);
    await tester.tap(find.text('Tháng 12, 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Huỷ'), findsOneWidget);
  });
}
