import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../lunar/lunar_calendar.dart';
import 'day_text.dart';
import 'holidays.dart';

/// Ngày đầu tiên hiện trong lưới của tháng [month].
DateTime firstGridDay(DateTime month, int weekStart) {
  final first = DateTime.utc(month.year, month.month);
  return DateTime.utc(
    first.year,
    first.month,
    1 - (first.weekday - weekStart) % 7,
  );
}

/// Bảy thứ trong tuần theo số của [DateTime.weekday], bắt đầu từ [weekStart].
List<int> weekdaysFrom(int weekStart) => [
  for (var i = 0; i < 7; i++) (weekStart - 1 + i) % 7 + 1,
];

/// Hàng tên thứ, bắt đầu từ [weekStart] (1 là thứ Hai, 7 là Chủ Nhật).
class WeekdayHeader extends StatelessWidget {
  const WeekdayHeader({super.key, required this.weekStart});

  final int weekStart;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (final day in weekdaysFrom(weekStart))
          Expanded(
            child: Center(
              child: Text(
                l10n.weekdayShort('d$day'),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: day == DateTime.sunday
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Lưới sáu tuần của một tháng.
class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.month,
    required this.today,
    required this.selected,
    required this.onSelect,
    required this.hasItems,
    required this.weekStart,
  });

  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  /// Ngày có sự kiện hoặc công việc chưa xong.
  final bool Function(DateTime day) hasItems;
  final int weekStart;

  @override
  Widget build(BuildContext context) {
    final first = firstGridDay(month, weekStart);
    return Column(
      children: [
        for (var week = 0; week < 6; week++)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: _cell(
                      DateTime.utc(
                        first.year,
                        first.month,
                        first.day + week * 7 + i,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(DateTime date) {
    if (date.year < minSupportedYear || date.year > maxSupportedYear) {
      return const SizedBox.shrink();
    }
    return DayCell(
      key: ValueKey(date),
      date: date,
      inMonth: date.month == month.month,
      isToday: date == today,
      isSelected: date == selected,
      hasItems: hasItems(date),
      onTap: () => onSelect(date),
    );
  }
}

class DayCell extends StatelessWidget {
  const DayCell({
    super.key,
    required this.date,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.hasItems,
    required this.onTap,
  });

  final DateTime date;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final bool hasItems;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final lunar = solarToLunar(date);
    final holidays = holidaysOn(date);
    final isRed =
        date.weekday == DateTime.sunday || holidays.any((h) => h.isDayOff);
    final isLunarMark = lunar.day == 1 || lunar.day == 15;

    final Color solarColor;
    if (isToday) {
      solarColor = colors.onPrimary;
    } else if (isRed) {
      solarColor = colors.primary;
    } else {
      solarColor = colors.onSurface;
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: [
        l10n.cellLabel(l10n.solarText(date), l10n.lunarText(lunar)),
        for (final h in holidays) l10n.holiday(h.name),
        if (hasItems) l10n.hasItems,
      ].join('. '),
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(1.5),
        child: Material(
          color: isSelected ? colors.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Opacity(
              opacity: inMonth ? 1 : 0.4,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 28,
                      ),
                      alignment: Alignment.center,
                      decoration: isToday
                          ? ShapeDecoration(
                              color: colors.primary,
                              shape: const StadiumBorder(),
                            )
                          : null,
                      child: Text(
                        '${date.day}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: solarColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      l10n.lunarCellText(lunar),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: isLunarMark
                            ? colors.primary
                            : colors.onSurfaceVariant,
                        fontWeight: isLunarMark
                            ? FontWeight.w800
                            : FontWeight.w400,
                      ),
                    ),
                    // Luôn chừa chỗ cho hàng chấm để các ô thẳng hàng.
                    SizedBox(
                      height: 6,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          if (holidays.isNotEmpty) _Dot(colors.primary),
                          if (hasItems) _Dot(colors.tertiary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 6,
    height: 6,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}
