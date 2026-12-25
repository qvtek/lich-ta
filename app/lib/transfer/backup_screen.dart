import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../calendar/day_text.dart';
import '../data/database.dart';
import '../data/planner_data.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../look/look_widgets.dart';
import '../reminders/reminder_time.dart';
import 'backup_file.dart';
import 'file_gateway.dart';
import 'ics_reader.dart';
import 'ics_writer.dart';

/// Sao lưu, khôi phục, nhập và xuất lịch.
class BackupScreen extends StatefulWidget {
  const BackupScreen({
    super.key,
    required this.repository,
    required this.now,
    required this.files,
  });

  final PlannerRepository repository;
  final DateTime Function() now;
  final FileGateway files;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  late final _transfer = widget.repository.transfer;
  bool _busy = false;

  /// Đang ghi vào database, không tính lúc chờ người dùng chọn.
  bool _writing = false;

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Mỗi lúc chỉ làm một việc; lỗi gì cũng báo, không im lặng.
  Future<void> _run(Future<void> Function(L10n l10n) work) async {
    if (_busy) return;
    final l10n = L10n.of(context);
    setState(() => _busy = true);
    try {
      await work(l10n);
    } on NewerBackupException {
      _say(l10n.fileNewer);
    } on FormatException {
      _say(l10n.fileInvalid);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      _say(l10n.fileFailed);
    } finally {
      if (mounted) setState(() => _busy = _writing = false);
    }
  }

  Future<void> _save(
    String extension,
    String mimeType,
    Uint8List Function(PlannerData data) encode,
  ) => _run((l10n) async {
    final data = await _transfer.readAll();
    if (data.isEmpty) return _say(l10n.nothingToSave);
    final now = widget.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final saved = await widget.files.save(
      'lich-ta-${now.year}-${two(now.month)}-${two(now.day)}.$extension',
      mimeType,
      encode(data),
    );
    if (saved) _say(l10n.fileSaved);
  });

  /// Nhận ra loại file, nên bấm nhầm nút vẫn làm đúng việc.
  Future<void> _open() => _run((l10n) async {
    final bytes = await widget.files.open();
    if (bytes == null) return;
    switch (openFile(bytes)) {
      case final BackupFile file:
        await _restore(l10n, file);
      case final IcsFiles file:
        await _import(l10n, file);
    }
  });

  String _contents(L10n l10n, PlannerData data) =>
      l10n.fileContents(data.events.length, data.tasks.length);

  Future<void> _restore(L10n l10n, BackupFile file) async {
    final current = await _transfer.readAll();
    final agreed = await _confirm(
      title: l10n.restoreConfirm,
      body: l10n.restoreBody(
        l10n.shortDateText(file.createdAt.toLocal()),
        _contents(l10n, file.data),
        _contents(l10n, current),
      ),
      action: l10n.restoreAction,
    );
    if (!agreed) return;
    await _change(l10n, () async {
      await _transfer.replaceAll(file.data);
      return l10n.restored;
    });
  }

  Future<void> _import(L10n l10n, IcsFiles file) async {
    final result = readIcs(
      file.texts,
      timezone: await widget.repository.timezone(),
      now: widget.now(),
    );
    final data = result.data;
    if (data.isEmpty) {
      return _say(result.failed > 0 ? l10n.fileInvalid : l10n.fileEmpty);
    }
    final reminded = {for (final r in data.reminders) r.ownerId};
    // File của Google Lịch không kèm lời nhắc, nhập xong mà im lặng thì dễ lỡ.
    final silent = [
      for (final e in data.events)
        if (!e.allDay && !reminded.contains(e.id)) e,
    ];
    var remind = silent.isNotEmpty;
    final agreed = await _confirm(
      title: l10n.importConfirm,
      body: [
        '${_contents(l10n, data)}.',
        if (result.failed > 0) l10n.importFailedItems(result.failed),
        if (result.simplified > 0) l10n.importSimplified(result.simplified),
      ].join('\n\n'),
      action: l10n.importAction,
      extra: silent.isEmpty
          ? null
          : StatefulBuilder(
              builder: (context, setState) => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l10n.importRemind(silent.length)),
                value: remind,
                onChanged: (value) => setState(() => remind = value!),
              ),
            ),
    );
    if (!agreed) return;
    await _change(l10n, () async {
      final (:added, :existing) = await _transfer.addNew(
        remind ? _withReminders(data, silent) : data,
      );
      return l10n.imported(added, existing);
    });
  }

  static PlannerData _withReminders(PlannerData data, List<Event> events) =>
      PlannerData(
        events: data.events,
        exceptions: data.exceptions,
        tasks: data.tasks,
        reminders: [
          ...data.reminders,
          for (final e in events)
            for (final m in defaultReminders(allDay: false, isLunar: false))
              Reminder(
                id: const Uuid().v4(),
                ownerType: ReminderOwner.event,
                ownerId: e.id,
                minutesBefore: m,
                updatedAt: e.updatedAt,
              ),
        ],
      );

  /// Làm xong thì cho hoàn tác về đúng như trước.
  Future<void> _change(L10n l10n, Future<String> Function() change) async {
    if (mounted) setState(() => _writing = true);
    final before = await _transfer.readAll(deleted: true);
    final done = await change();
    if (!mounted) return;
    // Giữ sẵn, vì có thể bấm hoàn tác sau khi đã rời màn hình này.
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(done),
          persist: false,
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () => _transfer
                .replaceAll(before)
                .then(
                  (_) => say(l10n.undone),
                  onError: (Object _) => say(l10n.fileFailed),
                ),
          ),
        ),
      );
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    Widget? extra,
  }) async {
    if (!mounted) return false;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(body), ?extra],
        ),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(L10n.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return agreed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    Widget button(String label, VoidCallback onPressed) => Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.tonal(
        onPressed: _busy ? null : onPressed,
        child: Text(label),
      ),
    );
    return LookBackdrop(
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.backup),
          bottom: _writing
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l10n.backupTitle, style: text.titleMedium),
              const SizedBox(height: 6),
              Text(l10n.backupHint),
              const SizedBox(height: 8),
              button(
                l10n.backupSave,
                () => _save(
                  'json',
                  'application/json',
                  (data) => encodeBackup(data, widget.now()),
                ),
              ),
              button(l10n.backupRestore, _open),
              const Divider(height: 40),
              Text(l10n.exchangeTitle, style: text.titleMedium),
              const SizedBox(height: 6),
              Text(l10n.importHint),
              const SizedBox(height: 8),
              button(l10n.importFile, _open),
              const SizedBox(height: 16),
              Text(l10n.exportHint),
              const SizedBox(height: 8),
              button(
                l10n.exportFile,
                () => _save(
                  'ics',
                  'text/calendar',
                  (data) => utf8.encode(writeIcs(data, now: widget.now())),
                ),
              ),
              const Divider(height: 40),
              Text(l10n.googleTitle, style: text.titleMedium),
              const SizedBox(height: 6),
              Text(l10n.googleSteps),
            ],
          ),
        ),
      ),
    );
  }
}
