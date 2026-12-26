import 'package:material_ui/material_ui.dart';

import 'data/planner_repository.dart';
import 'l10n/app_localizations.dart';
import 'reminders/reminder_screen.dart';
import 'settings/settings_screen.dart';
import 'transfer/backup_screen.dart';
import 'transfer/file_gateway.dart';

/// Nút ba chấm trên các màn hình chính: lời nhắc, sao lưu, cài đặt.
class AppMenu extends StatelessWidget {
  const AppMenu({
    super.key,
    required this.repository,
    required this.now,
    required this.files,
  });

  final PlannerRepository repository;
  final DateTime Function() now;
  final FileGateway files;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return PopupMenuButton<Widget>(
      tooltip: l10n.menu,
      onSelected: (screen) => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => screen),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: const ReminderScreen(),
          child: Text(l10n.reminders),
        ),
        PopupMenuItem(
          value: BackupScreen(repository: repository, now: now, files: files),
          child: Text(l10n.backup),
        ),
        PopupMenuItem(
          value: const SettingsScreen(),
          child: Text(l10n.settings),
        ),
      ],
    );
  }
}
