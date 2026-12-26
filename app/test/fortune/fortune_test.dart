import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/look/look.dart';
import 'package:lichta/lunar/age.dart';
import 'package:lichta/settings/app_settings.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';

void main() {
  DateTime now() => DateTime(2026, 12, 25, 9, 20);
  const people = {'person': '1990 m 0', 'partner': '1993 f 0'};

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
              settings: {
                ...people,
                'look': look.name,
                'brightness': brightness,
              },
            );
            await tap(tester, find.text('Xem ngày'));
            for (final tab in ['Xem tuổi', 'Hợp tuổi', 'Tìm ngày tốt']) {
              await tap(tester, find.text(tab));
              await show(tester, find.textContaining('chỉ để tham khảo'));
              expect(tester.takeException(), isNull, reason: '$size $tab');
            }
          }
        },
      );
    }
  }

  testWidgets(
    'Chưa chọn năm sinh; nhập sai thì báo, nhập đúng thì hiện và nhớ',
    (tester) async {
      await pumpApp(tester, now: now);
      await tap(tester, find.text('Xem ngày'));
      expect(find.textContaining('Chọn năm sinh để xem'), findsOneWidget);
      await tap(tester, find.text('Chọn năm sinh'));
      await tester.enterText(find.byType(TextField), '2050');
      await tap(tester, find.text('OK'));
      expect(find.text('Nhập năm từ 1900 đến 2026'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1990');
      await tester.pumpAndSettle();
      expect(find.textContaining('Tết 1990 là ngày 27/1'), findsOneWidget);
      await tap(tester, find.text('OK'));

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
      expect(
        (await AppSettings.load()).person,
        const Person(birthYear: 1990, male: true),
      );
    },
  );

  testWidgets('Sinh trước Tết thì đổi tuổi, đổi nam nữ thì đổi cung', (
    tester,
  ) async {
    await pumpApp(tester, now: now, settings: people);
    await tap(tester, find.text('Xem ngày'));
    expect(find.text('Khảm (Đông tứ mệnh)'), findsOneWidget);
    await tap(tester, find.text('Nữ'));
    expect(find.text('Cấn (Tây tứ mệnh)'), findsOneWidget);
    await tap(tester, find.textContaining('Năm sinh 1990'));
    await tap(tester, find.text('Sinh trước Tết năm đó'));
    await tap(tester, find.text('OK'));
    expect(find.text('Kỷ Tỵ'), findsOneWidget);
  });

  testWidgets('Trẻ nhỏ thì chưa ghi vận hạn', (tester) async {
    await pumpApp(tester, now: now, settings: {'person': '2024 f 0'});
    await tap(tester, find.text('Xem ngày'));
    expect(find.text('Giáp Thìn'), findsOneWidget);
    expect(find.text('Kim Lâu', skipOffstage: false), findsNothing);
    expect(find.text('Sao chiếu', skipOffstage: false), findsNothing);
  });

  testWidgets('Hợp tuổi: ghi từng mục, không chấm điểm', (tester) async {
    await pumpApp(tester, now: now, settings: people);
    await tap(tester, find.text('Xem ngày'));
    await tap(tester, find.text('Hợp tuổi'));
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
    await pumpApp(tester, now: now, settings: people);
    await tap(tester, find.text('Xem ngày'));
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
