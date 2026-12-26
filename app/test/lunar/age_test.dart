import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/l10n/app_localizations.dart';
import 'package:lichta/lunar/age.dart';
import 'package:lichta/lunar/almanac.dart';
import 'package:lichta/lunar/can_chi.dart';
import 'package:lichta/lunar/good_days.dart';
import 'package:lichta/lunar/lunar_calendar.dart';

void main() {
  final man = Person(birth: DateTime.utc(1990, 5, 12), male: true);

  test('Nam 1990: Canh Ngọ, mệnh Thổ, cung Khảm', () {
    expect(man.canChi, (Can.canh, Chi.ngo));
    expect((man.napAm, man.element), (NapAm.loBangTho, NguHanh.tho));
    expect(man.cung, Cung.kham);
    expect(goodDirectionsOf(man.cung), [
      Direction.dongNam,
      Direction.dong,
      Direction.nam,
      Direction.bac,
    ]);
    expect(man.ageIn(2026), 37);
  });

  test('Sinh trước Tết thì mang tuổi năm trước', () {
    // Tết Canh Ngọ là 27/1/1990.
    final early = Person(birth: DateTime.utc(1990, 1, 26), male: true);
    expect(early.canChi, (Can.ky, Chi.ti));
    expect(early.ageIn(2026), 38);
    final onTet = Person(birth: DateTime.utc(1990, 1, 27), male: true);
    expect(onTet.canChi, (Can.canh, Chi.ngo));
  });

  test('Mệnh khớp chữ cuối của nạp âm, mỗi hành sáu tên', () {
    final l10n = lookupL10n(const Locale('vi'));
    for (final value in NapAm.values) {
      expect(
        l10n.napAm(value.name),
        endsWith(l10n.element(elementOf(value).name)),
      );
    }
    for (final element in NguHanh.values) {
      expect(NapAm.values.where((n) => elementOf(n) == element), hasLength(6));
    }
  });

  test('Cung theo năm sinh, trước và sau năm 2000', () {
    for (final (year, male, female) in [
      (1985, Cung.kien, Cung.ly),
      (1990, Cung.kham, Cung.can),
      (1993, Cung.doai, Cung.can),
      (2000, Cung.ly, Cung.kien),
      (2005, Cung.ton, Cung.khon),
    ]) {
      expect(cungOf(year, male: true), male, reason: '$year nam');
      expect(cungOf(year, male: false), female, reason: '$year nữ');
    }
  });

  test('Hướng nhà: đông hợp đông, tây hợp tây; bảng của cung Cấn', () {
    for (final a in Cung.values) {
      for (final b in Cung.values) {
        expect(houseStarOf(a, b), houseStarOf(b, a));
        expect(houseStarOf(a, b).isGood, a.isEast == b.isEast);
      }
      expect({
        ...goodDirectionsOf(a),
        ...badDirectionsOf(a),
      }, Direction.values.toSet());
    }
    expect(goodDirectionsOf(Cung.can), [
      Direction.tayNam,
      Direction.tayBac,
      Direction.tay,
      Direction.dongBac,
    ]);
    expect(houseStarOf(Cung.can, Cung.kham), HouseStar.nguQuy);
    expect(houseStarOf(Cung.can, Cung.ton), HouseStar.tuyetMenh);
    expect(houseStarOf(Cung.can, Cung.chan), HouseStar.lucSat);
    expect(houseStarOf(Cung.can, Cung.ly), HouseStar.hoaHai);
  });

  test('Con giáp và thiên can: hợp, xung, hại', () {
    Set<Chi> all(bool Function(Chi, Chi) test, Chi of) => {
      for (final c in Chi.values)
        if (test(of, c)) c,
    };
    expect(all(isTamHop, Chi.ngo), {Chi.dan, Chi.tuat});
    expect(all(isLucHop, Chi.ngo), {Chi.mui});
    expect(all(isXung, Chi.ngo), {Chi.ty});
    expect(all(isLucHai, Chi.ngo), {Chi.suu});
    expect(all(isSameClashGroup, Chi.ngo), {Chi.mao, Chi.dau});
    expect(all(isLucHop, Chi.ty), {Chi.suu});
    expect(all(isLucHop, Chi.ti), {Chi.than});
    expect(all(isLucHai, Chi.hoi), {Chi.than});
    for (final (a, b) in [
      (Can.giap, Can.ky),
      (Can.at, Can.canh),
      (Can.binh, Can.tan),
      (Can.dinh, Can.nham),
      (Can.mau, Can.quy),
    ]) {
      expect(isCanHop(a, b) && isCanHop(b, a), isTrue);
    }
    for (final (a, b) in [
      (Can.giap, Can.canh),
      (Can.at, Can.tan),
      (Can.binh, Can.nham),
      (Can.dinh, Can.quy),
    ]) {
      expect(isCanXung(a, b) && isCanXung(b, a), isTrue);
    }
    expect(
      Can.values.any((c) => isCanXung(Can.mau, c) || isCanXung(Can.ky, c)),
      isFalse,
    );
    expect(generates(NguHanh.tho, NguHanh.kim), isTrue);
    expect(generates(NguHanh.thuy, NguHanh.moc), isTrue);
    expect(overcomes(NguHanh.thuy, NguHanh.hoa), isTrue);
    expect(overcomes(NguHanh.kim, NguHanh.moc), isTrue);
  });

  test('Vận hạn của năm theo tuổi ta', () {
    expect(
      [
        for (var a = 19; a <= 37; a++)
          if (isKimLau(a)) a,
      ],
      [19, 21, 24, 26, 28, 30, 33, 35, 37],
    );
    expect(hoangOcOf(10), HoangOc.nhatCat);
    expect(hoangOcOf(37), HoangOc.tuTanTai);
    expect(hoangOcOf(38), HoangOc.nguThoTu);
    expect(hoangOcOf(70), HoangOc.nhatCat);
    Set<Chi> tamTai(Chi birth) => {
      for (final c in Chi.values)
        if (isTamTai(birth, c)) c,
    };
    for (final (births, years) in [
      ([Chi.than, Chi.ty, Chi.thin], {Chi.dan, Chi.mao, Chi.thin}),
      ([Chi.dan, Chi.ngo, Chi.tuat], {Chi.than, Chi.dau, Chi.tuat}),
      ([Chi.hoi, Chi.mao, Chi.mui], {Chi.ti, Chi.ngo, Chi.mui}),
      ([Chi.ti, Chi.dau, Chi.suu], {Chi.hoi, Chi.ty, Chi.suu}),
    ]) {
      for (final birth in births) {
        expect(tamTai(birth), years);
      }
    }
    expect(yearStarOf(37, male: true), YearStar.laHau);
    expect(yearStarOf(37, male: false), YearStar.keDo);
    expect(yearStarOf(27, male: true), YearStar.mocDuc);
    expect(yearStarOf(27, male: false), YearStar.thuyDieu);
  });

  test('Ngày khai trương tháng 1/2027 cho tuổi Ngọ', () {
    final from = DateTime.utc(2027);
    final to = DateTime.utc(2027, 1, 31);
    // 12/1 là mùng 5, 20/1 là 13 âm: đúng trực nhưng là ngày kiêng.
    expect(goodDays(Occasion.khaiTruong, from, to, chi: Chi.ngo), [
      DateTime.utc(2027, 1, 6),
      DateTime.utc(2027, 1, 8),
      DateTime.utc(2027, 1, 24),
    ]);
  });

  test('Ngày tìm được luôn hoàng đạo, không kiêng, không xung', () {
    for (final occasion in Occasion.values) {
      final days = goodDays(
        occasion,
        DateTime.utc(2027),
        DateTime.utc(2027, 12, 31),
        chi: Chi.ty,
      );
      expect(days.length, greaterThan(12), reason: occasion.name);
      for (final day in days) {
        expect(occasion.truc, contains(trucOf(day)));
        expect(daySpiritOf(day).isHoangDao, isTrue);
        expect(canChiOfDay(day).$2, isNot(Chi.ngo));
        final lunar = solarToLunar(day);
        expect(isTamNuong(lunar) || isNguyetKy(lunar), isFalse);
      }
    }
  });

  test('Tên nào cũng có chữ trong file ngôn ngữ', () {
    final l10n = lookupL10n(const Locale('vi'));
    expect([
      for (final v in NapAm.values) l10n.napAmMeaning(v.name),
      for (final v in NguHanh.values) l10n.element(v.name),
      for (final v in Cung.values) l10n.cung(v.name),
      for (final v in Direction.values) l10n.direction(v.name),
      for (final v in HouseStar.values) l10n.houseStar(v.name),
      for (final v in YearStar.values) l10n.yearStar(v.name),
      for (final v in Occasion.values) l10n.occasion(v.name),
    ], everyElement(isNotEmpty));
  });

  test('Màu: hành sinh ra mệnh thì hợp, hành khắc mệnh thì tránh', () {
    for (final element in NguHanh.values) {
      expect(generates(motherOf(element), element), isTrue);
      expect(overcomes(foeOf(element), element), isTrue);
    }
    expect(motherOf(NguHanh.tho), NguHanh.hoa);
    expect(foeOf(NguHanh.tho), NguHanh.moc);
  });

  test('Lục hại đủ sáu cặp', () {
    for (final (a, b) in [
      (Chi.ty, Chi.mui),
      (Chi.suu, Chi.ngo),
      (Chi.dan, Chi.ti),
      (Chi.mao, Chi.thin),
      (Chi.than, Chi.hoi),
      (Chi.dau, Chi.tuat),
    ]) {
      expect(isLucHai(a, b) && isLucHai(b, a), isTrue, reason: '$a $b');
    }
  });

  test('Năm cưới: xét tuổi cô dâu, đủ tuổi kết hôn', () {
    final bride = Person(birth: DateTime.utc(1993, 8, 20), male: false);
    expect(weddingYears(bride, man, 2026), [2026, 2028, 2030]);
    final young = Person(birth: DateTime.utc(2008, 8, 20), male: true);
    expect(weddingYears(bride, young, 2026), [2028, 2030]);
  });

  test('Năm sinh con: không khắc mệnh, không xung hại, không quá tuổi', () {
    final mother = Person(birth: DateTime.utc(1993, 8, 20), male: false);
    final years = childYears(mother, man, 2026, count: 13);
    expect(years, isNotEmpty);
    for (final year in years) {
      final (can, chi) = canChiOfYear(year);
      final element = elementOf(napAmOf((can, chi)));
      for (final parent in [mother, man]) {
        expect(overcomes(parent.element, element), isFalse);
        expect(overcomes(element, parent.element), isFalse);
        expect(isXung(parent.chi, chi), isFalse);
        expect(isLucHai(parent.chi, chi), isFalse);
      }
    }
    expect(childYears(mother, man, 2039), isEmpty);
  });

  test('Giờ tốt ban ngày bỏ giờ xung tuổi', () {
    final day = DateTime.utc(2026, 12, 25);
    for (final hour in dayHours(day)) {
      expect(luckyHoursOf(day), contains(hour));
      expect(hoursOf(hour).$1, inInclusiveRange(5, 17));
    }
    for (final chi in Chi.values) {
      expect(dayHours(day, chi: chi).any((h) => isXung(chi, h)), isFalse);
    }
  });
}
