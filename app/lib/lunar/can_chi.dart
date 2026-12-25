import 'lunar_calendar.dart';

enum Can { giap, at, binh, dinh, mau, ky, canh, tan, nham, quy }

enum Chi { ty, suu, dan, mao, thin, ti, ngo, mui, than, dau, tuat, hoi }

typedef CanChi = (Can, Chi);

CanChi canChiOfDay(DateTime date) {
  final jd = julianDay(date);
  return (Can.values[(jd + 9) % 10], Chi.values[(jd + 1) % 12]);
}

/// Tháng nhuận mang can chi của tháng thường cùng số.
CanChi canChiOfMonth(LunarDate lunar) => (
  Can.values[(lunar.year * 12 + lunar.month + 3) % 10],
  Chi.values[(lunar.month + 1) % 12],
);

CanChi canChiOfYear(int lunarYear) =>
    (Can.values[(lunarYear + 6) % 10], Chi.values[(lunarYear + 8) % 12]);
