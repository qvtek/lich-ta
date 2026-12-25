import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DayHeader(date: date, compact: compact),
      HolidayCards(date: date),
    ],
  );
}

/// Ngày dương, ngày âm và can chi, trình bày theo kiểu giao diện đang chọn.
class DayHeader extends StatelessWidget {
  const DayHeader({super.key, required this.date, this.compact = false});

  final DateTime date;
  final bool compact;

  @override
  Widget build(BuildContext context) => switch (LookStyle.of(context).look) {
    Look.bloc => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: _BlocSheet(date: date),
    ),
    Look.clean => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: _DayLines(date: date, compact: compact),
    ),
    Look.moon => Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 6),
      child: _moonRow(),
    ),
    Look.glass => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: LookPanel(
        radius: 26,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: _moonRow(),
        ),
      ),
    ),
  };

  Widget _moonRow() => Row(
    children: [
      MoonDisc(lunar: solarToLunar(date), size: compact ? 36 : 48),
      const SizedBox(width: 14),
      Expanded(
        child: _DayLines(date: date, compact: compact),
      ),
    ],
  );
}

class _DayLines extends StatelessWidget {
  const _DayLines({required this.date, required this.compact});

  final DateTime date;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final lunar = solarToLunar(date);
    final muted = text.bodySmall?.copyWith(color: style.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.solarText(date), style: text.titleSmall),
        const SizedBox(height: 2),
        Text(
          l10n.lunarText(lunar),
          style: text.titleMedium?.copyWith(
            color: style.isGlass ? style.text : style.accent,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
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
      ],
    );
  }
}

/// Tờ lịch bloc: nửa đỏ là ngày dương, nửa kem là ngày âm.
class _BlocSheet extends StatelessWidget {
  const _BlocSheet({required this.date});

  final DateTime date;

  static const _red = Color(0xFFC1291F);
  static const _cream = Color(0xFFFFF6E6);
  static const _ink = Color(0xFF2A1D16);

  static TextStyle _digits(double size, Color color) => TextStyle(
    fontFamily: 'LichTaSo',
    fontFeatures: const [FontFeature.liningFigures()],
    fontSize: size,
    height: 1.12,
    letterSpacing: 0,
    color: color,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final lunar = solarToLunar(date);
    final small = Theme.of(context).textTheme.labelMedium!
        .copyWith(fontWeight: FontWeight.w700, letterSpacing: 1.2);
    final detail = small.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      letterSpacing: 0,
      height: 1.4,
      color: const Color(0xFF735E4D),
    );
    Widget half(int flex, Color color, List<Widget> children) => Expanded(
      flex: flex,
      child: ColoredBox(
        color: color,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          // Tờ lịch cao cố định, chữ to quá thì co lại cho vừa.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    );
    return Semantics(
      label: '${l10n.solarText(date)}. ${l10n.lunarText(lunar)}',
      excludeSemantics: true,
      child: Container(
        height: 156,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            half(8, _red, [
              Text(
                l10n.weekdayLong('d${date.weekday}').toUpperCase(),
                style: small.copyWith(color: _cream),
              ),
              Text('${date.day}', style: _digits(84, _cream)),
              Text(
                l10n.monthOnly('${date.month}').toUpperCase(),
                style: small.copyWith(color: _cream),
              ),
            ]),
            half(7, _cream, [
              Text(
                l10n.lunarHeading.toUpperCase(),
                style: small.copyWith(color: const Color(0xFF9A4A22)),
              ),
              Text('${lunar.day}', style: _digits(42, _red)),
              Text(
                l10n.monthOnly(l10n.lunarMonthText(lunar)),
                style: small.copyWith(
                  fontSize: 13,
                  letterSpacing: 0,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.dayCanChi(l10n.canChiText(canChiOfDay(date))),
                style: detail,
              ),
              Text(
                l10n.monthCanChi(l10n.canChiText(canChiOfMonth(lunar))),
                style: detail,
              ),
              Text(
                l10n.yearCanChi(l10n.canChiText(canChiOfYear(lunar.year))),
                style: detail,
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Mỗi ngày lễ một thẻ, cùng dáng với thẻ sự kiện.
class HolidayCards extends StatelessWidget {
  const HolidayCards({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Column(
      children: [
        for (final h in holidaysOn(date))
          LookCard(
            child: ListTile(
              minLeadingWidth: 4,
              leading: ColorBar(LookStyle.of(context).holiday),
              title: Text(l10n.holiday(h.name)),
              subtitle: Text(l10n.holidayLabel),
            ),
          ),
      ],
    );
  }
}
