import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/age.dart';
import '../lunar/almanac.dart' show hoursOf;
import '../lunar/can_chi.dart';
import '../lunar/good_days.dart';
import '../lunar/lunar_calendar.dart';
import '../planner/event_form.dart';
import 'fortune_parts.dart';
import 'good_day_sheet.dart';
import 'person_field.dart';

enum _Who { anyone, person, choose }

/// Chọn việc và tháng, ra các ngày hợp; bấm vào thì thêm sự kiện ngày đó.
class GoodDaysView extends StatefulWidget {
  const GoodDaysView({
    super.key,
    required this.repository,
    required this.now,
    required this.today,
    required this.person,
    required this.onPersonChanged,
  });

  final PlannerRepository repository;
  final DateTime Function() now;
  final DateTime today;
  final Person? person;
  final ValueChanged<Person> onPersonChanged;

  @override
  State<GoodDaysView> createState() => _GoodDaysViewState();
}

class _GoodDaysViewState extends State<GoodDaysView>
    with AutomaticKeepAliveClientMixin {
  Occasion _occasion = Occasion.values.first;

  /// Mỗi lượt xem ba tháng; đây là số lượt tính từ tháng này.
  int _page = 0;

  /// Không xét tuổi, dù đã nhập ngày sinh ở thẻ Xem tuổi.
  bool _anyone = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _pickPerson(_Who who, Person? person) async {
    if (who == _Who.choose) {
      final picked = await showPersonDialog(
        context,
        person: person,
        today: widget.today,
      );
      if (picked == null || !mounted) return;
      widget.onPersonChanged(picked);
    }
    setState(() => _anyone = who == _Who.anyone);
  }

  Future<void> _add(DateTime day, [int? hour]) async {
    await openEventForm(
      context,
      repository: widget.repository,
      day: day,
      now: widget.now,
      start: hour == null ? null : DateTime(day.year, day.month, day.day, hour),
      titlePrefix: L10n.of(context).occasion(_occasion.name),
    );
  }

  Future<void> _open(DateTime day, Person? person) async {
    final choice = await showGoodDay(
      context,
      day: day,
      occasion: _occasion,
      person: person,
    );
    if (choice != null && mounted) await _add(day, choice.hour);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final body = Theme.of(context).textTheme.bodyMedium!
        .copyWith(color: style.text, letterSpacing: 0, height: 1.4);
    final saved = widget.person;
    final person = _anyone ? null : saved;
    final first = DateTime.utc(
      widget.today.year,
      widget.today.month + _page * 3,
    );
    final last = DateTime.utc(first.year, first.month + 3, 0);
    final days = goodDays(
      _occasion,
      _page == 0 ? widget.today : first,
      last,
      chi: person?.chi,
    );
    final isLast =
        DateTime.utc(last.year, last.month + 4, 0).year > maxSupportedYear;

    Widget arrow(IconData icon, String name, VoidCallback? onPressed) =>
        IconButton(
          tooltip: name,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 48),
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: onPressed,
          icon: Icon(icon),
        );

    return FortuneList(
      children: [
        PillRow(
          children: [
            for (final occasion in Occasion.values)
              ChoicePill(
                name: l10n.occasion(occasion.name),
                selected: occasion == _occasion,
                onTap: () => setState(() => _occasion = occasion),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                flex: 6,
                child: LookPanel(
                  radius: 13,
                  child: Row(
                    children: [
                      arrow(
                        Icons.chevron_left,
                        l10n.previousMonth,
                        _page == 0 ? null : () => setState(() => _page--),
                      ),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            l10n.monthRange(
                              first.year == last.year
                                  ? '${first.month}'
                                  : l10n.monthShort(
                                      '${first.year}',
                                      first.month,
                                    ),
                              l10n.monthShort('${last.year}', last.month),
                            ),
                            style: body.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      arrow(
                        Icons.chevron_right,
                        l10n.nextMonth,
                        isLast ? null : () => setState(() => _page++),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: PopupMenuButton<_Who>(
                  tooltip: l10n.chooseBirthDate,
                  onSelected: (who) => _pickPerson(who, saved),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: _Who.anyone, child: Text(l10n.anyone)),
                    if (saved != null)
                      PopupMenuItem(
                        value: _Who.person,
                        child: Text(l10n.canChiText(saved.canChi)),
                      ),
                    PopupMenuItem(
                      value: _Who.choose,
                      child: Text(l10n.chooseBirthDate),
                    ),
                  ],
                  child: FieldBox(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            person == null
                                ? l10n.anyone
                                : l10n.canChiText(person.canChi),
                            style: body.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Icon(Icons.expand_more, color: style.muted),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.goodDayCount(
                  days.length,
                  l10n.occasion(_occasion.name).toLowerCase(),
                ),
                style: body.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              Text(
                [
                  if (days.isEmpty) l10n.goodDaysNone,
                  l10n.goodDaysRule,
                  if (person != null)
                    l10n.goodDaysClash(
                      l10n.chi(
                        Chi.values
                            .firstWhere((c) => isXung(c, person.chi))
                            .name,
                      ),
                      l10n.chi(person.chi.name),
                    ),
                ].join(' '),
                style: body.copyWith(color: style.muted),
              ),
            ],
          ),
        ),
        for (final day in days)
          _DayCard(
            key: ValueKey(day),
            day: day,
            person: person,
            onTap: () => _open(day, person),
          ),
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    super.key,
    required this.day,
    required this.person,
    required this.onTap,
  });

  final DateTime day;
  final Person? person;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final body = Theme.of(context).textTheme.bodyMedium!
        .copyWith(color: style.text, letterSpacing: 0, height: 1.4);
    // Trong thẻ chỉ ghi giờ làm việc; đủ giờ thì nằm trong bảng chi tiết.
    final hours = [
      for (final hour in dayHours(day, chi: person?.chi))
        if (hoursOf(hour).$1 >= 7 && hoursOf(hour).$1 <= 15)
          l10n.hourText(hoursOf(hour).$1),
    ];
    return LookCard(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              _DateBadge(day),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: l10n.lunarSuffixText(day),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: style.lunarMark,
                        ),
                      ),
                      const TextSpan(text: ' '),
                      TextSpan(
                        text: l10n.dayName(l10n.canChiText(canChiOfDay(day))),
                      ),
                      TextSpan(
                        text:
                            '\n${hours.isEmpty ? l10n.noGoodHour : l10n.goodHours(hours.join(', '))}',
                        style: TextStyle(color: style.muted),
                      ),
                    ],
                  ),
                  style: body,
                ),
              ),
              Icon(Icons.chevron_right, color: style.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thứ và số ngày, mỗi giao diện một kiểu ô.
class _DateBadge extends StatelessWidget {
  const _DateBadge(this.day);

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final corner = BorderRadius.circular(12);
    final (decoration, small, large) = switch (style.look) {
      Look.bloc => (
        BoxDecoration(color: BlocPaper.redColor, borderRadius: corner),
        BlocPaper.cream,
        BlocPaper.cream,
      ),
      Look.clean => (
        BoxDecoration(
          border: Border(right: BorderSide(color: style.line)),
        ),
        style.accent,
        style.text,
      ),
      Look.moon => (
        BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: nightSky(Theme.of(context).brightness),
          ),
          borderRadius: corner,
        ),
        style.accent,
        style.accent,
      ),
      Look.glass => (
        BoxDecoration(
          color: style.card,
          border: Border.all(color: style.shine),
          borderRadius: corner,
        ),
        style.text,
        style.text,
      ),
    };
    return Container(
      width: 54,
      height: 58,
      padding: const EdgeInsets.all(4),
      decoration: decoration,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.weekdayShort('d${day.weekday}'),
              style: text.labelMedium?.copyWith(color: small),
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${day.day}'),
                  // Phông số của lịch bloc không có dấu gạch.
                  const TextSpan(
                    text: '/',
                    style: TextStyle(fontFamily: 'BeVietnamPro'),
                  ),
                  TextSpan(text: '${day.month}'),
                ],
              ),
              style: style.look == Look.bloc
                  ? BlocPaper.digits(22, large)
                  : text.titleLarge?.copyWith(
                      fontSize: 20,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: large,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
