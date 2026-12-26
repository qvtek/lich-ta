import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../lunar/age.dart';
import '../lunar/can_chi.dart';
import 'fortune_parts.dart';

/// Các bảng giải thích khi bấm vào một dòng ở thẻ Xem tuổi.

Widget _labelled(String label, String text, TextStyle body) => Text.rich(
  TextSpan(
    children: [
      TextSpan(
        text: '$label: ',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      TextSpan(text: text),
    ],
  ),
  style: body,
);

Future<void> _explain(
  BuildContext context, {
  required String title,
  required String about,
  String? how,
  String? advice,
  String? end,
}) => showFortuneSheet<void>(
  context,
  title: title,
  children: (context, body) {
    final l10n = L10n.of(context);
    return [
      Text(about, style: body),
      if (how != null) _labelled(l10n.howCounted, how, body),
      if (advice != null) _labelled(l10n.whatPeopleDo, advice, body),
      Text(
        [?end, l10n.fortuneNote].join(' '),
        style: body.copyWith(color: LookStyle.of(context).muted),
      ),
    ];
  },
);

Future<void> explainKimLau(BuildContext context, Person person, int year) {
  final l10n = L10n.of(context);
  final age = person.ageIn(year);
  return _explain(
    context,
    title: l10n.whatIs(l10n.kimLau),
    about: l10n.kimLauAbout,
    how: l10n.kimLauHow(age, age % 9),
    advice: l10n.kimLauDo,
    end: isKimLau(age)
        ? l10n.nextClear(
            '${nextClearYear(year, (y) => isKimLau(person.ageIn(y)))}',
          )
        : null,
  );
}

Future<void> explainHoangOc(BuildContext context, Person person, int year) {
  final l10n = L10n.of(context);
  final age = person.ageIn(year);
  return _explain(
    context,
    title: l10n.whatIs(l10n.hoangOc),
    about: l10n.hoangOcAbout,
    how: l10n.hoangOcHow(l10n.hoangOcName(hoangOcOf(age).name), age),
    advice: l10n.hoangOcDo,
    end: hoangOcOf(age).isGood
        ? null
        : l10n.nextClear(
            '${nextClearYear(year, (y) => !hoangOcOf(person.ageIn(y)).isGood)}',
          ),
  );
}

Future<void> explainTamTai(BuildContext context, Person person, int year) {
  final l10n = L10n.of(context);
  bool affected(int y) => isTamTai(person.chi, canChiOfYear(y).$2);
  return _explain(
    context,
    title: l10n.whatIs(l10n.tamTai),
    about: l10n.tamTaiAbout,
    how: l10n.tamTaiHow(
      l10n.chi(person.chi.name),
      [
        for (final chi in Chi.values)
          if (isTamTai(person.chi, chi)) l10n.chi(chi.name),
      ].join(', '),
    ),
    advice: l10n.tamTaiDo,
    end: affected(year)
        ? l10n.nextClear('${nextClearYear(year, affected)}')
        : null,
  );
}

Future<void> explainStar(BuildContext context, Person person, int year) {
  final l10n = L10n.of(context);
  final star = yearStarOf(person.ageIn(year), male: person.male).name;
  return _explain(
    context,
    title: l10n.starHeading(l10n.yearStar(star)),
    about: '${l10n.starMeaning(star)}\n\n${l10n.starAbout}',
  );
}

Future<void> explainCung(BuildContext context, Cung cung) {
  final l10n = L10n.of(context);
  return _explain(
    context,
    title: l10n.cungTitle(l10n.cung(cung.name)),
    about: l10n.cungAbout,
    end: l10n.cungHow(l10n.direction(goodDirectionsOf(cung).first.name)),
  );
}
