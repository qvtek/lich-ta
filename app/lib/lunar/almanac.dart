/// Thông tin lịch vạn niên của một ngày: nạp âm, tiết khí, thần sát, trực.
///
/// Dart thuần, tính theo các quy tắc cổ truyền dùng chung trong lịch Việt Nam.
library;

import 'can_chi.dart';
import 'lunar_calendar.dart';

/// Thứ tự trong vòng 60 can chi, Giáp Tý là 0.
int sexagenaryIndex(CanChi value) =>
    (6 * value.$1.index - 5 * value.$2.index) % 60;

/// Nạp âm, mỗi tên cho hai can chi liền nhau, bắt đầu từ Giáp Tý.
enum NapAm {
  haiTrungKim,
  luTrungHoa,
  daiLamMoc,
  loBangTho,
  kiemPhongKim,
  sonDauHoa,
  gianHaThuy,
  thanhDauTho,
  bachLapKim,
  duongLieuMoc,
  tuyenTrungThuy,
  ocThuongTho,
  tichLichHoa,
  tungBachMoc,
  truongLuuThuy,
  saTrungKim,
  sonHaHoa,
  binhDiaMoc,
  bichThuongTho,
  kimBachKim,
  phuDangHoa,
  thienHaThuy,
  daiTrachTho,
  thoaXuyenKim,
  tangDoMoc,
  daiKheThuy,
  saTrungTho,
  thienThuongHoa,
  thachLuuMoc,
  daiHaiThuy,
}

NapAm napAmOf(CanChi value) => NapAm.values[sexagenaryIndex(value) ~/ 2];

/// 24 tiết khí, mỗi tiết 15 độ hoàng kinh, bắt đầu từ xuân phân (0 độ).
enum SolarTerm {
  xuanPhan,
  thanhMinh,
  cocVu,
  lapHa,
  tieuMan,
  mangChung,
  haChi,
  tieuThu,
  daiThu,
  lapThu,
  xuThu,
  bachLo,
  thuPhan,
  hanLo,
  suongGiang,
  lapDong,
  tieuTuyet,
  daiTuyet,
  dongChi,
  tieuHan,
  daiHan,
  lapXuan,
  vuThuy,
  kinhTrap,
}

/// Tiết khí của ngày. Ngày chuyển tiết tính theo tiết mới.
SolarTerm solarTermOf(DateTime date) =>
    SolarTerm.values[(sunLongitude(julianDay(date) + 1) / 15).floor() % 24];

/// Mười hai thần thay nhau coi ngày và coi giờ.
enum DaySpirit {
  thanhLong,
  minhDuong,
  thienHinh,
  chuTuoc,
  kimQuy,
  kimDuong,
  bachHo,
  ngocDuong,
  thienLao,
  nguyenVu,
  tuMenh,
  cauTran;

  /// Hoàng đạo là tốt, còn lại là hắc đạo.
  bool get isHoangDao => const {
    thanhLong,
    minhDuong,
    kimQuy,
    kimDuong,
    ngocDuong,
    tuMenh,
  }.contains(this);
}

/// Thanh Long đứng ở chi nào thì các thần sau đếm tiếp từ đó. [turn] là số
/// tháng âm khi coi ngày, hay chi của ngày khi coi giờ.
DaySpirit _spirit(int turn, Chi chi) =>
    DaySpirit.values[(chi.index - 2 * turn) % 12];

/// Thần coi ngày, tính theo tháng âm: tháng giêng và tháng 7 khởi từ ngày Tý.
DaySpirit daySpiritOf(DateTime date) =>
    _spirit(solarToLunar(date).month - 1, canChiOfDay(date).$2);

/// Các giờ hoàng đạo trong ngày: ngày Dần và ngày Thân khởi từ giờ Tý.
List<Chi> luckyHoursOf(DateTime date) {
  final turn = canChiOfDay(date).$2.index - Chi.dan.index;
  return [
    for (final hour in Chi.values)
      if (_spirit(turn, hour).isHoangDao) hour,
  ];
}

/// Giờ bắt đầu và kết thúc của một canh giờ, ví dụ Tý là 23 đến 1.
(int, int) hoursOf(Chi chi) =>
    ((chi.index * 2 + 23) % 24, (chi.index * 2 + 1) % 24);

/// Mười hai trực.
enum Truc { kien, tru, man, binh, dinh, chap, pha, nguy, thanh, thu, khai, be }

/// Trực của ngày. Ngày trùng chi với tháng là trực Kiến; tháng ở đây tính theo
/// tiết khí, tháng Dần bắt đầu từ lập xuân.
Truc trucOf(DateTime date) {
  final sinceLapXuan = (solarTermOf(date).index - SolarTerm.lapXuan.index) % 24;
  final monthChi = Chi.dan.index + sinceLapXuan ~/ 2;
  return Truc.values[(canChiOfDay(date).$2.index - monthChi) % 12];
}
