import 'package:material_ui/material_ui.dart';

import 'calendar/month_screen.dart';
import 'l10n/app_localizations.dart';

void main() => runApp(const LichTaApp());

class LichTaApp extends StatelessWidget {
  const LichTaApp({super.key, this.now = DateTime.now});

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
      onGenerateTitle: (context) => L10n.of(context).appTitle,
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: MonthScreen(now: now),
    );
  }
}
