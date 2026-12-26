import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/age.dart';
import 'fortune_parts.dart';
import 'person_field.dart';

enum _Rate { good, neutral, bad }

/// So tuổi hai người theo từng cách xem, không cộng thành điểm.
class MatchView extends StatelessWidget {
  const MatchView({
    super.key,
    required this.person,
    required this.partner,
    required this.onPersonChanged,
    required this.onPartnerChanged,
    required this.today,
  });

  final Person? person;
  final Person? partner;
  final ValueChanged<Person> onPersonChanged;
  final ValueChanged<Person> onPartnerChanged;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final (a, b) = (person, partner);
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final body = text.bodyMedium!.copyWith(
      color: style.text,
      letterSpacing: 0,
      height: 1.4,
    );
    return FortuneList(
      children: [
        PersonField(person: a, today: today, onChanged: onPersonChanged),
        PersonField(person: b, today: today, onChanged: onPartnerChanged),
        if (a == null || b == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Text(l10n.matchEmpty),
          )
        else ...[
          _Pair(a, b),
          for (final (name, rate, why) in _compare(l10n, a, b))
            LookCard(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(name, style: body.copyWith(color: style.muted)),
                        Text(
                          switch (rate) {
                            _Rate.good => l10n.matchGood,
                            _Rate.neutral => l10n.matchNeutral,
                            _Rate.bad => l10n.matchBad,
                          },
                          style: body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: switch (rate) {
                              _Rate.good => goodColor(context),
                              _Rate.neutral => style.text,
                              _Rate.bad => badColor(context),
                            },
                          ),
                        ),
                      ],
                    ),
                    Text(why, style: body),
                  ],
                ),
              ),
            ),
          LookCard(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.matchHintTitle,
                    style: body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    l10n.matchHint,
                    style: body.copyWith(color: style.muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  static List<(String, _Rate, String)> _compare(L10n l10n, Person a, Person b) {
    String element(Person p) => l10n.element(p.element.name);
    final chiA = l10n.chi(a.chi.name);
    final chiB = l10n.chi(b.chi.name);
    final (canA, canB) = (a.canChi.$1, b.canChi.$1);
    final (nameA, nameB) = (l10n.can(canA.name), l10n.can(canB.name));
    final star = houseStarOf(a.cung, b.cung);

    final (elementRate, elementText) = generates(a.element, b.element)
        ? (_Rate.good, l10n.elementGenerates(element(a), element(b)))
        : generates(b.element, a.element)
        ? (_Rate.good, l10n.elementGenerates(element(b), element(a)))
        : overcomes(a.element, b.element)
        ? (_Rate.bad, l10n.elementOvercomes(element(a), element(b)))
        : overcomes(b.element, a.element)
        ? (_Rate.bad, l10n.elementOvercomes(element(b), element(a)))
        : (_Rate.neutral, l10n.elementSame(element(a)));

    final (chiRate, chiText) = a.chi == b.chi
        ? (_Rate.neutral, l10n.chiSame(chiA))
        : isTamHop(a.chi, b.chi)
        ? (_Rate.good, l10n.chiTamHop(chiA, chiB))
        : isLucHop(a.chi, b.chi)
        ? (_Rate.good, l10n.chiLucHop(chiA, chiB))
        : isXung(a.chi, b.chi)
        ? (_Rate.bad, l10n.chiXung(chiA, chiB))
        : isLucHai(a.chi, b.chi)
        ? (_Rate.bad, l10n.chiLucHai(chiA, chiB))
        : isSameClashGroup(a.chi, b.chi)
        ? (_Rate.neutral, l10n.chiClashGroup(chiA, chiB))
        : (_Rate.neutral, l10n.pairNeutral(chiA, chiB));

    final (canRate, canText) = canA == canB
        ? (_Rate.neutral, l10n.canSame(nameA))
        : isCanHop(canA, canB)
        ? (_Rate.good, l10n.canHop(nameA, nameB))
        : isCanXung(canA, canB)
        ? (_Rate.bad, l10n.canXung(nameA, nameB))
        : (_Rate.neutral, l10n.pairNeutral(nameA, nameB));

    return [
      (l10n.elementHeading, elementRate, elementText),
      (l10n.zodiacLabel, chiRate, chiText),
      (l10n.canLabel, canRate, canText),
      (
        l10n.cungLabel,
        star.isGood ? _Rate.good : _Rate.bad,
        l10n.cungPair(
          l10n.cung(a.cung.name),
          l10n.cung(b.cung.name),
          l10n.houseStar(star.name),
        ),
      ),
    ];
  }
}

/// Hai người đứng cạnh nhau.
class _Pair extends StatelessWidget {
  const _Pair(this.a, this.b);

  final Person a;
  final Person b;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final bloc = style.look == Look.bloc;
    final text = Theme.of(context).textTheme;
    final body = text.bodyMedium!.copyWith(
      letterSpacing: 0,
      height: 1.4,
      color: bloc ? BlocPaper.ink : style.text,
    );
    Widget side(Person p) => Expanded(
      child: Column(
        children: [
          Text(
            '${p.male ? l10n.male : l10n.female} ${p.birth.year}',
            textAlign: TextAlign.center,
            style: body.copyWith(color: bloc ? BlocPaper.faint : style.muted),
          ),
          Text(
            l10n.canChiText(p.canChi),
            textAlign: TextAlign.center,
            style: text.titleLarge?.copyWith(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: bloc ? BlocPaper.redColor : style.accent,
            ),
          ),
          Text(
            l10n.elementOf(l10n.element(p.element.name)),
            textAlign: TextAlign.center,
            style: body,
          ),
        ],
      ),
    );
    return HighlightPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
        child: Row(
          children: [
            side(a),
            Text(l10n.and, style: body),
            side(b),
          ],
        ),
      ),
    );
  }
}
