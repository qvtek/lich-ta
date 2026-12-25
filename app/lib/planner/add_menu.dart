import 'package:material_ui/material_ui.dart';

import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import 'event_form.dart';
import 'task_form.dart';

/// Hỏi thêm sự kiện hay công việc rồi mở màn hình nhập.
///
/// Trả về ngày của mục vừa lưu, hoặc null nếu không lưu.
Future<DateTime?> showAddMenu(
  BuildContext context, {
  required PlannerRepository repository,
  required DateTime day,
  required DateTime Function() now,
}) async {
  final isEvent = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final l10n = L10n.of(context);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.event),
              title: Text(l10n.event),
              onTap: () => Navigator.pop(context, true),
            ),
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: Text(l10n.task),
              onTap: () => Navigator.pop(context, false),
            ),
          ],
        ),
      );
    },
  );
  if (isEvent == null || !context.mounted) return null;
  return isEvent
      ? openEventForm(context, repository: repository, day: day, now: now)
      : openTaskForm(context, repository: repository, day: day);
}
