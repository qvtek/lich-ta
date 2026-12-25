import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../data/database.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import 'device_notifier.dart';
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

@pragma('vm:entry-point')
void backgroundMain() {
  Workmanager().executeTask((_, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    final l10n = lookupL10n(const Locale('vi'));
    final database = AppDatabase.onDevice();
    try {
      final notifier = DeviceNotifier(l10n);
      await notifier.initialize();
      await ReminderService(
        repository: PlannerRepository(database, timezone: deviceTimezone),
        notifier: notifier,
        l10n: l10n,
      ).sync();
      return true;
    } finally {
      await database.close();
    }
  });
}
