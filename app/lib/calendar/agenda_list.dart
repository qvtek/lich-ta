import 'package:material_ui/material_ui.dart';

import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../lunar/lunar_calendar.dart';
import '../planner/day_agenda.dart';
import '../planner/planner_items.dart';
import 'day_text.dart';
import 'holidays.dart';

/// Các ngày có việc hoặc ngày lễ, tính từ [first] trở đi.
class AgendaList extends StatefulWidget {
  const AgendaList({
    super.key,
    required this.repository,
    required this.first,
    required this.now,
    required this.onSaved,
  });

  /// Số ngày hiện ra mỗi lần, bấm "Xem thêm" thì nối tiếp.
  static const chunk = 90;

  final PlannerRepository repository;
  final DateTime first;
  final DateTime Function() now;
  final ValueChanged<DateTime> onSaved;

  @override
  State<AgendaList> createState() => _AgendaListState();
}

class _AgendaListState extends State<AgendaList> {
  int _length = AgendaList.chunk;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final first = widget.first;
    final end = DateTime.utc(maxSupportedYear, 12, 31);
    var last = addDays(first, _length - 1);
    if (last.isAfter(end)) last = end;
    return PlannerItemsBuilder(
      repository: widget.repository,
      first: first,
      last: last,
      builder: (context, items) {
        final days = [
          for (var d = first; !d.isAfter(last); d = addDays(d, 1))
            // Ngày đầu luôn hiện, để biết danh sách bắt đầu từ đâu.
            if (d == first || items.hasItemsOn(d) || holidaysOn(d).isNotEmpty)
              d,
        ];
        return ListView.builder(
          // Chừa chỗ dưới cùng cho nút thêm.
          padding: const EdgeInsets.fromLTRB(0, 4, 0, 88),
          itemCount: days.length + 1,
          itemBuilder: (context, i) {
            if (i < days.length) return _day(context, days[i], items);
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(l10n.listUntil(l10n.shortDateText(last))),
                  if (last.isBefore(end))
                    TextButton(
                      onPressed: () =>
                          setState(() => _length += AgendaList.chunk),
                      child: Text(l10n.showMore),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _day(BuildContext context, DateTime day, PlannerItems items) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final muted = text.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
    final holidays = holidaysOn(day);
    return Column(
      key: ValueKey(day),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l10n.shortDateText(day),
                style: text.titleSmall?.copyWith(
                  color: day == dayOf(widget.now()) ? colors.primary : null,
                ),
              ),
              Text(l10n.lunarShortText(day), style: muted),
            ],
          ),
        ),
        for (final h in holidays)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              l10n.holiday(h.name),
              style: text.bodyMedium?.copyWith(color: colors.primary),
            ),
          ),
        if (!items.hasItemsOn(day) && holidays.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(l10n.nothingOnDay, style: muted),
          ),
        DayItems(
          repository: widget.repository,
          items: items,
          day: day,
          now: widget.now,
          onSaved: widget.onSaved,
        ),
      ],
    );
  }
}
