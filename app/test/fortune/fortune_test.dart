import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';
import 'steps.dart';

void main() {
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
    expect(find.text('Mệnh Thổ  18/4 âm, 1990'), findsOneWidget);
    expect(find.text('Lộ Bàng Thổ, đất ven đường'), findsOneWidget);
    for (final name in ['Dần', 'Tuất', 'Mùi', 'Tý (xung)', 'Sửu (hại)']) {
      expect(find.text(name), findsOneWidget);
    }
    await show(tester, find.text('Màu hợp mệnh Thổ'));
    await show(tester, find.text('xanh lá'));
    await show(tester, find.textContaining('Đông Nam, Đông, Nam, Bắc'));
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
    await show(tester, find.text('Khảm (Đông tứ mệnh)'));
    await tester.drag(
      find.byType(ListView).hitTestable(),
      const Offset(0, 2000),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Nữ'));
    await show(tester, find.text('Cấn (Tây tứ mệnh)'));
    await tester.drag(
      find.byType(ListView).hitTestable(),
      const Offset(0, 2000),
    );
    await tester.pumpAndSettle();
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

  testWidgets('Hợp tuổi: câu nhìn chung, năm cưới và năm sinh con', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await open(tester);
    await tap(tester, find.text('Hợp tuổi'));
    await addPartner(tester);
    expect(find.textContaining('Hợp về mệnh'), findsOneWidget);
    await show(tester, find.text('Năm hợp cho hai người'));
    // Cô dâu 1993: 2027, 2029, 2031 là 35, 37, 39 tuổi, đều phạm.
    await show(tester, find.textContaining('2026, 2028, 2030'));
    // Đổi thành hai người cùng giới thì không còn thẻ vợ chồng.
    await tester.drag(
      find.byType(ListView).hitTestable(),
      const Offset(0, 3000),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Nữ').first);
    expect(
      find.text('Năm hợp cho hai người', skipOffstage: false),
      findsNothing,
    );
  });

  testWidgets('Bấm Kim Lâu thì có giải thích và năm không phạm', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await open(tester);
    final row = find.text('Phạm (tránh cưới hỏi, làm nhà)');
    await show(tester, row);
    await tap(tester, row);
    expect(find.text('Kim Lâu là gì?'), findsOneWidget);
    expect(find.textContaining('37 tuổi, dư 1'), findsOneWidget);
    expect(find.textContaining('không phạm: 2027'), findsOneWidget);
  });

  testWidgets('Lưu tên: rời app còn tên nhưng ô trống, bấm là điền, xoá được', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await open(tester);
    await tap(tester, find.text('+ Lưu tên'));
    await tester.enterText(find.byType(TextField), 'Ba');
    await tap(tester, find.text('OK'));
    expect(find.text('+ Lưu tên'), findsNothing);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Nhập ngày sinh'), findsOneWidget);
    await tap(tester, find.text('Ba'));
    expect(find.text('Canh Ngọ'), findsOneWidget);
    // Bên Hợp tuổi chọn được ngay trong hộp nhập.
    await tap(tester, find.text('Hợp tuổi'));
    await tap(tester, find.text('Nhập ngày sinh'));
    await tap(tester, find.text('Ba'));
    expect(find.text('Canh Ngọ'), findsNWidgets(2));

    await tap(tester, find.text('Xem tuổi'));
    await tap(tester, find.byTooltip('Xoá Ba'));
    await tap(tester, find.text('Xoá Ba').last);
    expect(find.text('Ba'), findsNothing);
    expect(find.text('+ Lưu tên'), findsOneWidget);
  });

  testWidgets('Tìm ngày tốt: đổi việc, đổi tháng, bỏ tuổi, thêm vào lịch', (
    tester,
  ) async {
    await pumpApp(tester, now: now);
    await open(tester);
    await tap(tester, find.text('Tìm ngày tốt'));
    expect(find.text('12/2026 đến 2/2027'), findsOneWidget);
    expect(find.textContaining('Đã bỏ ngày Tý'), findsOneWidget);
    await tap(tester, find.byTooltip('Tháng sau'));
    expect(find.text('3 đến 5/2027'), findsOneWidget);
    await tap(tester, find.byTooltip('Tháng trước'));

    await tap(tester, find.text('Canh Ngọ'));
    await tap(tester, find.text('Mọi tuổi'));
    expect(find.textContaining('Đã bỏ ngày'), findsNothing);

    await tap(tester, find.text('Cưới hỏi'));
    await tap(tester, find.textContaining('Giờ tốt').first);
    expect(find.textContaining('Vì sao hợp cưới hỏi'), findsOneWidget);
    expect(find.textContaining('Ngày hoàng đạo'), findsOneWidget);
    expect(find.textContaining('nên tránh vì xung ngày'), findsOneWidget);
    // Bấm một giờ thì phiếu mở sẵn đúng giờ đó.
    final hour = find.textContaining(RegExp(r'^\d+‑\d+ giờ$')).first;
    final from = tester.widget<Text>(hour).data!.split('‑').first;
    await tester.ensureVisible(hour);
    await tap(tester, hour);
    expect(find.text('Cưới hỏi '), findsOneWidget);
    expect(find.textContaining('${from.padLeft(2, '0')}:00'), findsWidgets);
    await tap(tester, find.text('Lưu'));
    expect(find.text('12/2026 đến 2/2027'), findsOneWidget);
  });
}
