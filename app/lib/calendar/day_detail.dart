import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';
import 'day_text.dart';
import 'holidays.dart';

/// Thông tin của ngày đang chọn: ngày âm, can chi, ngày lễ.
class DayDetail extends StatelessWidget {
  const DayDetail({super.key, required this.date, this.compact = false});

  final DateTime date;

  /// Bỏ can chi của ngày, tháng để nhường chỗ.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final lunar = solarToLunar(date);
    final muted = text.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.solarText(date), style: text.titleMedium),
        const SizedBox(height: 4),
        Text(
          l10n.lunarText(lunar),
          style: text.titleLarge?.copyWith(
            color: colors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        for (final h in holidaysOn(date))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(l10n.holiday(h.name), style: text.titleSmall),
          ),
        if (!compact) const SizedBox(height: 8),
        if (!compact)
          Wrap(
            spacing: 16,
            runSpacing: 2,
            children: [
              Text(
                l10n.dayCanChi(l10n.canChiText(canChiOfDay(date))),
                style: muted,
              ),
              Text(
                l10n.monthCanChi(l10n.canChiText(canChiOfMonth(lunar))),
                style: muted,
              ),
              Text(
                l10n.lunarMonthSize(
                  lunarMonthLength(date) == 30 ? 'full' : 'short',
                ),
                style: muted,
              ),
            ],
          ),
      ],
    );
  }
}
