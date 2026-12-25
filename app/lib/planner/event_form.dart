import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/days.dart';
import '../data/occurrence.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../reminders/reminder_time.dart';
import 'form_parts.dart';
import 'reminder_section.dart';
import 'repeat_section.dart';

/// Sửa riêng một lần của sự kiện lặp, hay mọi lần.
enum EditScope { one, all }

/// Mở màn hình thêm hoặc sửa sự kiện. Trả về ngày bắt đầu nếu đã lưu.
Future<DateTime?> openEventForm(
  BuildContext context, {
  required PlannerRepository repository,
  required DateTime day,
  required DateTime Function() now,
  Occurrence? occurrence,
  EditScope scope = EditScope.all,
  DateTime? start,
  String? titlePrefix,
}) async {
  final reminders = occurrence == null
      ? null
      : await repository.remindersOf(ReminderOwner.event, occurrence.event.id);
  if (!context.mounted) return null;
  return Navigator.push(
    context,
    MaterialPageRoute<DateTime>(
      builder: (_) => EventForm(
        repository: repository,
        day: day,
        now: now,
        occurrence: occurrence,
        scope: scope,
        reminders: reminders,
        start: start,
        titlePrefix: titlePrefix,
      ),
    ),
  );
}

class EventForm extends StatefulWidget {
  const EventForm({
    super.key,
    required this.repository,
    required this.day,
    required this.now,
    this.occurrence,
    this.scope = EditScope.all,
    this.reminders,
    this.start,
    this.titlePrefix,
  });

  final PlannerRepository repository;

  /// Ngày đang xem, dùng làm ngày mặc định cho sự kiện mới.
  final DateTime day;
  final DateTime Function() now;
  final Occurrence? occurrence;
  final EditScope scope;

  /// Lời nhắc đang có; null khi thêm mới.
  final List<int>? reminders;

  /// Giờ bắt đầu gợi ý cho sự kiện mới, khi bấm vào một khung giờ.
  final DateTime? start;

  /// Đầu tên điền sẵn cho sự kiện mới, như "Sinh nhật"; cách lặp tự theo tên.
  final String? titlePrefix;

  @override
  State<EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<EventForm> {
  /// Sửa mọi lần thì bắt đầu từ lần gốc, không phải lần đang bấm vào.
  late final Occurrence? _original = switch (widget.occurrence) {
    final o? when widget.scope == EditScope.all => Occurrence.base(o.event),
    final o => o,
  };
  bool get _isOne => widget.scope == EditScope.one && widget.occurrence != null;

  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: _original?.title);
  late final _location = TextEditingController(text: _original?.location);
  late final _note = TextEditingController(text: _original?.note);

  // Theo giờ của máy. Khi chọn cả ngày thì chỉ dùng phần ngày.
  late DateTime _start;
  late DateTime _end;
  late bool _allDay = _original?.allDay ?? false;
  late RepeatChoice _repeat;
  late List<int> _reminders;

  /// Người dùng tự chỉnh lời nhắc thì không tự đổi theo kiểu lặp nữa.
  late bool _ownReminders = widget.reminders != null;
  bool _saving = false;

  /// Người dùng tự chọn kiểu lặp hay cả ngày thì tên không tự đổi nữa.
  bool _ownRepeat = false;
  bool _ownAllDay = false;
  late final Object _initial;

  @override
  void initState() {
    super.initState();
    final event = _original;
    if (event != null && !event.allDay) {
      _start = event.startAt.toLocal();
      _end = event.endAt.toLocal();
    } else {
      final first = event?.firstDay ?? widget.day;
      final last = event?.lastDay ?? widget.day;
      final now = widget.now();
      // Hôm nay thì gợi ý giờ chẵn kế tiếp, ngày khác thì 9 giờ sáng.
      final hour =
          widget.start?.hour ??
          (first == dayOf(now) ? min(now.hour + 1, 23) : 9);
      _start = DateTime(first.year, first.month, first.day, hour);
      _end = DateTime(last.year, last.month, last.day, hour + 1);
    }
    _repeat = RepeatChoice.from(
      event?.event.recurrence,
      // Quy tắc đã lưu tính theo múi giờ của sự kiện, không phải của máy.
      event == null ? dayOf(_start) : ruleStartDay(event.event),
    );
    _reminders = widget.reminders ?? _defaultReminders();
    if (event == null) _title.addListener(_repeatByTitle);
    if (widget.titlePrefix case final prefix?) _title.text = '$prefix ';
    _initial = _snapshot();
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _note.dispose();
    super.dispose();
  }

  List<int> _defaultReminders() => defaultReminders(
    allDay: _allDay,
    dayBefore:
        _repeat.isLunar ||
        // Sinh nhật lặp hằng năm theo ngày dương.
        (_repeat.kind == RepeatKind.yearly &&
            RepeatKind.byTitle(_title.text) == RepeatKind.yearly),
  );

  Object _snapshot() => (
    _title.text,
    _location.text,
    _note.text,
    _start,
    _end,
    _allDay,
    _repeat,
    _reminders.join(','),
  );

  /// Giỗ thì lặp theo ngày âm, sinh nhật theo ngày dương, đều cả ngày.
  void _repeatByTitle() {
    if (_ownRepeat) return;
    final kind = RepeatKind.byTitle(_title.text);
    if (kind == _repeat.kind) return;
    setState(() {
      _repeat = _repeat.copyWith(kind: kind);
      if (!_ownAllDay) _allDay = kind != RepeatKind.none;
      if (!_ownReminders) _reminders = _defaultReminders();
    });
  }

  // "15 phút trước" vô nghĩa với mục cả ngày, nên đổi sang lời nhắc mặc định.
  // Ai đã bỏ hết lời nhắc thì vẫn để trống.
  void _changeAllDay(bool value) => setState(() {
    _allDay = value;
    _ownAllDay = true;
    if (!_ownReminders || _reminders.isNotEmpty) {
      _reminders = _defaultReminders();
    }
  });

  bool get _endsBeforeStart =>
      _allDay ? dayOf(_end).isBefore(dayOf(_start)) : _end.isBefore(_start);

  // Dời giờ bắt đầu thì giờ kết thúc dời theo, giữ nguyên độ dài.
  void _changeStart(DateTime value) => setState(() {
    final length = _end.difference(_start);
    if (dayOf(value) != dayOf(_start)) {
      _repeat = _repeat.movedTo(dayOf(value), from: dayOf(_start));
    }
    _start = value;
    if (!length.isNegative) _end = value.add(length);
  });

  void _changeRepeat(RepeatChoice value) => setState(() {
    // Giỗ, rằm thường là cả ngày; vẫn tắt được.
    if (widget.occurrence == null && value.isLunar && !_repeat.isLunar) {
      _allDay = true;
    }
    _repeat = value;
    _ownRepeat = true;
    if (!_ownReminders) _reminders = _defaultReminders();
  });

  /// Chọn ngày âm thì dời ngày bắt đầu tới lần gần nhất từ hôm nay.
  void _changeLunar(RepeatChoice value) {
    final today = dayOf(widget.now());
    final next = value.recurrence!
        .days(start: today, from: today, to: addDays(today, 800))
        .firstOrNull;
    setState(() {
      if (next != null) {
        final length = _end.difference(_start);
        _start = DateTime(
          next.year,
          next.month,
          next.day,
          _start.hour,
          _start.minute,
        );
        if (!length.isNegative) _end = _start.add(length);
      }
      final start = dayOf(_start);
      _repeat = value.copyWith(start: start, weekdays: {start.weekday});
      _ownRepeat = true;
    });
  }

  bool get _untilBeforeStart {
    final until = _repeat.until;
    return !_isOne &&
        _repeat.kind != RepeatKind.none &&
        until != null &&
        until.isBefore(dayOf(_start));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() ||
        _endsBeforeStart ||
        _untilBeforeStart) {
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final failed = L10n.of(context).saveFailed;
    setState(() => _saving = true);
    final title = _title.text.trim();
    final location = _location.text.trim();
    final note = _note.text.trim();
    try {
      final recurrence = _isOne ? null : _repeat.recurrence;
      final draft = _allDay
          ? EventDraft.allDay(
              title: title,
              firstDay: _start,
              lastDay: _end,
              location: location,
              note: note,
              recurrence: recurrence,
              reminders: _reminders,
            )
          : EventDraft.timed(
              title: title,
              start: _start,
              end: _end,
              location: location,
              note: note,
              recurrence: recurrence,
              reminders: _reminders,
            );
      if (_isOne) {
        await widget.repository.saveOccurrence(widget.occurrence!, draft);
      } else {
        await widget.repository.saveEvent(
          draft,
          id: widget.occurrence?.event.id,
        );
      }
    } on Exception {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(failed)));
      return;
    }
    if (!_isOne && _reminders.isNotEmpty && mounted) {
      await askForNotifications(context);
    }
    navigator.pop(dayOf(_start));
  }

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = widget.repository;
    final occurrence = widget.occurrence!;
    final isOne = _isOne;
    Future<void> setDeleted(bool deleted) => isOne
        ? repository.setOccurrenceCancelled(occurrence, deleted)
        : repository.setEventDeleted(occurrence.event.id, deleted);
    await setDeleted(true);
    navigator.pop();
    showDeleted(
      messenger,
      message: isOne ? l10n.occurrenceDeleted : l10n.eventDeleted,
      undoLabel: l10n.undo,
      onUndo: () => setDeleted(false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final isNew = widget.occurrence == null;
    final isSeries = widget.occurrence?.isRecurring ?? false;
    return Form(
      key: _formKey,
      child: FormShell(
        title: isNew
            ? l10n.newEvent
            : !isSeries
            ? l10n.editEvent
            : _isOne
            ? l10n.editOne
            : l10n.editAll,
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
            onChanged: _changeAllDay,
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
          if (!_isOne)
            ValueListenableBuilder(
              valueListenable: _title,
              builder: (context, title, _) => RepeatSection(
                value: _repeat,
                start: dayOf(_start),
                title: title.text,
                onChanged: _changeRepeat,
                onLunarPicked: _changeLunar,
              ),
            ),
          if (_untilBeforeStart)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                l10n.untilBeforeStart,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (!_isOne)
            ReminderSection(
              value: _reminders,
              allDay: _allDay,
              onChanged: (value) => setState(() {
                _reminders = value;
                _ownReminders = true;
              }),
            ),
          FormText(controller: _location, label: l10n.locationLabel),
          FormText(controller: _note, label: l10n.noteLabel, multiline: true),
        ],
      ),
    );
  }
}
