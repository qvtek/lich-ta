import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/age.dart';
import '../lunar/almanac.dart';
import '../lunar/can_chi.dart';
import '../lunar/good_days.dart';
import 'fortune_parts.dart';

/// Chi tiết một ngày hợp: vì sao, giờ tốt, ai nên tránh.
///
/// Trả về khi muốn thêm vào lịch; `hour` là giờ đã bấm, null nếu không chọn giờ.
Future<({int? hour})?> showGoodDay(
  BuildContext context, {
  required DateTime day,
  required Occasion occasion,
  required Person? person,
}) {
  final l10n = L10n.of(context);
  return showFortuneSheet<({int? hour})>(
    context,
    title: l10n.solarText(day),
    children: (context, body) {
      final style = LookStyle.of(context);
      final muted = body.copyWith(color: style.muted);
      final canChi = canChiOfDay(day);
      final chi = l10n.chi(canChi.$2.name);
      final hours = dayHours(day, chi: person?.chi);
      final foe = Chi.values.firstWhere((c) => isXung(c, canChi.$2));
      Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: body.copyWith(fontWeight: FontWeight.w600)),
      );
      return [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: l10n.lunarSuffixText(day),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: style.lunarMark,
                ),
              ),
              TextSpan(text: ', ${l10n.dayName(l10n.canChiText(canChi))}'),
            ],
          ),
          style: body,
        ),
        heading(l10n.whyGood(l10n.occasion(occasion.name).toLowerCase())),
        for (final reason in [
          l10n.whySpirit(l10n.daySpirit(daySpiritOf(day).name)),
          l10n.whyTruc(trucOf(day).name),
          l10n.whyNoTaboo,
          if (person != null) l10n.whyNoClash(chi, l10n.chi(person.chi.name)),
        ])
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.check, size: 18, color: goodColor(context)),
              ),
              Expanded(child: Text(reason, style: body)),
            ],
          ),
        if (hours.isNotEmpty) ...[
          heading(l10n.hoursToAdd),
          Text(l10n.hoursToAddHint, style: muted),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final hour in hours)
                ChoicePill(
                  name: l10n.hoursText(
                    l10n.hourRange(hoursOf(hour).$1, hoursOf(hour).$2),
                  ),
                  outlined: true,
                  onTap: () => Navigator.pop(context, (hour: hoursOf(hour).$1)),
                ),
            ],
          ),
        ],
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${l10n.clashAges(l10n.chi(foe.name))} ',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              TextSpan(text: l10n.clashAgesWhy(chi), style: muted),
            ],
          ),
          style: body,
        ),
        Text(l10n.fortuneNote, style: muted),
        FilledButton(
          onPressed: () => Navigator.pop(context, (hour: null)),
          child: Text(l10n.addToCalendar),
        ),
      ];
    },
  );
}
