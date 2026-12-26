import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/age.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';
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
        PersonField(person: person, today: today, onChanged: onChanged),
        if (person == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Text(l10n.fortuneEmpty),
          )
        else ...[
          _AgeHero(person: person),
          _ages(context, person.chi),
          _house(context, person.cung),
          if (person.ageIn(lunarYear) >= 10) _year(context, person),
        ],
      ],
    );
  }

  Widget _ages(BuildContext context, Chi chi) {
    final l10n = L10n.of(context);
    String names(bool Function(Chi, Chi) test) => [
      for (final other in Chi.values)
        if (test(chi, other)) l10n.chi(other.name),
    ].join(', ');
    return FactCard(
      title: l10n.goodAges,
      rows: [
        (l10n.good, strong(context, '${names(isTamHop)}, ${names(isLucHop)}')),
        (
          l10n.bad,
          TextSpan(
            children: [
              strong(context, names(isXung), note: l10n.clash),
              const TextSpan(text: ', '),
              strong(context, names(isLucHai), note: l10n.harm),
            ],
          ),
        ),
      ],
    );
  }

  Widget _house(BuildContext context, Cung cung) {
    final l10n = L10n.of(context);
    String names(List<Direction> list) =>
        [for (final d in list) l10n.direction(d.name)].join(', ');
    return FactCard(
      title: l10n.houseDirection,
      rows: [
        (
          l10n.cungLabel,
          strong(
            context,
            l10n.cung(cung.name),
            note: cung.isEast ? l10n.eastGroup : l10n.westGroup,
          ),
        ),
        (l10n.goodDirections, strong(context, names(goodDirectionsOf(cung)))),
        (l10n.badDirections, TextSpan(text: names(badDirectionsOf(cung)))),
      ],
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
          (l10n.kimLau, result(isKimLau(age), l10n.kimLauNote)),
          (l10n.hoangOc, result(!hoangOcOf(age).isGood, l10n.hoangOcNote)),
        ],
        (l10n.tamTai, result(isTamTai(person.chi, year.$2), l10n.tamTaiNote)),
        (
          l10n.yearStarLabel,
          strong(
            context,
            l10n.yearStar(yearStarOf(age, male: person.male).name),
          ),
        ),
      ],
    );
  }
}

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
    final menh = Text(
      l10n.elementOf(element),
      style: body.copyWith(fontWeight: FontWeight.w600),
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
            Text(
              l10n.chiAge(l10n.chi(person.chi.name)).toUpperCase(),
              style: small,
            ),
            Text(
              '${person.birth.year}',
              style: BlocPaper.digits(56, BlocPaper.cream),
            ),
            Text(name.toUpperCase(), style: small),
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
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${person.birth.year}',
                      style: text.displayLarge?.copyWith(
                        fontSize: 56,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -3,
                        color: style.text,
                      ),
                    ),
                  ),
                ),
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
            if (style.isGlass)
              Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: style.card,
                  border: Border.all(color: style.shine),
                ),
                child: FittedBox(
                  child: Text(
                    '${person.birth.year}',
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: style.text,
                    ),
                  ),
                ),
              )
            else
              const MoonDisc(lunar: LunarDate(16, 1, 2026), size: 72),
            facts([
              if (!style.isGlass)
                Text(l10n.bornOn(birthText(person.birth)), style: muted),
              title,
              menh,
              detail,
            ]),
          ],
        ),
      ),
    );
  }
}
