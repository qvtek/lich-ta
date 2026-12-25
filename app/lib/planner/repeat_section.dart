import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../calendar/month_grid.dart';
import '../data/days.dart';
import '../l10n/app_localizations.dart';
import '../lunar/lunar_calendar.dart';
import '../recurrence/recurrence.dart';
import '../settings/app_settings.dart';
import 'form_parts.dart';

enum RepeatKind {
  none,
  daily,
  weekly,
  monthly,
  yearly,
  lunarMonthly,
  lunarYearly,

  /// Quy tắc nhập từ app khác mà giao diện chưa sửa được, giữ nguyên.
  custom;

  /// Kiểu lặp hợp với tên của sự kiện mới. Chỉ xét chữ đầu, vì "Mua quà sinh
  /// nhật" không phải là sinh nhật.
  static RepeatKind byTitle(String title) {
    final name = title.trimLeft().toLowerCase();
    if (_memorial.hasMatch(name)) return lunarYearly;
    if (_birthday.hasMatch(name)) return yearly;
    return none;
  }

  static final _memorial = RegExp('^((đám|ngày) )?giỗ');
  static final _birthday = RegExp('^(ngày )?sinh nhật');

  String label(L10n l10n) => switch (this) {
    none => l10n.repeatNone,
    daily => l10n.repeatDaily,
    weekly => l10n.repeatWeekly,
    monthly => l10n.repeatMonthly,
    yearly => l10n.repeatYearly,
    lunarMonthly => l10n.repeatLunarMonthly,
    lunarYearly => l10n.repeatLunarYearly,
    custom => l10n.repeatCustom,
  };
}

/// Lựa chọn lặp lại đang nhập trên màn hình sự kiện.
@immutable
class RepeatChoice {
  const RepeatChoice({
    required this.kind,
    required this.start,
    required this.weekdays,
    required this.lunarDay,
    required this.lunarMonth,
    required this.lunarLeap,
    this.includeLeap = false,
    this.until,
    this.rrule,
  });

  /// Lấy từ quy tắc đã lưu; phần nào chưa có thì theo ngày bắt đầu [start].
  factory RepeatChoice.from(Recurrence? recurrence, DateTime start) {
    final lunar = solarToLunar(start);
    final base = RepeatChoice(
      kind: RepeatKind.none,
      start: start,
      weekdays: {start.weekday},
      lunarDay: lunar.day,
      lunarMonth: lunar.month,
      lunarLeap: lunar.isLeap,
    );
    return switch (recurrence) {
      null => base,
      SolarRecurrence(:final rrule) when recurrence.simplified(start) == null =>
        base.copyWith(
          kind: RepeatKind.custom,
          rrule: rrule,
          until: () => recurrence.until,
        ),
      SolarRecurrence() => base.copyWith(
        kind: switch (recurrence.frequency) {
          SolarFrequency.daily => RepeatKind.daily,
          SolarFrequency.weekly => RepeatKind.weekly,
          SolarFrequency.monthly => RepeatKind.monthly,
          SolarFrequency.yearly => RepeatKind.yearly,
          null => RepeatKind.none,
        },
        weekdays: {start.weekday, ...recurrence.weekdays},
        until: () => recurrence.until,
      ),
      LunarRecurrence(:final month) => base.copyWith(
        kind: month == null ? RepeatKind.lunarMonthly : RepeatKind.lunarYearly,
        lunarDay: recurrence.day,
        lunarMonth: month,
        lunarLeap: month == null ? null : recurrence.isLeap,
        includeLeap: month != null && recurrence.includeLeap,
        until: () => recurrence.until,
      ),
    };
  }

  final RepeatKind kind;

  /// Ngày bắt đầu, để biết có phải lùi ở tháng thiếu không.
  final DateTime start;

  /// Luôn có thứ của ngày bắt đầu.
  final Set<int> weekdays;
  final int lunarDay;
  final int lunarMonth;
  final bool lunarLeap;
  final bool includeLeap;
  final DateTime? until;

  /// Quy tắc gốc của [RepeatKind.custom].
  final String? rrule;

  bool get isLunar =>
      kind == RepeatKind.lunarMonthly || kind == RepeatKind.lunarYearly;

  Recurrence? get recurrence => switch (kind) {
    RepeatKind.none => null,
    RepeatKind.custom => SolarRecurrence(rrule!),
    RepeatKind.daily => SolarRecurrence.simple(
      SolarFrequency.daily,
      until: until,
    ),
    RepeatKind.weekly => SolarRecurrence.simple(
      SolarFrequency.weekly,
      weekdays: weekdays,
      until: until,
    ),
    RepeatKind.monthly => SolarRecurrence.simple(
      SolarFrequency.monthly,
      until: until,
      start: start,
    ),
    RepeatKind.yearly => SolarRecurrence.simple(
      SolarFrequency.yearly,
      until: until,
      start: start,
    ),
    RepeatKind.lunarMonthly => LunarRecurrence.monthly(
      day: lunarDay,
      until: until,
    ),
    RepeatKind.lunarYearly => LunarRecurrence.yearly(
      day: lunarDay,
      month: lunarMonth,
      isLeap: lunarLeap,
      includeLeap: includeLeap,
      until: until,
    ),
  };

  /// Dời ngày bắt đầu thì thứ và ngày âm đi theo.
  RepeatChoice movedTo(DateTime start, {required DateTime from}) {
    final lunar = solarToLunar(start);
    return copyWith(
      start: start,
      weekdays: {
        ...weekdays.difference({from.weekday}),
        start.weekday,
      },
      lunarDay: lunar.day,
      lunarMonth: lunar.month,
      lunarLeap: lunar.isLeap,
    );
  }

  RepeatChoice copyWith({
    RepeatKind? kind,
    DateTime? start,
    Set<int>? weekdays,
    int? lunarDay,
    int? lunarMonth,
    bool? lunarLeap,
    bool? includeLeap,
    DateTime? Function()? until,
    String? rrule,
  }) => RepeatChoice(
    kind: kind ?? this.kind,
    start: start ?? this.start,
    weekdays: weekdays ?? this.weekdays,
    lunarDay: lunarDay ?? this.lunarDay,
    lunarMonth: lunarMonth ?? this.lunarMonth,
    lunarLeap: lunarLeap ?? this.lunarLeap,
    includeLeap: includeLeap ?? this.includeLeap,
    until: until == null ? this.until : until(),
    rrule: rrule ?? this.rrule,
  );

  @override
  bool operator ==(Object other) =>
      other is RepeatChoice &&
      other.kind == kind &&
      other.start == start &&
      setEquals(other.weekdays, weekdays) &&
      other.lunarDay == lunarDay &&
      other.lunarMonth == lunarMonth &&
      other.lunarLeap == lunarLeap &&
      other.includeLeap == includeLeap &&
      other.until == until &&
      other.rrule == rrule;

  @override
  int get hashCode => Object.hash(
    kind,
    start,
    Object.hashAllUnordered(weekdays),
    lunarDay,
    lunarMonth,
    lunarLeap,
    includeLeap,
    until,
    rrule,
  );
}

/// Phần chọn lặp lại trên màn hình sự kiện.
class RepeatSection extends StatelessWidget {
  const RepeatSection({
    super.key,
    required this.value,
    required this.start,
    required this.onChanged,
    required this.onLunarPicked,
    this.title = '',
  });

  final RepeatChoice value;
  final DateTime start;

  /// Tên sự kiện đang nhập, để gợi ý lặp theo ngày âm cho giỗ.
  final String title;

  bool get _suggestsLunar =>
      (value.kind == RepeatKind.none || value.kind == RepeatKind.yearly) &&
      title.toLowerCase().contains('giỗ');
  final ValueChanged<RepeatChoice> onChanged;

  /// Người dùng tự chọn ngày âm, ngày bắt đầu phải dời theo.
  final ValueChanged<RepeatChoice> onLunarPicked;

  Future<void> _pickKind(BuildContext context) async {
    final kind = await showModalBottomSheet<RepeatKind>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              for (final kind in RepeatKind.values)
                if (kind != RepeatKind.custom || value.rrule != null)
                  ListTile(
                    title: Text(kind.label(L10n.of(context))),
                    selected: kind == value.kind,
                    trailing: kind == value.kind
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => Navigator.pop(context, kind),
                  ),
            ],
          ),
        ),
      ),
    );
    if (kind != null) onChanged(value.copyWith(kind: kind));
  }

  Future<void> _pickLunar(BuildContext context) async {
    final picked = await showDialog<RepeatChoice>(
      context: context,
      builder: (_) => _LunarDialog(value: value),
    );
    if (picked != null) onLunarPicked(picked);
  }

  Future<void> _pickUntil(BuildContext context) async {
    final picked = await pickDate(context, value.until ?? start);
    if (picked != null) onChanged(value.copyWith(until: () => dayOf(picked)));
  }

  String _lunarText(L10n l10n) {
    final day = l10n.lunarDayText(value.lunarDay);
    if (value.kind == RepeatKind.lunarMonthly) return l10n.lunarMonthlyOn(day);
    return l10n.lunarYearlyOn(
      day,
      l10n.lunarMonthText(
        LunarDate(
          value.lunarDay,
          value.lunarMonth,
          start.year,
          isLeap: value.lunarLeap,
        ),
      ),
    );
  }

  String? _shortMonthHint(L10n l10n) => switch (value.kind) {
    RepeatKind.monthly when start.day > 28 => l10n.shortMonthHint(start.day),
    RepeatKind.yearly when start.month == 2 && start.day == 29 =>
      l10n.leapDayHint,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final until = value.until;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(l10n.repeat),
          subtitle: Text(value.kind.label(l10n)),
          trailing: const Icon(Icons.repeat),
          onTap: () => _pickKind(context),
        ),
        if (_suggestsLunar)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card.filled(
              margin: EdgeInsets.zero,
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.lunarSuggestion(
                        '${value.lunarDay}/${value.lunarMonth}',
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => onChanged(
                          value.copyWith(kind: RepeatKind.lunarYearly),
                        ),
                        child: Text(l10n.useLunar),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_shortMonthHint(l10n) case final hint?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(hint, style: Theme.of(context).textTheme.bodyMedium),
          ),
        if (value.kind == RepeatKind.weekly)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 6,
              children: [
                for (final d in weekdaysFrom(
                  SettingsScope.of(context).weekStart,
                ))
                  FilterChip(
                    label: Text(l10n.weekdayShort('d$d')),
                    showCheckmark: false,
                    selected: value.weekdays.contains(d),
                    // Thứ của ngày bắt đầu luôn được chọn.
                    onSelected: (selected) {
                      if (d == start.weekday) return;
                      onChanged(
                        value.copyWith(
                          weekdays: selected
                              ? {...value.weekdays, d}
                              : value.weekdays.difference({d}),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        if (value.isLunar)
          ListTile(
            title: Text(l10n.lunarDateLabel),
            subtitle: Text(
              [
                _lunarText(l10n),
                if (value.lunarDay == 30) l10n.lunar30Hint,
              ].join('\n'),
            ),
            trailing: const Icon(Icons.edit),
            onTap: () => _pickLunar(context),
          ),
        if (value.kind == RepeatKind.lunarYearly)
          SwitchListTile(
            title: Text(l10n.includeLeap),
            value: value.includeLeap,
            onChanged: (include) =>
                onChanged(value.copyWith(includeLeap: include)),
          ),
        if (value.kind != RepeatKind.none && value.kind != RepeatKind.custom)
          ListTile(
            title: Text(l10n.repeatUntil),
            subtitle: Text(
              until == null ? l10n.repeatForever : l10n.shortDateText(until),
            ),
            trailing: until == null
                ? const Icon(Icons.edit_calendar)
                : IconButton(
                    tooltip: l10n.clearUntil,
                    icon: const Icon(Icons.close),
                    onPressed: () =>
                        onChanged(value.copyWith(until: () => null)),
                  ),
            onTap: () => _pickUntil(context),
          ),
      ],
    );
  }
}

class _LunarDialog extends StatefulWidget {
  const _LunarDialog({required this.value});

  final RepeatChoice value;

  @override
  State<_LunarDialog> createState() => _LunarDialogState();
}

class _LunarDialogState extends State<_LunarDialog> {
  late RepeatChoice _value = widget.value;

  Widget _dropdown(
    String label,
    int value,
    int count,
    String Function(int) text,
    ValueChanged<int> onChanged,
  ) => DropdownButtonFormField<int>(
    initialValue: value,
    isExpanded: true,
    menuMaxHeight: 360,
    decoration: InputDecoration(labelText: label),
    items: [
      for (var i = 1; i <= count; i++)
        DropdownMenuItem(value: i, child: Text(text(i))),
    ],
    onChanged: (v) => setState(() => onChanged(v!)),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      title: Text(l10n.lunarDateLabel),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dropdown(
            l10n.lunarDay,
            _value.lunarDay,
            30,
            l10n.lunarDayText,
            (d) => _value = _value.copyWith(lunarDay: d),
          ),
          if (_value.kind == RepeatKind.lunarYearly) ...[
            const SizedBox(height: 12),
            _dropdown(
              l10n.lunarMonth,
              _value.lunarMonth,
              12,
              (m) => l10n.lunarMonthName('m$m', m),
              (m) => _value = _value.copyWith(lunarMonth: m),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.leapMonth),
              value: _value.lunarLeap,
              onChanged: (leap) =>
                  setState(() => _value = _value.copyWith(lunarLeap: leap)),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _value),
          child: Text(l10n.done),
        ),
      ],
    );
  }
}
