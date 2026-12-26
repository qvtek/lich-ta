import '../l10n/app_localizations.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';

/// Ghép chữ cho ngày dương, ngày âm và can chi từ file ngôn ngữ.
extension DayText on L10n {
  String solarText(DateTime date) => solarDate(
    weekdayLong('d${date.weekday}'),
    date.day,
    date.month,
    '${date.year}',
  );

  String shortDateText(DateTime date) => shortDate(
    weekdayShort('d${date.weekday}'),
    date.day,
    date.month,
    '${date.year}',
  );

  /// Ngày âm viết gọn, ví dụ "17/11 âm lịch".
  String lunarShortText(DateTime date) {
    final lunar = solarToLunar(date);
    final text = '${lunar.day}/${lunar.month}';
    return lunar.isLeap ? lunarShortLeap(text) : lunarShort(text);
  }

  /// Ngày âm viết gọn nhất, ví dụ "17/11 âm".
  String lunarSuffixText(DateTime date) {
    final lunar = solarToLunar(date);
    final text = '${lunar.day}/${lunar.month}';
    return lunarSuffix(lunar.isLeap ? lunarSuffixLeap(text) : text);
  }

  String timeText(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  String canChiText(CanChi value) =>
      canChi(can(value.$1.name), chi(value.$2.name));

  String lunarMonthText(LunarDate lunar) {
    final name = lunarMonthName('m${lunar.month}', lunar.month);
    return lunar.isLeap ? lunarMonthLeap(name) : name;
  }

  String lunarDayText(int day) => day <= 10 ? lunarDayEarly(day) : '$day';

  String lunarText(LunarDate lunar) => lunarDate(
    lunarDayText(lunar.day),
    lunarMonthText(lunar),
    canChiText(canChiOfYear(lunar.year)),
  );

  /// Chữ âm lịch trong ô ngày: mùng 1 ghi kèm tháng, các ngày khác chỉ có số.
  String lunarCellText(LunarDate lunar) {
    if (lunar.day != 1) return '${lunar.day}';
    return lunar.isLeap
        ? lunarFirstLeap(lunar.day, lunar.month)
        : '${lunar.day}/${lunar.month}';
  }
}
