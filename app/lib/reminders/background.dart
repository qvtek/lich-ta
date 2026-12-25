import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../data/database.dart';
import '../data/planner_repository.dart';
import '../home_widget/home_widget_service.dart';
import '../l10n/app_localizations.dart';
import 'device_notifier.dart';
import '../settings/app_settings.dart';
import '../sync/sync_service.dart';
import 'reminder_service.dart';

/// Tên này cũng dùng trong TimeZoneReceiver.kt.
const _taskName = 'sync-reminders';

/// Nối thêm báo thức khi người dùng lâu không mở app.
Future<void> registerBackgroundSync() async {
  await Workmanager().initialize(backgroundMain);
  await Workmanager().registerPeriodicTask(
    _taskName,
    _taskName,
    frequency: const Duration(hours: 12),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

const _serverTaskName = 'sync-server';

/// Đồng bộ với máy chủ mỗi giờ khi app đóng, chỉ chạy lúc có mạng.
Future<void> setServerSyncInBackground(bool on) => on
    ? Workmanager().registerPeriodicTask(
        _serverTaskName,
        _serverTaskName,
        frequency: const Duration(hours: 1),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      )
    : Workmanager().cancelByUniqueName(_serverTaskName);

@pragma('vm:entry-point')
void backgroundMain() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    final l10n = lookupL10n(const Locale('vi'));
    final database = AppDatabase.onDevice();
    try {
      final repository = PlannerRepository(database, timezone: deviceTimezone);
      if (task == _serverTaskName) {
        final sync = SyncService(repository: repository);
        await sync.sync();
        sync.dispose();
      }
      // Máy khác có thể vừa thêm hay đổi lời nhắc.
      final notifier = DeviceNotifier(l10n);
      await notifier.initialize();
      await ReminderService(
        repository: repository,
        notifier: notifier,
        l10n: l10n,
      ).sync();
      await HomeWidgetService(
        repository: repository,
        settings: await AppSettings.load(),
        l10n: l10n,
      ).update();
      return true;
    } finally {
      await database.close();
    }
  });
}
