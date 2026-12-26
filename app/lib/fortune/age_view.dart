import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/age.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';
import 'compass.dart';
import 'explain.dart';
import 'fortune_parts.dart';
import 'person_field.dart';

/// Xem tuổi: can chi, mệnh, tuổi hợp, hướng nhà và vận hạn trong năm.
class AgeView extends StatelessWidget {
  const AgeView({
    super.key,
    required this.person,
    required this.onChanged,
    required this.today,
  });

  final Person? person;
  final ValueChanged<Person> onChanged;
  final DateTime today;

  /// Năm âm lịch đang ở.
  int get lunarYear => solarToLunar(today).year;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final person = this.person;
    return FortuneList(
      children: [
        FamilyRow(person: person, onChanged: onChanged),
        PersonField(person: person, today: today, onChanged: onChanged),
        if (person == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Text(l10n.fortuneEmpty),
          )
        else ...[
          _AgeHero(person: person),
          _ages(context, person.chi),
          _colors(context, person.element),
          _house(context, person.cung),
          if (person.ageIn(lunarYear) >= 10) _year(context, person),
          if (person.ageIn(lunarYear) >= 18)
            TitledCard(
              title: l10n.nextYears,
              child: _YearTable(person: person, from: lunarYear),
            ),
        ],
      ],
    );
  }

  Widget _ages(BuildContext context, Chi chi) {
    final l10n = L10n.of(context);
    Widget names(List<(Chi, String?)> list, Color color) => Wrap(
      spacing: 11,
      runSpacing: 2,
      children: [
        for (final (other, note) in list)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              ZodiacIcon(other, size: 23, color: color),
              Flexible(
                child: Text.rich(
                  strong(context, l10n.chi(other.name), note: note),
                ),
              ),
            ],
          ),
      ],
    );
    List<(Chi, String?)> where(bool Function(Chi, Chi) test, [String? note]) =>
        [
          for (final other in Chi.values)
            if (test(chi, other)) (other, note),
        ];
    return FactCard(
      title: l10n.goodAges,
      rows: [
        (
          label: l10n.good,
          child: names([
            ...where(isTamHop),
            ...where(isLucHop),
          ], goodColor(context)),
          onTap: null,
        ),
        (
          label: l10n.bad,
          child: names([
            ...where(isXung, l10n.clash),
            ...where(isLucHai, l10n.harm),
          ], badColor(context)),
          onTap: null,
        ),
      ],
    );
  }

  Widget _colors(BuildContext context, NguHanh element) {
    final l10n = L10n.of(context);
    Fact row(String label, NguHanh of) => (
      label: label,
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          for (final color in _colorsOf(of))
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: color.value,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: LookStyle.of(context).muted.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                Flexible(child: Text(l10n.colorName(color.name))),
              ],
            ),
        ],
      ),
      onTap: null,
    );
    return FactCard(
      title: l10n.elementColors(l10n.element(element.name)),
      rows: [
        row(l10n.colorsGood, motherOf(element)),
        row(l10n.colorsSame, element),
        row(l10n.colorsBad, foeOf(element)),
      ],
    );
  }

  Widget _house(BuildContext context, Cung cung) {
    final l10n = L10n.of(context);
    final body = Theme.of(context).textTheme.bodyMedium!.copyWith(
      color: LookStyle.of(context).text,
      letterSpacing: 0,
      height: 1.4,
    );
    String names(List<Direction> list) =>
        [for (final d in list) l10n.direction(d.name)].join(', ');
    Widget part(String label, Color color, List<Direction> list) => Text.rich(
      TextSpan(
        children: [
          strong(context, label, color: color),
          TextSpan(text: '\n${names(list)}'),
        ],
      ),
      style: body,
    );
    return TitledCard(
      title: l10n.houseDirection,
      child: Column(
        children: [
          Row(
            spacing: 14,
            children: [
              ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 136,
                  child: CustomPaint(
                    painter: CompassPainter(
                      cung: cung,
                      name: l10n.cung(cung.name),
                      labels: {
                        for (final d in Direction.values)
                          d: l10n.directionShort(d.name),
                      },
                      good: goodColor(context),
                      bad: badColor(context),
                      text: body.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    part(
                      l10n.goodDirections,
                      goodColor(context),
                      goodDirectionsOf(cung),
                    ),
                    part(
                      l10n.badDirections,
                      badColor(context),
                      badDirectionsOf(cung),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FactRow(
            fact(
              l10n.cungLabel,
              strong(
                context,
                l10n.cung(cung.name),
                note: cung.isEast ? l10n.eastGroup : l10n.westGroup,
              ),
              onTap: () => explainCung(context, cung),
            ),
          ),
        ],
      ),
    );
  }

  Widget _year(BuildContext context, Person person) {
    final l10n = L10n.of(context);
    final age = person.ageIn(lunarYear);
    final year = canChiOfYear(lunarYear);
    InlineSpan result(bool affected, String note) => affected
        ? strong(context, l10n.affected, note: note, color: badColor(context))
        : strong(context, l10n.notAffected, color: goodColor(context));
    return FactCard(
      title: l10n.yearFortune(l10n.canChiText(year), '$lunarYear', age),
      rows: [
        // Chuyện cưới hỏi, làm nhà: chỉ ghi khi đã lớn.
        if (age >= 18) ...[
          fact(
            l10n.kimLau,
            result(isKimLau(age), l10n.kimLauNote),
            onTap: () => explainKimLau(context, person, lunarYear),
          ),
          fact(
            l10n.hoangOc,
            result(!hoangOcOf(age).isGood, l10n.hoangOcNote),
            onTap: () => explainHoangOc(context, person, lunarYear),
          ),
        ],
        fact(
          l10n.tamTai,
          result(isTamTai(person.chi, year.$2), l10n.tamTaiNote),
          onTap: () => explainTamTai(context, person, lunarYear),
        ),
        fact(
          l10n.yearStarLabel,
          strong(
            context,
            l10n.yearStar(yearStarOf(age, male: person.male).name),
          ),
          onTap: () => explainStar(context, person, lunarYear),
        ),
      ],
    );
  }
}

/// Kim Lâu, Hoang Ốc, Tam Tai của năm nay và bốn năm sau.
class _YearTable extends StatelessWidget {
  const _YearTable({required this.person, required this.from});

  final Person person;
  final int from;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final body = Theme.of(context).textTheme.bodyMedium!
        .copyWith(fontSize: 13, color: style.text, letterSpacing: 0);
    final muted = body.copyWith(color: style.muted);
    Widget cell(Widget child) =>
        Padding(padding: const EdgeInsets.fromLTRB(0, 5, 2, 5), child: child);
    Widget mark(bool affected) => cell(
      Text(
        affected ? l10n.affected : l10n.short,
        style: body.copyWith(
          fontWeight: FontWeight.w600,
          color: affected ? badColor(context) : goodColor(context),
        ),
      ),
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(1.8),
          2: FlexColumnWidth(1.12),
          3: FlexColumnWidth(0.88),
        },
        children: [
          TableRow(
            children: [
              const SizedBox.shrink(),
              for (final name in [l10n.kimLau, l10n.hoangOc, l10n.tamTai])
                cell(Text(name, style: muted)),
            ],
          ),
          for (var year = from; year < from + 5; year++)
            TableRow(
              children: [
                cell(
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$year ',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(
                          text: l10n.canChiText(canChiOfYear(year)),
                          style: muted,
                        ),
                      ],
                    ),
                    style: body,
                  ),
                ),
                mark(isKimLau(person.ageIn(year))),
                mark(!hoangOcOf(person.ageIn(year)).isGood),
                mark(isTamTai(person.chi, canChiOfYear(year).$2)),
              ],
            ),
        ],
      ),
    );
  }
}

typedef _NamedColor = ({String name, Color value});

const _NamedColor _white = (name: 'white', value: Color(0xFFFFFFFF));
const _NamedColor _silver = (name: 'silver', value: Color(0xFFB4BAC2));
const _NamedColor _green = (name: 'green', value: Color(0xFF3C8E4B));
const _NamedColor _black = (name: 'black', value: Color(0xFF1B1B1E));
const _NamedColor _blue = (name: 'blue', value: Color(0xFF2B6FC4));
const _NamedColor _red = (name: 'red', value: Color(0xFFD0342C));
const _NamedColor _orange = (name: 'orange', value: Color(0xFFE8812F));
const _NamedColor _purple = (name: 'purple', value: Color(0xFF8A4FB0));
const _NamedColor _yellow = (name: 'yellow', value: Color(0xFFE5B52E));
const _NamedColor _brown = (name: 'brown', value: Color(0xFF8A5A35));

/// Màu của từng hành.
List<_NamedColor> _colorsOf(NguHanh element) => switch (element) {
  NguHanh.kim => const [_white, _silver],
  NguHanh.thuy => const [_black, _blue],
  NguHanh.moc => const [_green],
  NguHanh.hoa => const [_red, _orange, _purple],
  NguHanh.tho => const [_yellow, _brown],
};

/// Mảng đầu trang, mỗi giao diện một dáng như màn hình lịch.
class _AgeHero extends StatelessWidget {
  const _AgeHero({required this.person});

  final Person person;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final name = l10n.canChiText(person.canChi);
    final element = l10n.element(person.element.name);
    final napAm = l10n.napAm(person.napAm.name);
    final meaning = l10n.napAmMeaning(person.napAm.name);
    final body = text.bodyMedium!.copyWith(
      color: style.text,
      letterSpacing: 0,
      height: 1.4,
    );
    final muted = body.copyWith(color: style.muted);
    final title = Text(
      name,
      style: text.titleLarge?.copyWith(
        fontSize: 23,
        fontWeight: FontWeight.w700,
        color: style.isGlass ? style.text : style.accent,
      ),
    );
    final lunarText = l10n.lunarBirth(
      l10n.lunarSuffixText(person.birth),
      '${person.lunarYear}',
    );
    final menh = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${l10n.elementOf(element)}  ',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          TextSpan(
            text: lunarText,
            style: TextStyle(color: style.muted),
          ),
        ],
      ),
      style: body,
    );
    final detail = Text('$napAm, $meaning', style: muted);
    Widget facts(List<Widget> children) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );

    if (style.look == Look.bloc) {
      final small = text.labelMedium!.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: BlocPaper.cream,
      );
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: BlocPaper(
          height: 140,
          red: [
            ZodiacIcon(person.chi, size: 60, color: BlocPaper.cream),
            Text(name.toUpperCase(), style: small),
            Text(
              lunarText,
              style: text.bodySmall?.copyWith(color: BlocPaper.cream),
            ),
          ],
          paper: [
            Text(
              l10n.elementHeading.toUpperCase(),
              style: small.copyWith(color: BlocPaper.brown),
            ),
            Text(
              element,
              style: text.headlineLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: BlocPaper.redColor,
                height: 1.25,
              ),
            ),
            Text(
              napAm,
              style: body.copyWith(
                fontWeight: FontWeight.w600,
                color: BlocPaper.ink,
              ),
            ),
            Text(
              meaning,
              style: text.bodySmall?.copyWith(color: BlocPaper.faint),
            ),
          ],
        ),
      );
    }
    if (style.look == Look.clean) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
        child: Column(
          children: [
            Row(
              spacing: 16,
              children: [
                ZodiacIcon(person.chi, size: 70),
                facts([title, menh, detail]),
              ],
            ),
            Divider(color: style.line, height: 20),
          ],
        ),
      );
    }
    return HighlightPanel(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          spacing: 16,
          children: [
            Container(
              width: 84,
              height: 84,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: style.isGlass ? style.card : _moon,
                border: style.isGlass ? Border.all(color: style.shine) : null,
              ),
              child: ZodiacIcon(
                person.chi,
                size: 46,
                color: style.isGlass ? null : _onMoon,
              ),
            ),
            facts([title, menh, detail]),
          ],
        ),
      ),
    );
  }

  static const _moon = Color(0xFFF6DC9C);
  static const _onMoon = Color(0xFF4F3B0E);
}
