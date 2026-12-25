import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/almanac.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';
import 'day_text.dart';

/// Lịch vạn niên của ngày đang chọn, và việc nên làm, nên tránh theo trực.
class AlmanacCards extends StatelessWidget {
  const AlmanacCards({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final heading = text.titleMedium?.copyWith(
      color: style.accent,
      fontWeight: FontWeight.w700,
    );
    final value = text.bodyMedium!.copyWith(
      color: style.text,
      letterSpacing: 0,
      height: 1.4,
    );
    final muted = value.copyWith(color: style.muted);
    final lunar = solarToLunar(date);
    final spirit = daySpiritOf(date);
    final truc = trucOf(date);

    /// Phần chính đậm, phần giải thích trong ngoặc.
    TextSpan pair(String main, [String? note, String space = ' ']) => TextSpan(
      children: [
        TextSpan(
          text: main,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (note != null) TextSpan(text: '$space($note)', style: muted),
      ],
    );
    TextSpan canChi(CanChi of) =>
        pair(l10n.canChiText(of), l10n.napAm(napAmOf(of).name));

    final rows = <(String, InlineSpan)>[
      (l10n.almanacDay, canChi(canChiOfDay(date))),
      (l10n.almanacMonth, canChi(canChiOfMonth(lunar))),
      (l10n.almanacYear, canChi(canChiOfYear(lunar.year))),
      (l10n.solarTermLabel, pair(l10n.solarTerm(solarTermOf(date).name))),
      (
        l10n.daySpiritLabel,
        pair(
          spirit.isHoangDao ? l10n.hoangDao : l10n.hacDao,
          l10n.daySpirit(spirit.name),
        ),
      ),
      (l10n.trucLabel, pair(l10n.truc(truc.name))),
      (
        l10n.luckyHours,
        TextSpan(
          children: [
            for (final (i, hour) in luckyHoursOf(date).indexed) ...[
              if (i > 0) const TextSpan(text: ', '),
              pair(
                l10n.chi(hour.name),
                l10n.hourRange(hoursOf(hour).$1, hoursOf(hour).$2),
                '\u00A0',
              ),
            ],
          ],
        ),
      ),
    ];

    Widget advice(IconData icon, Color color, String title, String lines) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      style: value.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final line in lines.split('; '))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(child: Text('•  ', style: muted)),
                      Expanded(child: Text(line, style: value)),
                    ],
                  ),
                ),
            ],
          ),
        );

    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LookCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.almanac, style: heading),
                const SizedBox(height: 8),
                Table(
                  columnWidths: const {
                    0: FlexColumnWidth(3),
                    1: FlexColumnWidth(7),
                  },
                  children: [
                    for (final (label, content) in rows)
                      TableRow(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
                            child: Text(label, style: muted),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text.rich(content, style: value),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        LookCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.advice, style: heading),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    advice(
                      Icons.check_circle,
                      dark ? const Color(0xFF7FDDA8) : const Color(0xFF17663F),
                      l10n.adviceDo,
                      l10n.trucDo(truc.name),
                    ),
                    const SizedBox(width: 16),
                    advice(
                      Icons.warning_rounded,
                      dark ? const Color(0xFFFF9A8C) : const Color(0xFFA8261B),
                      l10n.adviceAvoid,
                      l10n.trucAvoid(truc.name),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.adviceNote(l10n.truc(truc.name)),
                  style: text.bodySmall?.copyWith(color: style.muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
