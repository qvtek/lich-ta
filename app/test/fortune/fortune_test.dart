import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/look/look.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';

void main() {
  DateTime now() => DateTime(2026, 12, 25, 9, 20);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      120,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, int day, int month, int year) async {
    for (final (key, value) in [
      ('birthDay', day),
      ('birthMonth', month),
      ('birthYear', year),
    ]) {
      await tester.enterText(find.byKey(ValueKey(key)), '$value');
    }
    await tester.pumpAndSettle();
  }

  /// Mở thẻ Xem ngày và nhập người thứ nhất.
  Future<void> open(WidgetTester tester, [int year = 1990]) async {
    await tap(tester, find.text('Xem ngày'));
    await tap(tester, find.text('Nhập ngày sinh'));
    await enter(tester, 12, 5, year);
    await tap(tester, find.text('OK'));
  }

  Future<void> addPartner(WidgetTester tester) async {
    await tap(tester, find.text('Nhập ngày sinh'));
    await enter(tester, 20, 8, 1993);
    final female = find.text('Nữ').last;
    await tester.ensureVisible(female);
    await tap(tester, female);
    await tap(tester, find.text('OK'));
  }

  for (final look in Look.values) {
    for (final brightness in ['light', 'dark']) {
      testWidgets(
        '${look.name} $brightness: xem ngày không tràn, kể cả màn nhỏ, xoay '
        'ngang, chữ to',
        (tester) async {
          for (final (size, scale) in [
            (const Size(360, 780), 1.0),
            (const Size(320, 568), 1.0),
            (const Size(844, 390), 1.0),
            (const Size(360, 640), 2.0),
          ]) {
            await tester.pumpWidget(const SizedBox());
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.platformDispatcher.clearAllTestValues);
            await pumpApp(
              tester,
              now: now,
              size: size,
              settings: {'look': look.name, 'brightness': brightness},
            );
            await open(tester);
            for (final tab in ['Xem tuổi', 'Hợp tuổi', 'Tìm ngày tốt']) {
              await tap(tester, find.text(tab));
              if (tab == 'Hợp tuổi') await addPartner(tester);
              await show(tester, find.textContaining('chỉ để tham khảo'));
              expect(tester.takeException(), isNull, reason: '$size $tab');
            }
          }
        },
      );
    }
  }

  testWidgets('Chưa nhập thì trống; nhập sai thì báo, nhập đúng thì hiện', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await tap(tester, find.text('Xem ngày'));
    expect(find.textContaining('Nhập ngày sinh để xem'), findsOneWidget);
    await tap(tester, find.text('Nhập ngày sinh'));
    for (final (day, month, year) in [
      (31, 2, 1990),
      (12, 13, 1990),
      (26, 12, 2026),
      (1, 1, 1899),
    ]) {
      await enter(tester, day, month, year);
      await tap(tester, find.text('OK'));
      expect(find.textContaining('Ngày sinh chưa đúng'), findsOneWidget);
    }
    await enter(tester, 12, 5, 1990);
    expect(find.textContaining('năm Canh Ngọ'), findsOneWidget);
    await tap(tester, find.text('OK'));

    expect(find.text('Ngày sinh 12/5/1990'), findsOneWidget);
    expect(find.text('Canh Ngọ'), findsOneWidget);
    expect(find.text('Mệnh Thổ'), findsOneWidget);
    expect(find.text('Lộ Bàng Thổ, đất ven đường'), findsOneWidget);
    expect(find.text('Dần, Tuất, Mùi'), findsOneWidget);
    expect(find.text('Tý (xung), Sửu (hại)'), findsOneWidget);
    expect(find.text('Đông Nam, Đông, Nam, Bắc'), findsOneWidget);
    await show(tester, find.text('La Hầu'));
    expect(find.text('Năm Bính Ngọ 2026, 37 tuổi ta'), findsOneWidget);
    expect(find.text('Phạm (tránh cưới hỏi, làm nhà)'), findsOneWidget);
    expect(find.text('Không phạm'), findsNWidgets(2));
  });

  testWidgets('Rời app thì ngày sinh trống lại, cả hai người', (tester) async {
    await pumpApp(tester, now: now);
    await open(tester);
    await tap(tester, find.text('Hợp tuổi'));
    await addPartner(tester);
    expect(find.text('Quý Dậu'), findsOneWidget);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Nhập ngày sinh'), findsNWidgets(2));
    await tap(tester, find.text('Xem tuổi'));
    expect(find.text('Nhập ngày sinh'), findsOneWidget);
    await tap(tester, find.text('Tìm ngày tốt'));
    expect(find.text('Mọi tuổi'), findsOneWidget);
  });

  testWidgets('Sinh trước Tết thì đổi tuổi, đổi nam nữ thì đổi cung', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await open(tester);
    expect(find.text('Khảm (Đông tứ mệnh)'), findsOneWidget);
    await tap(tester, find.text('Nữ'));
    expect(find.text('Cấn (Tây tứ mệnh)'), findsOneWidget);
    await tap(tester, find.text('Ngày sinh 12/5/1990'));
    await enter(tester, 26, 1, 1990);
    await tap(tester, find.text('OK'));
    expect(find.text('Kỷ Tỵ'), findsOneWidget);
  });

  testWidgets('Trẻ nhỏ thì chưa ghi vận hạn', (tester) async {
    await pumpApp(tester, now: now);
    await open(tester, 2024);
    expect(find.text('Giáp Thìn'), findsOneWidget);
    expect(find.text('Kim Lâu', skipOffstage: false), findsNothing);
    expect(find.text('Sao chiếu', skipOffstage: false), findsNothing);
  });

  testWidgets('Hợp tuổi: ghi từng mục, không chấm điểm', (tester) async {
    await pumpApp(tester, now: now);
    await open(tester);
    await tap(tester, find.text('Hợp tuổi'));
    await addPartner(tester);
    expect(find.text('Quý Dậu'), findsOneWidget);
    expect(
      find.text('Thổ sinh Kim, người này nâng đỡ người kia.'),
      findsOneWidget,
    );
    expect(find.textContaining('cùng nhóm tứ hành xung'), findsOneWidget);
    await show(tester, find.text('Khảm gặp Cấn là Ngũ Quỷ.'));
    await show(tester, find.textContaining('không chấm điểm'));
  });

  testWidgets('Tìm ngày tốt: đổi việc, đổi tháng, bỏ tuổi, thêm vào lịch', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await open(tester);
    await tap(tester, find.text('Tìm ngày tốt'));
    expect(find.text('Tháng 12, 2026'), findsOneWidget);
    await tap(tester, find.byTooltip('Tháng sau'));
    expect(find.text('Tháng 1, 2027'), findsOneWidget);
    expect(find.text('3 ngày hợp'), findsOneWidget);
    expect(find.textContaining('Đã bỏ ngày Tý'), findsOneWidget);
    expect(find.textContaining('29/11 âm ngày Ất Dậu'), findsOneWidget);

    await tap(tester, find.text('Canh Ngọ'));
    await tap(tester, find.text('Mọi tuổi'));
    expect(find.textContaining('Đã bỏ ngày'), findsNothing);

    await tap(tester, find.text('Cưới hỏi'));
    await tap(tester, find.byTooltip('Thêm vào lịch').first);
    expect(find.text('Cưới hỏi '), findsOneWidget);
    expect(find.textContaining('/1/2027'), findsWidgets);
    await tap(tester, find.text('Lưu'));
    expect(find.text('Tháng 1, 2027'), findsOneWidget);
  });
}
