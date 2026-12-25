import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/main.dart';
import 'package:material_ui/material_ui.dart';

import 'data/test_database.dart';

/// Mở cả app trên database trống trong bộ nhớ.
Future<PlannerRepository> pumpApp(
  WidgetTester tester, {
  required DateTime Function() now,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = testDatabase();
  addTearDown(db.close);
  final repository = PlannerRepository(
    db,
    timezone: () async => 'Asia/Ho_Chi_Minh',
    now: now,
  );
  await tester.pumpWidget(LichTaApp(repository: repository, now: now));
  await tester.pumpAndSettle();
  return repository;
}
