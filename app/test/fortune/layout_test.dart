import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/look/look.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';
import 'steps.dart';

void main() {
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
}
