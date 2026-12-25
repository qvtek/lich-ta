import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'reminder_service.dart';

/// Đưa [ReminderService] xuống mọi màn hình, và đồng bộ lại khi mở app.
class ReminderScope extends StatefulWidget {
  const ReminderScope({super.key, required this.service, required this.child});

  final ReminderService service;
  final Widget child;

  static ReminderService of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Inherited>()!.service;

  @override
  State<ReminderScope> createState() => _ReminderScopeState();
}

class _ReminderScopeState extends State<ReminderScope> {
  late final _lifecycle = AppLifecycleListener(
    onResume: () => widget.service.sync(),
  );

  /// Mỗi lần mở app chỉ hỏi quyền một lần, không làm phiền.
  bool asked = false;

  @override
  void initState() {
    super.initState();
    _lifecycle;
    widget.service.start();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Inherited(service: widget.service, state: this, child: widget.child);
}

class _Inherited extends InheritedWidget {
  const _Inherited({
    required this.service,
    required this.state,
    required super.child,
  });

  final ReminderService service;
  final _ReminderScopeState state;

  @override
  bool updateShouldNotify(_Inherited old) => service != old.service;
}

/// Vừa lưu mục có lời nhắc: chưa có quyền thông báo thì giải thích rồi xin.
Future<void> askForNotifications(BuildContext context) async {
  final scope = context.getInheritedWidgetOfExactType<_Inherited>()!;
  if (scope.state.asked || await scope.service.notifier.isEnabled()) return;
  scope.state.asked = true;
  if (!context.mounted) return;
  final l10n = L10n.of(context);
  final agreed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.askTitle),
      content: Text(l10n.askBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.later),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.allow),
        ),
      ],
    ),
  );
  if (agreed ?? false) await scope.service.notifier.requestPermission();
}
