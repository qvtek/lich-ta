import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/calendar/time_layout.dart';

void main() {
  final day = DateTime.utc(2026, 12, 25);

  test('Phần của mục nằm trong ngày', () {
    DateTime at(int d, int h, [int m = 0]) => DateTime(2026, 12, d, h, m);
    expect(minutesOn(day, at(25, 9), at(25, 10, 30)), (start: 540, end: 630));
    // Qua đêm thì cắt ở nửa đêm.
    expect(minutesOn(day, at(24, 22), at(25, 2)), (start: 0, end: 120));
    expect(minutesOn(day, at(25, 22), at(26, 2)), (start: 1320, end: 1440));
    // Mục không có độ dài vẫn đủ cao, kể cả sát nửa đêm.
    expect(minutesOn(day, at(25, 9), at(25, 9)), (start: 540, end: 570));
    expect(minutesOn(day, at(25, 23, 50), at(25, 23, 50)), (
      start: 1410,
      end: 1440,
    ));
  });

  test('Trùng giờ thì chia cột, không trùng thì rộng hết', () {
    expect(layoutLanes([]), isEmpty);
    expect(
      layoutLanes([
        (start: 600, end: 660), // nối tiếp mục thứ ba, dùng lại cột 1
        (start: 540, end: 700),
        (start: 540, end: 600),
        (start: 700, end: 760),
      ]),
      [
        (lane: 1, lanes: 2),
        (lane: 0, lanes: 2),
        (lane: 1, lanes: 2),
        (lane: 0, lanes: 1),
      ],
    );
  });
}
