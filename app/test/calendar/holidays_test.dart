import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/calendar/holidays.dart';

void main() {
  test('Lễ dương và lễ âm', () {
    expect(holidaysOn(DateTime.utc(2026, 12, 25)), [Holiday.christmas]);
    expect(holidaysOn(DateTime.utc(2026, 2, 17)), [Holiday.tet1]);
    expect(holidaysOn(DateTime.utc(2026, 4, 26)), [Holiday.hungKings]);
    expect(holidaysOn(DateTime.utc(2026, 12, 24)), isEmpty);
  });

  test('Giao thừa đúng cả tháng chạp thiếu lẫn đủ', () {
    // Chạp Ất Tỵ có 29 ngày, chạp Quý Mão có 30 ngày.
    expect(holidaysOn(DateTime.utc(2026, 2, 16)), [Holiday.newYearsEve]);
    expect(holidaysOn(DateTime.utc(2024, 2, 9)), [Holiday.newYearsEve]);
  });

  test('Tháng nhuận không lặp lại ngày lễ', () {
    // 06/06/2020 là rằm tháng 4 nhuận, 07/05/2020 là rằm tháng 4 thường.
    expect(holidaysOn(DateTime.utc(2020, 5, 7)), [Holiday.vesak]);
    expect(holidaysOn(DateTime.utc(2020, 6, 6)), isEmpty);
  });

  test('Ngày Văn hóa Việt Nam chỉ có từ 2026', () {
    expect(holidaysOn(DateTime.utc(2025, 11, 24)), isEmpty);
    expect(holidaysOn(DateTime.utc(2026, 11, 24)), [Holiday.cultureDay]);
  });
}
