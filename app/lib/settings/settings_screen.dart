import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../l10n/app_localizations.dart';
import '../look/look_picker.dart';
import '../look/look_widgets.dart';
import '../sync/sync_screen.dart';
import 'app_settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _showAbout(BuildContext context) async {
    final info = await PackageInfo.fromPlatform();
    if (!context.mounted) return;
    final l10n = L10n.of(context);
    showAboutDialog(
      context: context,
      applicationName: l10n.appTitle,
      applicationVersion: l10n.versionBuild(info.version, info.buildNumber),
      children: [Text(l10n.aboutBody)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final settings = SettingsScope.of(context);
    return LookBackdrop(
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.settings)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              const LookPicker(),
              const Divider(height: 32),
              const SyncTile(),
              const Divider(height: 32),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  l10n.weekStart,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              RadioGroup<int>(
                groupValue: settings.weekStart,
                onChanged: (day) => settings.weekStart = day!,
                child: Column(
                  children: [
                    for (final day in [DateTime.monday, DateTime.sunday])
                      RadioListTile(
                        value: day,
                        title: Text(l10n.weekdayLong('d$day')),
                      ),
                  ],
                ),
              ),
              const Divider(height: 32),
              ListTile(
                title: Text(l10n.about),
                onTap: () => _showAbout(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
