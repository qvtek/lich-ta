import '../lunar/lunar_calendar.dart';

/// Ngày lễ Việt Nam. Tên hiển thị nằm trong file ngôn ngữ.
enum Holiday {
  newYear,
  partyDay,
  doctorsDay,
  womensDay,
  reunification,
  labourDay,
  childrensDay,
  invalidsDay,
  nationalDay,
  vietnameseWomensDay,
  teachersDay,
  cultureDay,
  armyDay,
  christmas,
  tet1,
  tet2,
  tet3,
  firstFullMoon,
  coldFood,
  hungKings,
  vesak,
  midYear,
  vuLan,
  midAutumn,
  kitchenGods,
  newYearsEve;

  /// Ngày nghỉ lễ được hưởng nguyên lương.
  bool get isDayOff => const {
    newYear,
    reunification,
    labourDay,
    nationalDay,
    cultureDay,
    tet1,
    tet2,
    tet3,
    hungKings,
  }.contains(this);
}

/// (tháng, ngày) dương lịch: ngày lễ và năm đầu tiên có ngày lễ đó.
const _solar = <(int, int), (Holiday, int)>{
  (1, 1): (Holiday.newYear, 0),
  (2, 3): (Holiday.partyDay, 1930),
  (2, 27): (Holiday.doctorsDay, 1955),
  (3, 8): (Holiday.womensDay, 1911),
  (4, 30): (Holiday.reunification, 1975),
  (5, 1): (Holiday.labourDay, 0),
  (6, 1): (Holiday.childrensDay, 1950),
  (7, 27): (Holiday.invalidsDay, 1947),
  (9, 2): (Holiday.nationalDay, 1945),
  (10, 20): (Holiday.vietnameseWomensDay, 1930),
  (11, 20): (Holiday.teachersDay, 1982),
  (11, 24): (Holiday.cultureDay, 2026),
  (12, 22): (Holiday.armyDay, 1944),
  (12, 25): (Holiday.christmas, 0),
};

/// (tháng, ngày) âm lịch, chỉ tính tháng thường.
const _lunar = <(int, int), Holiday>{
  (1, 1): Holiday.tet1,
  (1, 2): Holiday.tet2,
  (1, 3): Holiday.tet3,
  (1, 15): Holiday.firstFullMoon,
  (3, 3): Holiday.coldFood,
  (3, 10): Holiday.hungKings,
  (4, 15): Holiday.vesak,
  (5, 5): Holiday.midYear,
  (7, 15): Holiday.vuLan,
  (8, 15): Holiday.midAutumn,
  (12, 23): Holiday.kitchenGods,
};

List<Holiday> holidaysOn(DateTime date) {
  final lunar = solarToLunar(date);
  final solarHoliday = _solar[(date.month, date.day)];
  // Giao thừa là ngày trước mùng 1 Tết, có thể là 29 hoặc 30 tháng chạp.
  final tomorrow = solarToLunar(
    DateTime.utc(date.year, date.month, date.day + 1),
  );
  return [
    if (!lunar.isLeap) ?_lunar[(lunar.month, lunar.day)],
    if (tomorrow.day == 1 && tomorrow.month == 1 && !tomorrow.isLeap)
      Holiday.newYearsEve,
    if (solarHoliday != null && date.year >= solarHoliday.$2) solarHoliday.$1,
  ];
}
