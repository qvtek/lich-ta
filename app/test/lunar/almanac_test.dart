import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/l10n/app_localizations.dart';
import 'package:lichta/lunar/almanac.dart';
import 'package:lichta/lunar/can_chi.dart';

void main() {
  test('25/12/2026: khớp lịch vạn niên in', () {
    final day = DateTime.utc(2026, 12, 25);
    expect(napAmOf(canChiOfDay(day)), NapAm.kiemPhongKim);
    expect(napAmOf((Can.canh, Chi.ty)), NapAm.bichThuongTho);
    expect(napAmOf(canChiOfYear(2026)), NapAm.thienHaThuy);
    expect(solarTermOf(day), SolarTerm.dongChi);
    expect(daySpiritOf(day), DaySpirit.minhDuong);
    expect(trucOf(day), Truc.thu);
    expect(luckyHoursOf(day), [
      Chi.ty,
      Chi.dan,
      Chi.mao,
      Chi.ngo,
      Chi.mui,
      Chi.dau,
    ]);
  });

  test('Vòng 60 can chi đếm liên tục theo ngày', () {
    final start = DateTime.utc(2026, 12, 16); // Giáp Tý
    for (var i = 0; i < 60; i++) {
      final day = start.add(Duration(days: i));
      expect(sexagenaryIndex(canChiOfDay(day)), i);
    }
  });

  test('Tên nào cũng có chữ trong file ngôn ngữ', () {
    final l10n = lookupL10n(const Locale('vi'));
    expect([
      for (final v in NapAm.values) l10n.napAm(v.name),
      for (final v in SolarTerm.values) l10n.solarTerm(v.name),
      for (final v in DaySpirit.values) l10n.daySpirit(v.name),
      for (final v in Truc.values) ...[
        l10n.truc(v.name),
        l10n.trucDo(v.name),
        l10n.trucAvoid(v.name),
      ],
    ], everyElement(isNotEmpty));
  });

  test('Ngày chuyển tiết khí', () {
    for (final (day, term) in [
      (DateTime.utc(2026, 12, 21), SolarTerm.daiTuyet),
      (DateTime.utc(2026, 12, 22), SolarTerm.dongChi),
      (DateTime.utc(2027, 2, 3), SolarTerm.daiHan),
      (DateTime.utc(2027, 2, 4), SolarTerm.lapXuan),
      (DateTime.utc(2027, 3, 20), SolarTerm.kinhTrap),
      (DateTime.utc(2027, 3, 21), SolarTerm.xuanPhan),
    ]) {
      expect(solarTermOf(day), term, reason: '$day');
    }
  });

  test('Trực lặp lại một lần khi sang tiết đầu tháng', () {
    // Lập xuân 04/02/2027.
    final before = trucOf(DateTime.utc(2027, 2, 3));
    expect(trucOf(DateTime.utc(2027, 2, 4)), before);
    expect(trucOf(DateTime.utc(2027, 2, 5)).index, (before.index + 1) % 12);
  });

  test('Mỗi ngày có đúng 6 giờ hoàng đạo; giờ Tý vắt qua nửa đêm', () {
    for (var i = 0; i < 12; i++) {
      expect(luckyHoursOf(DateTime.utc(2027, 1, 1 + i)), hasLength(6));
    }
    expect(hoursOf(Chi.ty), (23, 1));
    expect(hoursOf(Chi.dan), (3, 5));
    expect(hoursOf(Chi.hoi), (21, 23));
  });
}
