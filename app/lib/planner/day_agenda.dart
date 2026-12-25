import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../data/database.dart';
import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import 'event_form.dart';
import 'planner_items.dart';
import 'task_tile.dart';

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
    builder: (context, items) => Column(
      children: [
        for (final e in items.eventsOn(day))
          _EventTile(
            key: ValueKey(e.id),
            event: e,
            day: day,
            onTap: () async {
              final saved = await openEventForm(
                context,
                repository: repository,
                day: day,
                now: now,
                event: e,
              );
              if (saved != null) onSaved(saved);
            },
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
    ),
  );
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    super.key,
    required this.event,
    required this.day,
    required this.onTap,
  });

  final Event event;
  final DateTime day;
  final VoidCallback onTap;

  String _time(L10n l10n) {
    if (event.allDay) return l10n.allDay;
    final start = event.startAt.toLocal();
    final end = event.endAt.toLocal();
    // Qua đêm thì ghi kèm ngày ở đầu không thuộc ngày đang xem.
    String at(DateTime time) => dayOf(time) == day
        ? l10n.timeText(time)
        : '${l10n.timeText(time)} ${time.day}/${time.month}';
    return end.isAfter(start) ? l10n.timeRange(at(start), at(end)) : at(start);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ListTile(
      leading: Icon(Icons.event, color: Theme.of(context).colorScheme.tertiary),
      title: Text(event.title),
      subtitle: Text(
        [
          _time(l10n),
          if (event.location.isNotEmpty) event.location,
        ].join(' · '),
      ),
      onTap: onTap,
    );
  }
}
