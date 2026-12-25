import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../data/database.dart';
import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../look/look_widgets.dart';
import 'task_form.dart';

class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.repository,
    required this.task,
    required this.now,
    this.showDate = true,
    this.onSaved,
  });

  final PlannerRepository repository;
  final Task task;
  final DateTime Function() now;

  /// Ghi cả ngày hạn, hay chỉ ghi giờ khi đang xem trong một ngày.
  final bool showDate;

  /// Gọi với ngày hạn mới sau khi sửa.
  final ValueChanged<DateTime>? onSaved;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    final done = task.doneAt != null;
    final overdue = task.isOverdue(now());
    final due = task.dueAt;
    final subtitle = [
      if (overdue) l10n.overdue,
      if (due != null && showDate) l10n.shortDateText(task.dueDay!),
      if (due != null && !task.dueAllDay) l10n.timeText(due.toLocal()),
    ].join(' · ');
    return LookCard(
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 4, right: 16),
        leading: Checkbox(
          value: done,
          semanticLabel: task.title,
          onChanged: (value) => repository.setTaskDone(task.id, value ?? false),
        ),
        title: Text(
          task.title,
          style: done
              ? TextStyle(
                  decoration: TextDecoration.lineThrough,
                  color: colors.onSurfaceVariant,
                )
              : null,
        ),
        subtitle: subtitle.isEmpty
            ? null
            : Text(
                subtitle,
                style: overdue ? TextStyle(color: colors.error) : null,
              ),
        trailing: task.priority > 0 && !done
            ? Icon(
                Icons.star,
                size: 20,
                color: colors.primary,
                semanticLabel: l10n.important,
              )
            : null,
        onTap: () async {
          final day = await openTaskForm(
            context,
            repository: repository,
            task: task,
          );
          if (day != null) onSaved?.call(day);
        },
      ),
    );
  }
}
