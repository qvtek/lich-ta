import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'app_settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final settings = SettingsScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: SafeArea(
        child: RadioGroup<int>(
          groupValue: settings.weekStart,
          onChanged: (day) => settings.weekStart = day!,
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  l10n.weekStart,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final day in [DateTime.monday, DateTime.sunday])
                RadioListTile(
                  value: day,
                  title: Text(l10n.weekdayLong('d$day')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
