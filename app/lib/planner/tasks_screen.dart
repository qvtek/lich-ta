import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../look/look_widgets.dart';
import 'task_form.dart';
import 'task_tile.dart';

/// Mọi công việc: chưa xong ở trên, đã xong gom lại phía dưới.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, required this.repository, required this.now});

  final PlannerRepository repository;
  final DateTime Function() now;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  late final _tasks = widget.repository.watchTasks();

  Widget _tile(Task task) => TaskTile(
    key: ValueKey(task.id),
    repository: widget.repository,
    task: task,
    now: widget.now,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabTasks)),
      floatingActionButton: FloatingActionButton(
        heroTag: 'add-task',
        tooltip: l10n.newTask,
        onPressed: () => openTaskForm(context, repository: widget.repository),
        child: const Icon(Icons.add),
      ),
      body: StreamBuilder(
        stream: _tasks,
        builder: (context, snapshot) {
          final tasks = snapshot.data;
          if (tasks == null) return const SizedBox.shrink();
          if (tasks.isEmpty) return Center(child: Text(l10n.noTasks));
          final done = [
            for (final t in tasks)
              if (t.doneAt != null) t,
          ]..sort((a, b) => b.doneAt!.compareTo(a.doneAt!));
          return ListView(
            padding: EdgeInsets.only(bottom: bottomGap(context)),
            children: [
              for (final t in tasks)
                if (t.doneAt == null) _tile(t),
              if (done.isNotEmpty)
                ExpansionTile(
                  title: Text(l10n.doneCount(done.length)),
                  shape: const Border(),
                  children: [for (final t in done) _tile(t)],
                ),
            ],
          );
        },
      ),
    );
  }
}
