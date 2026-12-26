/// Xem tuổi theo quan niệm dân gian: mệnh, cung, hướng nhà, vận hạn của năm.
///
/// Dart thuần. Mọi thứ tính theo năm sinh âm lịch.
library;

import 'almanac.dart';
import 'can_chi.dart';
import 'lunar_calendar.dart';

/// Người cần xem, có đủ ngày sinh vì sinh trước Tết thì mang tuổi năm trước.
class Person {
  Person({required this.birth, required this.male});

  /// Ngày sinh dương lịch, giờ UTC như mọi ngày trong app.
  final DateTime birth;
  final bool male;

  late final LunarDate lunarBirth = solarToLunar(birth);
  int get lunarYear => lunarBirth.year;

  /// Tuổi tính theo năm dương, đủ để biết đã lớn chưa.
  int solarAgeIn(int year) => year - birth.year;

  @override
  bool operator ==(Object other) =>
      other is Person && other.birth == birth && other.male == male;

  @override
  int get hashCode => Object.hash(birth, male);

  CanChi get canChi => canChiOfYear(lunarYear);
  Chi get chi => canChi.$2;
  NapAm get napAm => napAmOf(canChi);
  NguHanh get element => elementOf(napAm);
  Cung get cung => cungOf(lunarYear, male: male);

  /// Tuổi ta: vừa sinh đã một tuổi, qua Tết thêm một tuổi.
  int ageIn(int lunarYear) => lunarYear - this.lunarYear + 1;
}

/// Ngũ hành, hành trước sinh ra hành sau.
enum NguHanh { kim, thuy, moc, hoa, tho }

NguHanh elementOf(NapAm value) => switch (value) {
  NapAm.haiTrungKim ||
  NapAm.kiemPhongKim ||
  NapAm.bachLapKim ||
  NapAm.saTrungKim ||
  NapAm.kimBachKim ||
  NapAm.thoaXuyenKim => NguHanh.kim,
  NapAm.gianHaThuy ||
  NapAm.tuyenTrungThuy ||
  NapAm.truongLuuThuy ||
  NapAm.thienHaThuy ||
  NapAm.daiKheThuy ||
  NapAm.daiHaiThuy => NguHanh.thuy,
  NapAm.daiLamMoc ||
  NapAm.duongLieuMoc ||
  NapAm.tungBachMoc ||
  NapAm.binhDiaMoc ||
  NapAm.tangDoMoc ||
  NapAm.thachLuuMoc => NguHanh.moc,
  NapAm.luTrungHoa ||
  NapAm.sonDauHoa ||
  NapAm.tichLichHoa ||
  NapAm.sonHaHoa ||
  NapAm.phuDangHoa ||
  NapAm.thienThuongHoa => NguHanh.hoa,
  NapAm.loBangTho ||
  NapAm.thanhDauTho ||
  NapAm.ocThuongTho ||
  NapAm.bichThuongTho ||
  NapAm.daiTrachTho ||
  NapAm.saTrungTho => NguHanh.tho,
};

/// Hành sinh ra [value].
NguHanh motherOf(NguHanh value) => NguHanh.values[(value.index + 4) % 5];

/// Hành khắc [value].
NguHanh foeOf(NguHanh value) => NguHanh.values[(value.index + 3) % 5];

bool generates(NguHanh a, NguHanh b) => (b.index - a.index) % 5 == 1;

bool overcomes(NguHanh a, NguHanh b) => (b.index - a.index) % 5 == 2;

// Quan hệ giữa hai con giáp.

bool isTamHop(Chi a, Chi b) => a != b && (a.index - b.index) % 4 == 0;

bool isLucHop(Chi a, Chi b) => (a.index + b.index) % 12 == 1;

bool isXung(Chi a, Chi b) => (a.index - b.index) % 12 == 6;

bool isLucHai(Chi a, Chi b) => (a.index + b.index) % 12 == 7;

/// Cùng nhóm tứ hành xung nhưng không đối nhau, như Ngọ và Dậu.
bool isSameClashGroup(Chi a, Chi b) => (a.index - b.index) % 6 == 3;

bool isCanHop(Can a, Can b) => (a.index - b.index) % 10 == 5;

/// Giáp Canh, Ất Tân, Bính Nhâm, Đinh Quý. Mậu và Kỷ ở giữa nên không xung.
bool isCanXung(Can a, Can b) => (a.index - b.index).abs() == 6;

/// Tám hướng, theo chiều kim đồng hồ.
enum Direction { bac, dongBac, dong, dongNam, nam, tayNam, tay, tayBac }

/// Tám cung bát trạch. [lines] là ba hào từ dưới lên, liền là 1.
enum Cung {
  kham(2, Direction.bac),
  can(4, Direction.dongBac),
  chan(1, Direction.dong),
  ton(6, Direction.dongNam),
  ly(5, Direction.nam),
  khon(0, Direction.tayNam),
  doai(3, Direction.tay),
  kien(7, Direction.tayBac);

  const Cung(this.lines, this.direction);

  final int lines;
  final Direction direction;

  /// Đông tứ mệnh hợp bốn hướng đông; còn lại là Tây tứ mệnh.
  bool get isEast => const {kham, chan, ton, ly}.contains(this);
}

/// Cung theo năm sinh âm lịch và nam nữ. Càn viết là `kien` để khỏi lẫn với
/// Cấn.
Cung cungOf(int lunarYear, {required bool male}) {
  // Cộng các chữ số tới khi còn một chữ số.
  final root = (lunarYear - 1) % 9 + 1;
  final star = ((male ? 11 - root : root + 4) - 1) % 9 + 1;
  return switch (star) {
    1 => Cung.kham,
    2 => Cung.khon,
    3 => Cung.chan,
    4 => Cung.ton,
    5 => male ? Cung.khon : Cung.can,
    6 => Cung.kien,
    7 => Cung.doai,
    8 => Cung.can,
    _ => Cung.ly,
  };
}

/// Sao bát trạch khi hai cung gặp nhau, theo hào nào đổi: hào dưới 1, hào giữa
/// 2, hào trên 4.
enum HouseStar {
  phucVi,
  hoaHai,
  tuyetMenh,
  thienY,
  sinhKhi,
  lucSat,
  nguQuy,
  dienNien;

  bool get isGood => const {phucVi, thienY, sinhKhi, dienNien}.contains(this);
}

HouseStar houseStarOf(Cung a, Cung b) => HouseStar.values[a.lines ^ b.lines];

/// Bốn hướng tốt, từ tốt nhất: Sinh Khí, Thiên Y, Diên Niên, Phục Vị.
List<Direction> goodDirectionsOf(Cung cung) => [
  for (final star in const [
    HouseStar.sinhKhi,
    HouseStar.thienY,
    HouseStar.dienNien,
    HouseStar.phucVi,
  ])
    Cung.values.firstWhere((c) => houseStarOf(cung, c) == star).direction,
];

/// Bốn hướng nên tránh, theo chiều kim đồng hồ.
List<Direction> badDirectionsOf(Cung cung) => [
  for (final other in Cung.values)
    if (!houseStarOf(cung, other).isGood) other.direction,
];

// Vận hạn của năm, theo tuổi ta.

/// Kim Lâu: kiêng cưới hỏi và làm nhà.
bool isKimLau(int age) => const {1, 3, 6, 8}.contains(age % 9);

/// Sáu cung Hoang Ốc. Mười tuổi ở cung đầu, hai mươi ở cung hai; tuổi lẻ đếm
/// tiếp từ tuổi chẵn chục.
enum HoangOc {
  nhatCat,
  nhiNghi,
  tamDiaSat,
  tuTanTai,
  nguThoTu,
  lucHoangOc;

  bool get isGood => const {nhatCat, nhiNghi, tuTanTai}.contains(this);
}

HoangOc hoangOcOf(int age) => HoangOc.values[(age ~/ 10 - 1 + age % 10) % 6];

/// Tam Tai: ba năm liền, chung cho ba tuổi tam hợp.
bool isTamTai(Chi birth, Chi year) {
  final first = switch (birth.index % 4) {
    0 => Chi.dan,
    1 => Chi.hoi,
    2 => Chi.than,
    _ => Chi.ti,
  };
  return (year.index - first.index) % 12 < 3;
}

/// Chín sao chiếu mệnh.
enum YearStar {
  laHau,
  thoTu,
  thuyDieu,
  thaiBach,
  thaiDuong,
  vanHan,
  keDo,
  thaiAm,
  mocDuc,
}

YearStar yearStarOf(int age, {required bool male}) {
  const forMale = YearStar.values;
  const forFemale = [
    YearStar.keDo,
    YearStar.vanHan,
    YearStar.mocDuc,
    YearStar.thaiAm,
    YearStar.thoTu,
    YearStar.laHau,
    YearStar.thaiDuong,
    YearStar.thaiBach,
    YearStar.thuyDieu,
  ];
  return (male ? forMale : forFemale)[(age - 1) % 9];
}

/// Năm đầu tiên sau [lunarYear] mà [affected] không còn đúng.
int nextClearYear(int lunarYear, bool Function(int year) affected) {
  var year = lunarYear + 1;
  while (affected(year)) {
    year++;
  }
  return year;
}

/// Các năm cô dâu không phạm Kim Lâu và cả hai đủ tuổi kết hôn, tính từ
/// [from], trong [count] năm.
List<int> weddingYears(Person bride, Person groom, int from, {int count = 6}) =>
    [
      for (var year = from; year < from + count; year++)
        if (bride.solarAgeIn(year) >= 18 &&
            groom.solarAgeIn(year) >= 20 &&
            !isKimLau(bride.ageIn(year)))
          year,
    ];

/// Các năm sinh con không khắc mệnh, không xung hại con giáp, không xung thiên
/// can với cha mẹ. Chỉ tính lúc mẹ từ 18 tới 45 tuổi.
List<int> childYears(Person mother, Person father, int from, {int count = 6}) {
  bool fits(Person parent, int year) {
    final (can, chi) = canChiOfYear(year);
    final element = elementOf(napAmOf((can, chi)));
    return !overcomes(parent.element, element) &&
        !overcomes(element, parent.element) &&
        !isXung(parent.chi, chi) &&
        !isLucHai(parent.chi, chi) &&
        !isCanXung(parent.canChi.$1, can);
  }

  return [
    for (var year = from; year < from + count; year++)
      if (mother.solarAgeIn(year) >= 18 &&
          mother.solarAgeIn(year) <= 45 &&
          fits(mother, year) &&
          fits(father, year))
        year,
  ];
}
