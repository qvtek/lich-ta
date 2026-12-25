import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import 'form_parts.dart';
import 'reminder_section.dart';

/// Mở màn hình thêm hoặc sửa công việc.
///
/// [day] là hạn mặc định của công việc mới. Trả về ngày hạn nếu đã lưu và
/// công việc có hạn.
Future<DateTime?> openTaskForm(
  BuildContext context, {
  required PlannerRepository repository,
  DateTime? day,
  Task? task,
}) async {
  final reminders = task == null
      ? null
      : await repository.remindersOf(ReminderOwner.task, task.id);
  if (!context.mounted) return null;
  return Navigator.push(
    context,
    MaterialPageRoute<DateTime>(
      builder: (_) => TaskForm(
        repository: repository,
        day: day,
        task: task,
        reminders: reminders,
      ),
    ),
  );
}

class TaskForm extends StatefulWidget {
  const TaskForm({
    super.key,
    required this.repository,
    this.day,
    this.task,
    this.reminders,
  });

  final PlannerRepository repository;
  final DateTime? day;
  final Task? task;

  /// Lời nhắc đang có; null khi thêm mới.
  final List<int>? reminders;

  @override
  State<TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<TaskForm> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.task?.title);
  late final _note = TextEditingController(text: widget.task?.note);

  // Theo giờ của máy.
  DateTime? _due;
  late bool _hasTime = !(widget.task?.dueAllDay ?? true);
  late bool _important = (widget.task?.priority ?? 0) > 0;
  late List<int> _reminders = widget.reminders ?? const [];
  bool _saving = false;
  late final Object _initial;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    if (_hasTime) {
      _due = task!.dueAt?.toLocal();
    } else {
      final day = task == null ? widget.day : task.dueDay;
      _due = day == null ? null : _atNine(day);
    }
    _initial = _snapshot();
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Giờ gợi ý khi người dùng bấm thêm giờ.
  DateTime _atNine(DateTime day) => DateTime(day.year, day.month, day.day, 9);

  Object _snapshot() => (
    _title.text,
    _note.text,
    _due,
    _hasTime,
    _important,
    _reminders.join(','),
  );

  Future<void> _addDate() async {
    final picked = await pickDate(context, DateTime.now());
    if (picked != null && mounted) setState(() => _due = _atNine(picked));
  }

  Future<void> _addTime() async {
    final picked = await pickTime(context, _due!);
    if (picked == null || !mounted) return;
    setState(() {
      _due = picked;
      _hasTime = true;
      // Đặt giờ là muốn được nhắc đúng giờ đó.
      _reminders = const [0];
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final failed = L10n.of(context).saveFailed;
    setState(() => _saving = true);
    final due = _due;
    try {
      await widget.repository.saveTask(
        TaskDraft(
          title: _title.text.trim(),
          note: _note.text.trim(),
          due: due,
          dueAllDay: !_hasTime,
          important: _important,
          reminders: _reminders,
        ),
        id: widget.task?.id,
      );
    } on Exception {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(failed)));
      return;
    }
    if (_reminders.isNotEmpty && mounted) await askForNotifications(context);
    navigator.pop(due == null ? null : dayOf(due));
  }

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = widget.repository;
    final id = widget.task!.id;
    await repository.setTaskDeleted(id, true);
    navigator.pop();
    showDeleted(
      messenger,
      message: l10n.taskDeleted,
      undoLabel: l10n.undo,
      onUndo: () => repository.setTaskDeleted(id, false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final isNew = widget.task == null;
    final due = _due;
    return Form(
      key: _formKey,
      child: FormShell(
        title: isNew ? l10n.newTask : l10n.editTask,
        isDirty: () => _snapshot() != _initial,
        onSave: _saving ? null : _save,
        onDelete: isNew ? null : _delete,
        children: [
          FormText(
            controller: _title,
            label: l10n.titleLabel,
            autofocus: isNew,
            required: true,
          ),
          if (due == null)
            ListTile(
              title: Text(l10n.noDueDate),
              trailing: const Icon(Icons.edit_calendar),
              onTap: _addDate,
            )
          else ...[
            DateTimeRow(
              label: l10n.dueDate,
              value: due,
              showTime: _hasTime,
              onChanged: (value) => setState(() => _due = value),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                children: [
                  TextButton(
                    onPressed: _hasTime
                        ? () => setState(() {
                            _hasTime = false;
                            _reminders = const [];
                          })
                        : _addTime,
                    child: Text(_hasTime ? l10n.clearTime : l10n.addTime),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _due = null;
                      _hasTime = false;
                      _reminders = const [];
                    }),
                    child: Text(l10n.clearDueDate),
                  ),
                ],
              ),
            ),
            ReminderSection(
              value: _reminders,
              allDay: !_hasTime,
              onChanged: (value) => setState(() => _reminders = value),
            ),
          ],
          SwitchListTile(
            title: Text(l10n.important),
            value: _important,
            onChanged: (value) => setState(() => _important = value),
          ),
          FormText(controller: _note, label: l10n.noteLabel, multiline: true),
        ],
      ),
    );
  }
}
