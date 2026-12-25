import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/occurrence.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../planner/planner_items.dart';
import 'day_text.dart';
import 'time_layout.dart';

/// Bề ngang cột ghi giờ.
const timeGutter = 44.0;

const _hourHeight = 52.0;

/// Việc người dùng làm được trên lưới giờ.
class TimeGridActions {
  const TimeGridActions({
    required this.onEvent,
    required this.onTask,
    required this.onToggleTask,
    required this.onSlot,
  });

  final void Function(Occurrence occurrence, DateTime day) onEvent;
  final ValueChanged<Task> onTask;
  final ValueChanged<Task> onToggleTask;

  /// Bấm vào chỗ trống, theo giờ của máy.
  final ValueChanged<DateTime> onSlot;
}

/// Nhớ chỗ đang cuộn để vuốt sang ngày khác vẫn thấy cùng khung giờ.
class TimeGridScroll {
  TimeGridScroll(DateTime now)
    : offset = (now.hour - 2).clamp(0, 24) * _hourHeight;

  double offset;
}

/// Lưới 24 giờ cho một hoặc nhiều ngày, kèm hàng cả ngày ở trên.
class TimeGrid extends StatefulWidget {
  const TimeGrid({
    super.key,
    required this.days,
    required this.items,
    required this.today,
    required this.now,
    required this.scroll,
    required this.actions,
  });

  final List<DateTime> days;
  final PlannerItems items;
  final DateTime today;
  final DateTime Function() now;
  final TimeGridScroll scroll;
  final TimeGridActions actions;

  @override
  State<TimeGrid> createState() => _TimeGridState();
}

class _TimeGridState extends State<TimeGrid> {
  late final ScrollController _controller = ScrollController(
    initialScrollOffset: widget.scroll.offset,
  )..addListener(() => widget.scroll.offset = _controller.offset);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Dài từ một ngày trở lên thì để ở hàng cả ngày cho gọn.
  static bool _isLong(Occurrence o) =>
      o.allDay || o.endAt.difference(o.startAt).inHours >= 24;

  bool get _single => widget.days.length == 1;

  Widget _event(BuildContext context, Occurrence o, DateTime day) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    final time = _isLong(o)
        ? l10n.allDay
        : l10n.timeRange(
            l10n.timeText(o.startAt.toLocal()),
            l10n.timeText(o.endAt.toLocal()),
          );
    return _Block(
      key: ValueKey((o.event.id, o.originalDay, day)),
      title: o.title,
      detail: _single && !_isLong(o)
          ? [time, if (o.location.isNotEmpty) o.location].join(' · ')
          : null,
      label: '${o.title}, $time',
      color: colors.tertiaryContainer,
      onColor: colors.onTertiaryContainer,
      onTap: () => widget.actions.onEvent(o, day),
    );
  }

  Widget _task(BuildContext context, Task t) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    final done = t.doneAt != null;
    return _Block(
      key: ValueKey(t.id),
      title: t.title,
      label: [
        l10n.task,
        t.title,
        if (!t.dueAllDay) l10n.timeText(t.dueAt!.toLocal()),
      ].join(', '),
      color: colors.surfaceContainerHighest,
      onColor: done ? colors.onSurfaceVariant : colors.onSurface,
      done: done,
      // Cột tuần quá hẹp, dành hết chỗ cho tên.
      onToggle: _single ? () => widget.actions.onToggleTask(t) : null,
      onTap: () => widget.actions.onTask(t),
    );
  }

  Widget _allDay(BuildContext context) {
    final columns = [
      for (final day in widget.days)
        [
          for (final o in widget.items.eventsOn(day))
            if (_isLong(o)) _event(context, o, day),
          for (final t in widget.items.tasksOn(day))
            if (t.dueAllDay) _task(context, t),
        ],
    ];
    if (columns.every((c) => c.isEmpty)) return const SizedBox.shrink();
    return ConstrainedBox(
      // Hở nửa mục cuối để thấy là còn cuộn được.
      constraints: const BoxConstraints(maxHeight: 92),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(left: timeGutter, bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final column in columns)
              Expanded(
                child: Column(
                  children: [
                    for (final block in column)
                      Container(
                        height: 26,
                        width: double.infinity,
                        padding: const EdgeInsets.all(1),
                        child: block,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _column(BuildContext context, DateTime day) {
    final spans = <({int start, int end})>[];
    final blocks = <Widget>[];
    for (final o in widget.items.eventsOn(day)) {
      if (_isLong(o)) continue;
      spans.add(minutesOn(day, o.startAt, o.endAt));
      blocks.add(_event(context, o, day));
    }
    for (final t in widget.items.tasksOn(day)) {
      if (t.dueAllDay) continue;
      spans.add(minutesOn(day, t.dueAt!, t.dueAt!));
      blocks.add(_task(context, t));
    }
    final lanes = layoutLanes(spans);
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned.fill(
            // Người dùng trình đọc màn hình đã có nút Thêm.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (tap) => widget.actions.onSlot(
                DateTime(
                  day.year,
                  day.month,
                  day.day,
                  (tap.localPosition.dy ~/ _hourHeight).clamp(0, 23),
                ),
              ),
            ),
          ),
          for (final (i, block) in blocks.indexed)
            Positioned(
              top: spans[i].start / 60 * _hourHeight,
              height: (spans[i].end - spans[i].start) / 60 * _hourHeight,
              left: box.maxWidth * lanes[i].lane / lanes[i].lanes,
              width: box.maxWidth / lanes[i].lanes,
              child: Padding(padding: const EdgeInsets.all(1), child: block),
            ),
          if (day == widget.today) _NowLine(now: widget.now),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final line = BorderSide(color: theme.colorScheme.outlineVariant);
    // Khối có chiều cao theo giờ nên chữ không phóng to vô hạn được.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Column(
        children: [
          _allDay(context),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              controller: _controller,
              // Chừa chỗ dưới cùng cho nút thêm.
              padding: EdgeInsets.only(bottom: bottomGap(context)),
              child: SizedBox(
                height: _hourHeight * 24,
                child: Stack(
                  children: [
                    for (var hour = 1; hour < 24; hour++) ...[
                      Positioned(
                        top: hour * _hourHeight,
                        left: timeGutter,
                        right: 0,
                        child: Container(
                          decoration: BoxDecoration(border: Border(top: line)),
                        ),
                      ),
                      Positioned(
                        top: hour * _hourHeight - 10,
                        height: 20,
                        width: timeGutter - 6,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            l10n.timeText(DateTime(2000, 1, 1, hour)),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                    Positioned.fill(
                      left: timeGutter,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final day in widget.days)
                            Expanded(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border(left: line),
                                ),
                                child: _column(context, day),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({
    super.key,
    required this.title,
    required this.label,
    required this.color,
    required this.onColor,
    required this.onTap,
    this.detail,
    this.done,
    this.onToggle,
  });

  final String title;
  final String? detail;
  final String label;
  final Color color;
  final Color onColor;
  final VoidCallback onTap;

  /// Công việc đã xong chưa; null nếu là sự kiện.
  final bool? done;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: onColor,
      height: 1.2,
      decoration: done ?? false ? TextDecoration.lineThrough : null,
    );
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onToggle != null)
            Semantics(
              checked: done,
              label: title,
              child: InkWell(
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    done! ? Icons.check_circle : Icons.circle_outlined,
                    size: 18,
                    color: onColor,
                  ),
                ),
              ),
            ),
          Expanded(
            child: Semantics(
              button: true,
              label: label,
              excludeSemantics: true,
              onTap: onTap,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 3,
                  ),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final line = MediaQuery.textScalerOf(context)
                          .scale(style!.fontSize! * style.height!);
                      // Chỉ hiện dòng nào đủ chỗ, không cắt ngang chữ.
                      final lines = max(1, box.maxHeight ~/ line);
                      return Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (detail != null && lines > 1)
                              TextSpan(text: '\n$detail'),
                          ],
                        ),
                        style: style,
                        maxLines: lines,
                        softWrap: lines > 1,
                        overflow: TextOverflow.clip,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Vạch báo giờ hiện tại, tự nhích mỗi phút.
class _NowLine extends StatefulWidget {
  const _NowLine({required this.now});

  final DateTime Function() now;

  @override
  State<_NowLine> createState() => _NowLineState();
}

class _NowLineState extends State<_NowLine> {
  late final Timer _timer = Timer.periodic(
    const Duration(minutes: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now();
    return Positioned(
      top: (now.hour + now.minute / 60) * _hourHeight - 1,
      left: 0,
      right: 0,
      height: 2,
      child: IgnorePointer(
        child: ColoredBox(color: LookStyle.of(context).sunday),
      ),
    );
  }
}
