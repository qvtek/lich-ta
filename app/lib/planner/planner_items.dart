import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/days.dart';
import '../data/occurrence.dart';
import '../data/planner_repository.dart';

/// Sự kiện và công việc đã đọc từ database.
class PlannerItems {
  const PlannerItems(this.events, this.tasks);

  final List<Occurrence> events;
  final List<Task> tasks;

  List<Occurrence> eventsOn(DateTime day) => [
    for (final e in events)
      if (e.occursOn(day)) e,
  ];

  List<Task> tasksOn(DateTime day) => [
    for (final t in tasks)
      if (t.dueDay == day) t,
  ];

  bool hasItemsOn(DateTime day) =>
      events.any((e) => e.occursOn(day)) || tasks.any((t) => t.dueDay == day);

  bool hasOpenItemsOn(DateTime day) =>
      events.any((e) => e.occursOn(day)) ||
      tasks.any((t) => t.doneAt == null && t.dueDay == day);
}

/// Theo dõi sự kiện, công việc từ [first] đến [last], tự vẽ lại khi có thay đổi.
class PlannerItemsBuilder extends StatefulWidget {
  const PlannerItemsBuilder({
    super.key,
    required this.repository,
    required this.first,
    required this.last,
    required this.builder,
  });

  final PlannerRepository repository;
  final DateTime first;
  final DateTime last;
  final Widget Function(BuildContext context, PlannerItems items) builder;

  @override
  State<PlannerItemsBuilder> createState() => _PlannerItemsBuilderState();
}

class _PlannerItemsBuilderState extends State<PlannerItemsBuilder> {
  late Stream<List<Occurrence>> _events = _watch();
  late final Stream<List<Task>> _tasks = widget.repository.watchTasks();

  Stream<List<Occurrence>> _watch() =>
      widget.repository.watchOccurrences(widget.first, widget.last);

  @override
  void didUpdateWidget(PlannerItemsBuilder old) {
    super.didUpdateWidget(old);
    if (old.first != widget.first || old.last != widget.last) {
      _events = _watch();
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _events,
    builder: (context, events) => StreamBuilder(
      stream: _tasks,
      builder: (context, tasks) => widget.builder(
        context,
        PlannerItems(events.data ?? const [], tasks.data ?? const []),
      ),
    ),
  );
}
