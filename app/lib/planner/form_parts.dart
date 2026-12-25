import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../l10n/app_localizations.dart';
import '../look/look_widgets.dart';
import '../lunar/lunar_calendar.dart';

/// Khung chung của màn hình nhập: nút lưu, nút xoá, hỏi lại trước khi bỏ.
class FormShell extends StatelessWidget {
  const FormShell({
    super.key,
    required this.title,
    required this.isDirty,
    required this.onSave,
    required this.children,
    this.onDelete,
  });

  final String title;
  final bool Function() isDirty;

  /// null khi đang lưu.
  final VoidCallback? onSave;
  final VoidCallback? onDelete;
  final List<Widget> children;

  Future<void> _confirmDiscard(BuildContext context) async {
    final l10n = L10n.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.discardTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.discard),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.keepEditing),
          ),
        ],
      ),
    );
    if (discard == true && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (isDirty()) {
          _confirmDiscard(context);
        } else {
          Navigator.pop(context);
        }
      },
      child: LookBackdrop(
        child: Scaffold(
          appBar: AppBar(
            title: Text(title),
            actions: [
              if (onDelete != null)
                IconButton(
                  onPressed: onDelete,
                  tooltip: l10n.delete,
                  icon: const Icon(Icons.delete_outline),
                ),
              TextButton(onPressed: onSave, child: Text(l10n.save)),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Ô nhập chữ có lề chuẩn của màn hình nhập.
class FormText extends StatelessWidget {
  const FormText({
    super.key,
    required this.controller,
    required this.label,
    this.multiline = false,
    this.autofocus = false,
    this.required = false,
  });

  final TextEditingController controller;
  final String label;
  final bool multiline;
  final bool autofocus;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextFormField(
        controller: controller,
        autofocus: autofocus,
        minLines: multiline ? 3 : 1,
        maxLines: multiline ? 8 : 1,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: multiline,
          border: const OutlineInputBorder(),
        ),
        validator: required
            ? (value) =>
                  (value ?? '').trim().isEmpty ? l10n.titleRequired : null
            : null,
      ),
    );
  }
}

/// Hàng chọn ngày (kèm ngày âm) và giờ.
class DateTimeRow extends StatelessWidget {
  const DateTimeRow({
    super.key,
    required this.label,
    required this.value,
    required this.showTime,
    required this.onChanged,
  });

  final String label;

  /// Theo giờ của máy.
  final DateTime value;
  final bool showTime;
  final ValueChanged<DateTime> onChanged;

  Future<void> _pickDate(BuildContext context) async {
    final picked = await pickDate(context, value);
    if (picked == null) return;
    onChanged(
      DateTime(picked.year, picked.month, picked.day, value.hour, value.minute),
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await pickTime(context, value);
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ListTile(
      title: Text('$label: ${l10n.shortDateText(value)}'),
      subtitle: Text(l10n.lunarShortText(value)),
      onTap: () => _pickDate(context),
      trailing: showTime
          ? OutlinedButton(
              onPressed: () => _pickTime(context),
              child: Text(l10n.timeText(value)),
            )
          : null,
    );
  }
}

Future<DateTime?> pickDate(BuildContext context, DateTime initial) =>
    showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(minSupportedYear),
      lastDate: DateTime(maxSupportedYear, 12, 31),
    );

/// Chọn giờ, giữ nguyên ngày của [initial].
Future<DateTime?> pickTime(BuildContext context, DateTime initial) async {
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (picked == null) return null;
  return DateTime(
    initial.year,
    initial.month,
    initial.day,
    picked.hour,
    picked.minute,
  );
}

/// Báo đã xoá, kèm nút hoàn tác.
void showDeleted(
  ScaffoldMessengerState messenger, {
  required String message,
  required String undoLabel,
  required VoidCallback onUndo,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        persist: false,
        action: SnackBarAction(label: undoLabel, onPressed: onUndo),
      ),
    );
}
