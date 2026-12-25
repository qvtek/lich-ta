import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../lunar/lunar_calendar.dart';
import '../planner/planner_items.dart';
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
    final style = LookStyle.of(context);
    return Row(
      children: [
        for (final day in weekdaysFrom(weekStart))
          Expanded(
            child: Center(
              child: Text(
                l10n.weekdayShort('d$day'),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: day == DateTime.sunday ? style.sunday : style.muted,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Lưới các tuần của một tháng.
class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.month,
    required this.today,
    required this.selected,
    required this.onSelect,
    required this.items,
    required this.weekStart,
  });

  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  final PlannerItems items;
  final int weekStart;

  @override
  Widget build(BuildContext context) {
    final first = firstGridDay(month, weekStart);
    final last = DateTime.utc(month.year, month.month + 1, 0);
    final weeks = last.difference(first).inDays ~/ 7 + 1;
    final style = LookStyle.of(context);
    return Column(
      children: [
        for (var week = 0; week < weeks; week++)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: _cell(
                      style,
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

  Widget _cell(LookStyle style, DateTime date) {
    if (date.year < minSupportedYear || date.year > maxSupportedYear) {
      return const SizedBox.shrink();
    }
    return DayCell(
      key: ValueKey(date),
      date: date,
      inMonth: date.month == month.month,
      isToday: date == today,
      isSelected: date == selected,
      marks: dayMarks(items, date, style),
      onTap: () => onSelect(date),
    );
  }
}

/// Một mục trong ô ngày: tên và màu theo loại.
typedef DayMark = ({String title, Color color});

/// Sự kiện và công việc chưa xong của ngày [day].
List<DayMark> dayMarks(PlannerItems items, DateTime day, LookStyle style) => [
  for (final e in items.eventsOn(day))
    (title: e.title, color: eventColor(e.event, style)),
  for (final t in items.tasksOn(day))
    if (t.doneAt == null) (title: t.title, color: taskColor),
];

/// Công việc dùng chung một màu xám trong mọi giao diện.
const taskColor = Color(0xFF7C828C);

/// Sự kiện lặp theo ngày âm, như giỗ hay rằm, có màu riêng.
Color eventColor(Event event, LookStyle style) =>
    event.recurrenceType == RecurrenceType.lunar ? style.memorial : style.event;

class DayCell extends StatelessWidget {
  const DayCell({
    super.key,
    required this.date,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
    this.marks = const [],
  });

  final DateTime date;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final List<DayMark> marks;
  final VoidCallback onTap;

  /// Chiều cao một dòng tên sự kiện, kể cả khe hở.
  static const _chipHeight = 16.0;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final lunar = solarToLunar(date);
    final holidays = holidaysOn(date);
    final isRed =
        date.weekday == DateTime.sunday || holidays.any((h) => h.isDayOff);
    final isLunarMark = lunar.day == 1 || lunar.day == 15;
    final all = [
      for (final h in holidays)
        (title: l10n.holiday(h.name), color: style.holiday),
      ...marks,
    ];

    // Đêm trăng và kính tô cả ô đang chọn; lịch bloc và gọn rõ tô số hôm nay.
    final fillsCell = style.look == Look.moon || style.isGlass;
    final filled = fillsCell && isSelected;
    final pill = !fillsCell && isToday;
    final Color cell;
    if (filled) {
      cell = style.tab;
    } else if (isSelected && !isToday) {
      cell = style.text.withValues(alpha: 0.1);
    } else {
      cell = Colors.transparent;
    }
    final Color solarColor;
    if (pill) {
      solarColor = style.onButton;
    } else if (filled) {
      solarColor = style.onTab;
    } else {
      solarColor = isRed ? style.sunday : style.text;
    }
    final Color lunarColor;
    if (filled) {
      lunarColor = style.onTab.withValues(alpha: isLunarMark ? 1 : 0.8);
    } else {
      lunarColor = isLunarMark ? style.lunarMark : style.muted;
    }

    final numbers = [
      Container(
        constraints: const BoxConstraints(minWidth: 30, minHeight: 25),
        alignment: Alignment.center,
        decoration: pill
            ? ShapeDecoration(
                color: style.button,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    style.look == Look.bloc ? 9 : 13,
                  ),
                ),
              )
            : null,
        child: Text(
          '${date.day}',
          style: text.titleMedium?.copyWith(
            color: solarColor,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            height: 1.3,
          ),
        ),
      ),
      Text(
        l10n.lunarCellText(lunar),
        style: text.labelSmall?.copyWith(
          color: lunarColor,
          letterSpacing: 0,
          height: 1.3,
          fontWeight: isLunarMark ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    ];

    return Semantics(
      button: true,
      selected: isSelected,
      label: [
        l10n.cellLabel(l10n.solarText(date), l10n.lunarText(lunar)),
        for (final h in holidays) l10n.holiday(h.name),
        if (marks.isNotEmpty) l10n.hasItems,
      ].join('. '),
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(style.look == Look.clean ? 1 : 1.5),
        child: Material(
          color: cell,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              style.look == Look.clean ? 8 : 14,
            ),
            side: fillsCell && isToday && !isSelected
                ? BorderSide(color: style.accent, width: 1.5)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Opacity(
              opacity: inMonth ? 1 : 0.4,
              child: LayoutBuilder(
                builder: (context, box) {
                  final head = MediaQuery.textScalerOf(context).scale(40) + 2;
                  final room = style.look == Look.clean
                      ? (box.maxHeight - head) ~/ _chipHeight
                      : 0;
                  if (room < 1) return _withDots(numbers, all);
                  return _withNames(context, numbers, all, room);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _withDots(List<Widget> numbers, List<DayMark> all) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...numbers,
        // Luôn chừa chỗ cho hàng chấm để các ô thẳng hàng.
        SizedBox(
          height: 8,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              // Mỗi loại một chấm là đủ biết.
              for (final color in {for (final m in all) m.color}) _Dot(color),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _withNames(
    BuildContext context,
    List<Widget> numbers,
    List<DayMark> all,
    int room,
  ) {
    final shown = all.length > room ? room - 1 : all.length;
    return Column(
      children: [
        for (final line in numbers) UnconstrainedBox(child: line),
        for (final mark in all.take(shown)) _Chip(mark.title, mark.color),
        if (all.length > shown)
          SizedBox(
            height: _chipHeight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                L10n.of(context).moreCount(all.length - shown),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: LookStyle.of(context).muted,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Tên sự kiện thu gọn trong ô ngày.
class _Chip extends StatelessWidget {
  const _Chip(this.title, this.color);

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    height: DayCell._chipHeight - 2,
    width: double.infinity,
    margin: const EdgeInsets.only(top: 2),
    padding: const EdgeInsets.symmetric(horizontal: 3),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(4),
    ),
    // Ô hẹp và cao cố định nên chữ không theo cỡ chữ của máy.
    child: Text(
      title,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
      style: const TextStyle(
        fontSize: 9.5,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
    ),
  );
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 5,
    height: 5,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}
