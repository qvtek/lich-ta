import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../look/look_widgets.dart';
import 'reminder_scope.dart';

/// Tình trạng thông báo, nút thử, và cách chỉnh cho từng hãng máy.
class ReminderScreen extends StatefulWidget {
  const ReminderScreen({super.key});

  @override
  State<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends State<ReminderScreen> {
  late final _service = ReminderScope.of(context);
  late final AppLifecycleListener _lifecycle;
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    // Từ trang cài đặt của máy quay lại thì xem lại quyền.
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final enabled = await ReminderScope.of(context).notifier.isEnabled();
    if (mounted) setState(() => _enabled = enabled);
  }

  Future<void> _turnOn() async {
    // Đã từ chối trước đó thì Android không hỏi nữa, phải vào cài đặt.
    if (!await _service.notifier.requestPermission()) {
      await _service.notifier.openNotificationSettings();
    }
    await _check();
  }

  Future<void> _test() async {
    final messenger = ScaffoldMessenger.of(context);
    final sent = L10n.of(context).testSent;
    await _service.sendTest(const Duration(seconds: 10));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(sent)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final enabled = _enabled;
    return LookBackdrop(
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.reminders)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              if (enabled != null)
                ListTile(
                  leading: Icon(
                    enabled
                        ? Icons.notifications_active
                        : Icons.notifications_off,
                    color: enabled ? null : theme.colorScheme.error,
                  ),
                  title: Text(
                    enabled ? l10n.notificationsOn : l10n.notificationsOff,
                  ),
                ),
              if (enabled == false)
                _Button(label: l10n.turnOn, onPressed: _turnOn),
              if (enabled ?? false) ...[
                _Button(label: l10n.sendTest, onPressed: _test),
                _Body(l10n.sendTestHint),
              ],
              const Divider(height: 32),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  l10n.batteryTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              _Body(l10n.batteryBody),
              _Button(
                label: l10n.openAppSettings,
                onPressed: _service.notifier.openAppSettings,
              ),
              for (final (brand, steps) in [
                (l10n.brandSamsung, l10n.brandSamsungSteps),
                (l10n.brandXiaomi, l10n.brandXiaomiSteps),
                (l10n.brandOppo, l10n.brandOppoSteps),
                (l10n.brandVivo, l10n.brandVivoSteps),
                (l10n.brandOther, l10n.brandOtherSteps),
              ])
                ListTile(title: Text(brand), subtitle: Text(steps)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.tonal(onPressed: onPressed, child: Text(label)),
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: Text(text),
  );
}
