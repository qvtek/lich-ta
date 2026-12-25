import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';

import 'data/database.dart';
import 'data/planner_repository.dart';
import 'home_screen.dart';
import 'l10n/app_localizations.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = PlannerRepository(
    AppDatabase.onDevice(),
    timezone: () async => (await FlutterTimezone.getLocalTimezone()).identifier,
  );
  runApp(LichTaApp(repository: repository));
}

class LichTaApp extends StatelessWidget {
  const LichTaApp({
    super.key,
    required this.repository,
    this.now = DateTime.now,
  });

  final PlannerRepository repository;

  /// Đồng hồ, thay được khi test.
  final DateTime Function() now;

  static ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFFB3261E),
      brightness: brightness,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => L10n.of(context).appTitle,
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: HomeScreen(repository: repository, now: now),
    );
  }
}
