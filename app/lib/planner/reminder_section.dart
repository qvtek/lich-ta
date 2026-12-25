import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../l10n/app_localizations.dart';
import '../reminders/reminder_time.dart';

export '../reminders/reminder_scope.dart' show askForNotifications;

const _timedChoices = [0, 5, 10, 15, 30, 60, 120, 1440, 2880, 10080];

/// Phần chọn lời nhắc trên màn hình sự kiện và công việc.
class ReminderSection extends StatelessWidget {
  const ReminderSection({
    super.key,
    required this.value,
    required this.allDay,
    required this.onChanged,
  });

  /// Số phút nhắc trước.
  final List<int> value;
  final bool allDay;
  final ValueChanged<List<int>> onChanged;

  Future<void> _add(BuildContext context) async {
    final picked = allDay
        ? await showDialog<int>(
            context: context,
            builder: (_) => const _AllDayDialog(),
          )
        : await showModalBottomSheet<int>(
            context: context,
            showDragHandle: true,
            isScrollControlled: true,
            builder: (context) => SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final minutes in _timedChoices)
                      if (!value.contains(minutes))
                        ListTile(
                          title: Text(_label(L10n.of(context), minutes)),
                          onTap: () => Navigator.pop(context, minutes),
                        ),
                  ],
                ),
              ),
            ),
          );
    if (picked == null || value.contains(picked)) return;
    onChanged([...value, picked]..sort());
  }

  String _label(L10n l10n, int minutes) {
    if (allDay) {
      final at = splitAllDayReminder(minutes);
      return l10n.reminderAt(
        _daysText(l10n, at.daysBefore),
        l10n.timeText(DateTime(2000, 1, 1, at.hour, at.minute)),
      );
    }
    if (minutes == 0) return l10n.atStart;
    if (minutes % 1440 == 0) return l10n.daysBefore(minutes ~/ 1440);
    if (minutes % 60 == 0) return l10n.hoursBefore(minutes ~/ 60);
    return l10n.minutesBefore(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ListTile(
      title: Text(l10n.reminders),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (value.isEmpty) Text(l10n.noReminder),
            for (final minutes in value)
              InputChip(
                label: Text(_label(l10n, minutes)),
                onDeleted: () => onChanged([
                  for (final m in value)
                    if (m != minutes) m,
                ]),
              ),
            ActionChip(
              avatar: const Icon(Icons.add),
              label: Text(l10n.addReminder),
              onPressed: () => _add(context),
            ),
          ],
        ),
      ),
    );
  }
}

String _daysText(L10n l10n, int days) =>
    days == 0 ? l10n.sameDay : l10n.daysBefore(days);

/// Chọn nhắc trước mấy ngày và lúc mấy giờ.
class _AllDayDialog extends StatefulWidget {
  const _AllDayDialog();

  @override
  State<_AllDayDialog> createState() => _AllDayDialogState();
}

class _AllDayDialogState extends State<_AllDayDialog> {
  int _days = 1;
  TimeOfDay _time = const TimeOfDay(hour: defaultAllDayHour, minute: 0);

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      title: Text(l10n.addReminder),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<int>(
            initialValue: _days,
            isExpanded: true,
            menuMaxHeight: 360,
            decoration: InputDecoration(labelText: l10n.daysBeforeLabel),
            items: [
              for (var d = 0; d <= 30; d++)
                DropdownMenuItem(value: d, child: Text(_daysText(l10n, d))),
            ],
            onChanged: (d) => setState(() => _days = d!),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.timeLabel),
            trailing: Text(
              l10n.timeText(DateTime(2000, 1, 1, _time.hour, _time.minute)),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: _time,
              );
              if (picked != null && mounted) setState(() => _time = picked);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            allDayReminder(
              daysBefore: _days,
              hour: _time.hour,
              minute: _time.minute,
            ),
          ),
          child: Text(l10n.done),
        ),
      ],
    );
  }
}
