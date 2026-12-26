import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
