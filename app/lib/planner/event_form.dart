import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import 'form_parts.dart';

/// Mở màn hình thêm hoặc sửa sự kiện. Trả về ngày bắt đầu nếu đã lưu.
Future<DateTime?> openEventForm(
  BuildContext context, {
  required PlannerRepository repository,
  required DateTime day,
  required DateTime Function() now,
  Event? event,
}) => Navigator.push(
  context,
  MaterialPageRoute<DateTime>(
    builder: (_) =>
        EventForm(repository: repository, day: day, now: now, event: event),
  ),
);

class EventForm extends StatefulWidget {
  const EventForm({
    super.key,
    required this.repository,
    required this.day,
    required this.now,
    this.event,
  });

  final PlannerRepository repository;

  /// Ngày đang xem, dùng làm ngày mặc định cho sự kiện mới.
  final DateTime day;
  final DateTime Function() now;
  final Event? event;

  @override
  State<EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<EventForm> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.event?.title);
  late final _location = TextEditingController(text: widget.event?.location);
  late final _note = TextEditingController(text: widget.event?.note);

  // Theo giờ của máy. Khi chọn cả ngày thì chỉ dùng phần ngày.
  late DateTime _start;
  late DateTime _end;
  late bool _allDay = widget.event?.allDay ?? false;
  bool _saving = false;
  late final Object _initial;

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    if (event != null && !event.allDay) {
      _start = event.startAt.toLocal();
      _end = event.endAt.toLocal();
    } else {
      final first = event?.firstDay ?? widget.day;
      final last = event?.lastDay ?? widget.day;
      final now = widget.now();
      // Hôm nay thì gợi ý giờ chẵn kế tiếp, ngày khác thì 9 giờ sáng.
      final hour = first == dayOf(now) ? min(now.hour + 1, 23) : 9;
      _start = DateTime(first.year, first.month, first.day, hour);
      _end = DateTime(last.year, last.month, last.day, hour + 1);
    }
    _initial = _snapshot();
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _note.dispose();
    super.dispose();
  }

  Object _snapshot() =>
      (_title.text, _location.text, _note.text, _start, _end, _allDay);

  bool get _endsBeforeStart =>
      _allDay ? dayOf(_end).isBefore(dayOf(_start)) : _end.isBefore(_start);

  // Dời giờ bắt đầu thì giờ kết thúc dời theo, giữ nguyên độ dài.
  void _changeStart(DateTime value) => setState(() {
    final length = _end.difference(_start);
    _start = value;
    if (!length.isNegative) _end = value.add(length);
  });

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _endsBeforeStart) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final failed = L10n.of(context).saveFailed;
    setState(() => _saving = true);
    final title = _title.text.trim();
    final location = _location.text.trim();
    final note = _note.text.trim();
    try {
      await widget.repository.saveEvent(
        _allDay
            ? EventDraft.allDay(
                title: title,
                firstDay: _start,
                lastDay: _end,
                location: location,
                note: note,
              )
            : EventDraft.timed(
                title: title,
                start: _start,
                end: _end,
                location: location,
                note: note,
              ),
        id: widget.event?.id,
      );
    } on Exception {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(failed)));
      return;
    }
    navigator.pop(dayOf(_start));
  }

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = widget.repository;
    final id = widget.event!.id;
    await repository.setEventDeleted(id, true);
    navigator.pop();
    showDeleted(
      messenger,
      message: l10n.eventDeleted,
      undoLabel: l10n.undo,
      onUndo: () => repository.setEventDeleted(id, false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final isNew = widget.event == null;
    return Form(
      key: _formKey,
      child: FormShell(
        title: isNew ? l10n.newEvent : l10n.editEvent,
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
          SwitchListTile(
            title: Text(l10n.allDay),
            value: _allDay,
            onChanged: (value) => setState(() => _allDay = value),
          ),
          DateTimeRow(
            label: l10n.starts,
            value: _start,
            showTime: !_allDay,
            onChanged: _changeStart,
          ),
          DateTimeRow(
            label: l10n.ends,
            value: _end,
            showTime: !_allDay,
            onChanged: (value) => setState(() => _end = value),
          ),
          if (_endsBeforeStart)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                l10n.endBeforeStart,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          FormText(controller: _location, label: l10n.locationLabel),
          FormText(controller: _note, label: l10n.noteLabel, multiline: true),
        ],
      ),
    );
  }
}
