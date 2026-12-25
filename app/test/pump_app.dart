import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/l10n/app_localizations.dart';
import 'package:lichta/main.dart';
import 'package:lichta/reminders/reminder_service.dart';
import 'package:lichta/transfer/file_gateway.dart';
import 'package:lichta/settings/app_settings.dart';
import 'package:lichta/sync/sync_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'data/test_database.dart';
import 'reminders/fake_notifier.dart';

/// Mở cả app trên database trống trong bộ nhớ.
///
/// Giao diện mặc định khi test là Đêm trăng, vì ghi đủ chữ của ngày đang chọn.
Future<PlannerRepository> pumpApp(
  WidgetTester tester, {
  required DateTime Function() now,
  Size size = const Size(390, 844),
  FakeNotifier? notifier,
  FileGateway files = const DeviceFiles(),
  void Function(ReminderService service)? onService,
  Map<String, Object> settings = const {},
  http.Client Function()? server,
}) async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.withData({'look': 'moon', ...settings});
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
  final reminders = ReminderService(
    repository: repository,
    notifier: notifier ?? FakeNotifier(),
    l10n: lookupL10n(const Locale('vi')),
    now: now,
  );
  onService?.call(reminders);
  await tester.pumpWidget(
    LichTaApp(
      repository: repository,
      reminders: reminders,
      settings: await AppSettings.load(),
      sync: SyncService(
        repository: repository,
        http: server ?? () => MockClient((_) => throw StateError('chưa bật')),
      ),
      now: now,
      files: files,
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}
