/// Xem tuổi theo quan niệm dân gian: mệnh, cung, hướng nhà, vận hạn của năm.
///
/// Dart thuần. Mọi thứ tính theo năm sinh âm lịch.
library;

import 'almanac.dart';
import 'can_chi.dart';

/// Người cần xem. Chỉ cần năm sinh, không hỏi ngày tháng.
class Person {
  const Person({
    required this.birthYear,
    required this.male,
    this.beforeTet = false,
  });

  /// Năm sinh dương lịch.
  final int birthYear;
  final bool male;

  /// Sinh đầu năm dương lúc chưa qua Tết, nên vẫn mang tuổi của năm trước.
  final bool beforeTet;

  int get lunarYear => beforeTet ? birthYear - 1 : birthYear;

  CanChi get canChi => canChiOfYear(lunarYear);
  Chi get chi => canChi.$2;
  NapAm get napAm => napAmOf(canChi);
  NguHanh get element => elementOf(napAm);
  Cung get cung => cungOf(lunarYear, male: male);

  /// Tuổi ta: vừa sinh đã một tuổi, qua Tết thêm một tuổi.
  int ageIn(int lunarYear) => lunarYear - this.lunarYear + 1;

  String encode() => '$birthYear ${male ? 'm' : 'f'} ${beforeTet ? 1 : 0}';

  static Person? decode(String? text) {
    final match = RegExp(r'^(\d{4}) ([mf]) ([01])$').firstMatch(text ?? '');
    if (match == null) return null;
    return Person(
      birthYear: int.parse(match[1]!),
      male: match[2] == 'm',
      beforeTet: match[3] == '1',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Person && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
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
