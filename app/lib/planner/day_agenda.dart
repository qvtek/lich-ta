import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../calendar/month_grid.dart';
import '../data/days.dart';
import '../data/occurrence.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import 'event_form.dart';
import 'planner_items.dart';
import 'task_tile.dart';

/// Sự kiện lặp thì hỏi sửa một lần hay mọi lần trước khi mở.
///
/// [day] là ngày đang xem; [onSaved] nhận ngày mới nếu cần chuyển tới.
Future<void> openOccurrence(
  BuildContext context,
  Occurrence occurrence, {
  required PlannerRepository repository,
  required DateTime day,
  required DateTime Function() now,
  required ValueChanged<DateTime> onSaved,
}) async {
  var scope = EditScope.all;
  if (occurrence.isRecurring) {
    final picked = await showModalBottomSheet<EditScope>(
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
                title: Text(l10n.editOne),
                onTap: () => Navigator.pop(context, EditScope.one),
              ),
              ListTile(
                leading: const Icon(Icons.repeat),
                title: Text(l10n.editAll),
                onTap: () => Navigator.pop(context, EditScope.all),
              ),
            ],
          ),
        );
      },
    );
    if (picked == null || !context.mounted) return;
    scope = picked;
  }
  final saved = await openEventForm(
    context,
    repository: repository,
    day: day,
    now: now,
    occurrence: occurrence,
    scope: scope,
  );
  // Sửa mọi lần thì ở lại ngày đang xem, không nhảy về lần đầu tiên.
  final stay = occurrence.isRecurring && scope == EditScope.all;
  if (saved != null && !stay) onSaved(saved);
}

/// Sự kiện và công việc của một ngày.
class DayAgenda extends StatelessWidget {
  const DayAgenda({
    super.key,
    required this.repository,
    required this.day,
    required this.now,
    required this.onSaved,
  });

  final PlannerRepository repository;
  final DateTime day;
  final DateTime Function() now;
  final ValueChanged<DateTime> onSaved;

  @override
  Widget build(BuildContext context) => PlannerItemsBuilder(
    repository: repository,
    first: day,
    last: day,
    builder: (context, items) => DayItems(
      repository: repository,
      items: items,
      day: day,
      now: now,
      onSaved: onSaved,
    ),
  );
}

/// Phần của ngày [day] trong [items] đã đọc sẵn.
class DayItems extends StatelessWidget {
  const DayItems({
    super.key,
    required this.repository,
    required this.items,
    required this.day,
    required this.now,
    required this.onSaved,
  });

  final PlannerRepository repository;
  final PlannerItems items;
  final DateTime day;
  final DateTime Function() now;
  final ValueChanged<DateTime> onSaved;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final o in items.eventsOn(day))
        _EventTile(
          key: ValueKey((o.event.id, o.originalDay)),
          occurrence: o,
          day: day,
          onTap: () => openOccurrence(
            context,
            o,
            repository: repository,
            day: day,
            now: now,
            onSaved: onSaved,
          ),
        ),
      for (final t in items.tasksOn(day))
        TaskTile(
          key: ValueKey(t.id),
          repository: repository,
          task: t,
          now: now,
          showDate: false,
          onSaved: onSaved,
        ),
    ],
  );
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    super.key,
    required this.occurrence,
    required this.day,
    required this.onTap,
  });

  final Occurrence occurrence;
  final DateTime day;
  final VoidCallback onTap;

  String _time(L10n l10n) {
    if (occurrence.allDay) return l10n.allDay;
    final start = occurrence.startAt.toLocal();
    final end = occurrence.endAt.toLocal();
    // Qua đêm thì ghi kèm ngày ở đầu không thuộc ngày đang xem.
    String at(DateTime time) => dayOf(time) == day
        ? l10n.timeText(time)
        : '${l10n.timeText(time)} ${time.day}/${time.month}';
    return end.isAfter(start) ? l10n.timeRange(at(start), at(end)) : at(start);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return LookCard(
      child: ListTile(
        minLeadingWidth: 4,
        leading: ColorBar(eventColor(occurrence.event, LookStyle.of(context))),
        title: Text(occurrence.title),
        subtitle: Text(
          [
            _time(l10n),
            if (occurrence.location.isNotEmpty) occurrence.location,
          ].join(' · '),
        ),
        trailing: occurrence.isRecurring
            ? Icon(Icons.repeat, size: 20, semanticLabel: l10n.repeat)
            : null,
        onTap: onTap,
      ),
    );
  }
}
