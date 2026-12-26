/// Tìm ngày tốt cho một việc, theo trực và ngày hoàng đạo.
library;

import 'age.dart';
import 'almanac.dart';
import 'can_chi.dart';
import 'lunar_calendar.dart';

/// Việc cần chọn ngày, kèm các trực hợp với việc đó.
enum Occasion {
  khaiTruong({Truc.man, Truc.thanh, Truc.khai}),
  cuoiHoi({Truc.kien, Truc.dinh, Truc.thanh, Truc.khai}),
  nhaMoi({Truc.dinh, Truc.thanh, Truc.khai}),
  xuatHanh({Truc.kien, Truc.thanh, Truc.khai}),
  khoiCong({Truc.chap, Truc.thanh, Truc.khai}),
  kyKet({Truc.dinh, Truc.thanh});

  const Occasion(this.truc);

  final Set<Truc> truc;
}

/// Tam Nương: sáu ngày âm trong tháng, dân gian kiêng mở đầu việc lớn.
bool isTamNuong(LunarDate lunar) =>
    const {3, 7, 13, 18, 22, 27}.contains(lunar.day);

/// Nguyệt Kỵ: mùng 5, 14, 23.
bool isNguyetKy(LunarDate lunar) => const {5, 14, 23}.contains(lunar.day);

/// Các ngày hợp từ [from] tới hết [to]. Có [chi] thì bỏ ngày xung với tuổi đó.
List<DateTime> goodDays(
  Occasion occasion,
  DateTime from,
  DateTime to, {
  Chi? chi,
}) => [
  for (
    var day = from;
    !day.isAfter(to);
    day = DateTime.utc(day.year, day.month, day.day + 1)
  )
    if (_isGood(occasion, day, chi)) day,
];

bool _isGood(Occasion occasion, DateTime day, Chi? chi) {
  if (!occasion.truc.contains(trucOf(day)) || !daySpiritOf(day).isHoangDao) {
    return false;
  }
  final lunar = solarToLunar(day);
  return !isTamNuong(lunar) &&
      !isNguyetKy(lunar) &&
      (chi == null || !isXung(chi, canChiOfDay(day).$2));
}

/// Giờ hoàng đạo ban ngày, từ 5 giờ sáng tới 7 giờ tối. Có [chi] thì bỏ giờ
/// xung với tuổi đó.
List<Chi> dayHours(DateTime day, {Chi? chi}) => [
  for (final hour in luckyHoursOf(day))
    if (hour.index >= Chi.mao.index &&
        hour.index <= Chi.dau.index &&
        (chi == null || !isXung(chi, hour)))
      hour,
];
