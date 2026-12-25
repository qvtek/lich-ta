import 'package:material_ui/material_ui.dart';

import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import 'event_form.dart';
import 'task_form.dart';

enum _Kind { event, birthday, memorial, task }

/// Hỏi thêm loại gì rồi mở màn hình nhập.
///
/// Trả về ngày của mục vừa lưu, hoặc null nếu không lưu.
Future<DateTime?> showAddMenu(
  BuildContext context, {
  required PlannerRepository repository,
  required DateTime day,
  required DateTime Function() now,
}) async {
  final kind = await showModalBottomSheet<_Kind>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      final l10n = L10n.of(context);
      Widget row(_Kind kind, IconData icon, String title, [String? hint]) =>
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: hint == null ? null : Text(hint),
            onTap: () => Navigator.pop(context, kind),
          );
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              row(_Kind.event, Icons.event, l10n.event),
              row(
                _Kind.birthday,
                Icons.cake_outlined,
                l10n.birthday,
                l10n.birthdayHint,
              ),
              row(
                _Kind.memorial,
                Icons.nightlight_outlined,
                l10n.memorial,
                l10n.memorialHint,
              ),
              row(_Kind.task, Icons.check_circle_outline, l10n.task),
            ],
          ),
        ),
      );
    },
  );
  if (kind == null || !context.mounted) return null;
  if (kind == _Kind.task) {
    return openTaskForm(context, repository: repository, day: day);
  }
  final l10n = L10n.of(context);
  return openEventForm(
    context,
    repository: repository,
    day: day,
    now: now,
    titlePrefix: switch (kind) {
      _Kind.birthday => l10n.birthday,
      _Kind.memorial => l10n.memorial,
      _ => null,
    },
  );
}
