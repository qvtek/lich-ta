import 'package:lichta_widget/lichta_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'data/database.dart';
import 'data/planner_repository.dart';
import 'home_screen.dart';
import 'home_widget/home_widget_service.dart';
import 'l10n/app_localizations.dart';
import 'look/font_licenses.dart';
import 'look/look_theme.dart';
import 'reminders/background.dart';
import 'reminders/device_notifier.dart';
import 'reminders/reminder_scope.dart';
import 'reminders/reminder_service.dart';
import 'settings/app_settings.dart';
import 'settings/week_start_localizations.dart';
import 'sync/sync_scope.dart';
import 'sync/sync_service.dart';
import 'transfer/file_gateway.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  final l10n = lookupL10n(const Locale('vi'));
  final repository = PlannerRepository(
    AppDatabase.onDevice(),
    timezone: deviceTimezone,
  );
  final notifier = DeviceNotifier(l10n);
  final reminders = ReminderService(
    repository: repository,
    notifier: notifier,
    l10n: l10n,
  );
  // Nhắc giờ có trục trặc thì lịch vẫn phải mở được.
  try {
    await notifier.initialize(onOpen: (day) => reminders.openDay.value = day);
    await registerBackgroundSync();
  } on Exception catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
  }
  final settings = await AppSettings.load();
  try {
    await const LichtaWidget().listen((day) => reminders.openDay.value = day);
  } on Exception catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
  }
  HomeWidgetService(
    repository: repository,
    settings: settings,
    l10n: l10n,
  ).start();
  runApp(
    LichTaApp(
      repository: repository,
      reminders: reminders,
      settings: settings,
      sync: SyncService(
        repository: repository,
        setBackground: setServerSyncInBackground,
      ),
    ),
  );
}

class LichTaApp extends StatelessWidget {
  const LichTaApp({
    super.key,
    required this.repository,
    required this.reminders,
    required this.settings,
    required this.sync,
    this.now = DateTime.now,
    this.files = const DeviceFiles(),
  });

  final PlannerRepository repository;
  final ReminderService reminders;
  final AppSettings settings;
  final SyncService sync;
  final FileGateway files;

  /// Đồng hồ, thay được khi test.
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return ReminderScope(
      service: reminders,
      child: SyncScope(
        service: sync,
        child: SettingsScope(
          settings: settings,
          child: Builder(
            builder: (context) => MaterialApp(
              debugShowCheckedModeBanner: false,
              onGenerateTitle: (context) => L10n.of(context).appTitle,
              localizationsDelegates: [
                WeekStartLocalizations(SettingsScope.of(context).weekStart),
                ...L10n.localizationsDelegates,
              ],
              supportedLocales: L10n.supportedLocales,
              theme: lookTheme(
                SettingsScope.of(context).look,
                Brightness.light,
              ),
              darkTheme: lookTheme(
                SettingsScope.of(context).look,
                Brightness.dark,
              ),
              themeMode: SettingsScope.of(context).brightness,
              home: HomeScreen(repository: repository, now: now, files: files),
            ),
          ),
        ),
      ),
    );
  }
}
