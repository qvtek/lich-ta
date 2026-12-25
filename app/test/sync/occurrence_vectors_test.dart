import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/database.dart';
import 'package:lichta/data/occurrence.dart';
import 'package:lichta/sync/sync_item.dart';

/// Bảng đáp án để máy chủ tính ngày lặp giống app. Đổi cách tính ở app thì sinh
/// lại bằng `UPDATE_VECTORS=1 flutter test test/sync/occurrence_vectors_test.dart`
/// rồi chạy test của máy chủ.
///
/// Giờ được chọn để ngày không đổi dù máy chạy test ở UTC hay giờ Việt Nam.
void main() {
  final file = File('../shared/occurrence-test-vectors.json');

  Map<String, Object?> event(
    String title,
    String start,
    String end, {
    bool allDay = true,
    String timezone = 'Asia/Ho_Chi_Minh',
    String? rrule,
    int? lunarDay,
    int? lunarMonth,
    bool leap = false,
    bool includeLeap = false,
    String? until,
  }) => {
    'id': title,
    'title': title,
    'note': '',
    'location': '',
    'startAt': start,
    'endAt': end,
    'allDay': allDay,
    'timezone': timezone,
    'calendarId': 'default',
    'recurrenceType': rrule != null
        ? 'solar'
        : lunarDay != null
        ? 'lunar'
        : 'none',
    'rrule': rrule == null ? null : 'RRULE:$rrule',
    'lunarDay': lunarDay,
    'lunarMonth': lunarMonth,
    'lunarLeap': lunarDay == null ? null : leap,
    'lunarFreq': lunarDay == null
        ? null
        : lunarMonth == null
        ? 'monthly'
        : 'yearly',
    'lunarIncludeLeap': includeLeap,
    'lunarUntil': until,
    'createdAt': '2026-01-01T00:00:00.000Z',
  };

  String day(int y, int m, int d) => DateTime.utc(y, m, d).toIso8601String();

  Map<String, Object?> lunar(
    String title,
    int y,
    int m,
    int d,
    int lunarDay,
    int? lunarMonth, {
    bool leap = false,
    bool includeLeap = false,
    String? until,
  }) => event(
    title,
    day(y, m, d),
    day(y, m, d + 1),
    lunarDay: lunarDay,
    lunarMonth: lunarMonth,
    leap: leap,
    includeLeap: includeLeap,
    until: until,
  );

  Map<String, Object?> solar(String title, int y, int m, int d, String rule) =>
      event(title, day(y, m, d), day(y, m, d + 1), rrule: rule);

  final meeting = event(
    'Họp có lần sửa riêng',
    '2026-12-07T02:00:00.000Z',
    '2026-12-07T03:30:00.000Z',
    allDay: false,
    rrule: 'FREQ=WEEKLY;BYDAY=MO,TH',
  );
  Map<String, Object?> change(int d, Map<String, Object?> values) => {
    'eventId': meeting['id'],
    'originalDate': day(2026, 12, d),
    'cancelled': false,
    'title': null,
    'note': null,
    'location': null,
    'startAt': null,
    'endAt': null,
    'allDay': null,
    ...values,
  };

  final cases =
      <(Map<String, Object?>, List<Map<String, Object?>>, String, String)>[
        (
          event('Một lần, ba ngày', day(2026, 12, 30), day(2027, 1, 2)),
          [],
          '2027-01-01',
          '2027-01-31',
        ),
        (
          event('Ngoài khoảng', day(2026, 12, 30), day(2027, 1, 1)),
          [],
          '2027-01-01',
          '2027-01-31',
        ),
        (
          solar(
            'Hằng ngày, có ngày cuối',
            2026,
            12,
            28,
            'FREQ=DAILY;UNTIL=20270103T235959Z',
          ),
          [],
          '2026-12-01',
          '2027-01-31',
        ),
        (
          solar(
            'Hai tuần một lần',
            2026,
            12,
            25,
            'FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,FR',
          ),
          [],
          '2026-12-01',
          '2027-03-31',
        ),
        (
          solar(
            'Ngày 31 hằng tháng',
            2026,
            12,
            31,
            'FREQ=MONTHLY;BYMONTHDAY=28,29,30,31;BYSETPOS=-1',
          ),
          [],
          '2027-01-01',
          '2028-03-31',
        ),
        (
          solar('Thứ Sáu cuối tháng', 2026, 12, 25, 'FREQ=MONTHLY;BYDAY=-1FR'),
          [],
          '2026-12-01',
          '2027-12-31',
        ),
        (
          solar('Năm lần rồi thôi', 2026, 12, 25, 'FREQ=MONTHLY;COUNT=5'),
          [],
          '2027-02-01',
          '2027-12-31',
        ),
        (
          solar('Sinh nhật', 1984, 5, 12, 'FREQ=YEARLY'),
          [],
          '2026-01-01',
          '2030-12-31',
        ),
        (
          solar(
            'Sinh nhật 29/2',
            2024,
            2,
            29,
            'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=28,29;BYSETPOS=-1',
          ),
          [],
          '2026-01-01',
          '2032-12-31',
        ),
        (lunar('Giỗ', 2020, 12, 31, 17, 11), [], '2021-01-01', '2036-12-31'),
        (
          lunar('Giỗ ngày 30', 2020, 2, 22, 30, 1),
          [],
          '2020-01-01',
          '2036-12-31',
        ),
        (
          lunar('Giỗ tháng 6, bỏ tháng nhuận', 2020, 8, 4, 15, 6),
          [],
          '2024-01-01',
          '2037-12-31',
        ),
        (
          lunar(
            'Giỗ tháng 6, cả tháng nhuận',
            2020,
            8,
            4,
            15,
            6,
            includeLeap: true,
          ),
          [],
          '2024-01-01',
          '2037-12-31',
        ),
        (
          lunar('Mất trong tháng 6 nhuận', 2025, 7, 25, 1, 6, leap: true),
          [],
          '2025-01-01',
          '2045-12-31',
        ),
        (lunar('Rằm', 2025, 1, 14, 15, null), [], '2025-01-01', '2026-03-31'),
        (
          lunar(
            'Ba mươi hằng tháng, có ngày cuối',
            2026,
            1,
            18,
            30,
            null,
            until: day(2026, 10, 10),
          ),
          [],
          '2026-01-01',
          '2027-03-31',
        ),
        (
          event(
            'Họp ở New York',
            '2026-10-20T00:30:00.000Z',
            '2026-10-20T01:30:00.000Z',
            allDay: false,
            timezone: 'America/New_York',
            rrule: 'FREQ=WEEKLY;BYDAY=MO',
          ),
          [],
          '2026-10-01',
          '2026-12-31',
        ),
        (
          meeting,
          [
            change(10, {'cancelled': true}),
            change(14, {'title': 'Họp tổng kết', 'location': 'Phòng 2'}),
            change(17, {
              'startAt': '2027-01-05T02:00:00.000Z',
              'endAt': '2027-01-05T04:00:00.000Z',
              'allDay': false,
            }),
            change(21, {
              'startAt': day(2026, 12, 22),
              'endAt': day(2026, 12, 23),
              'allDay': true,
            }),
          ],
          '2026-12-10',
          '2027-01-07',
        ),
      ];

  test('Khớp bảng đáp án dùng chung với máy chủ', () {
    SyncItem item(SyncKind kind, String id, Map<String, Object?> data) =>
        SyncItem(
          kind: kind,
          id: id,
          updatedAt: DateTime.utc(2026),
          deletedAt: null,
          data: data,
        );
    final rows = [
      for (final (event, changes, from, to) in cases)
        {
          'event': event,
          'exceptions': changes,
          'from': from,
          'to': to,
          'result': [
            for (final o in expandEvent(
              item(SyncKind.event, event['id']! as String, event).toRow()
                  as Event,
              [
                for (final c in changes)
                  item(SyncKind.exception, '', c).toRow() as EventException,
              ],
              DateTime.parse('${from}T00:00:00Z'),
              DateTime.parse('${to}T00:00:00Z'),
            ))
              [
                o.originalDay.toIso8601String().substring(0, 10),
                o.startAt.toIso8601String(),
                o.endAt.toIso8601String(),
                o.allDay,
                o.title,
                o.location,
              ],
          ],
        },
    ];
    final text = '[\n${rows.map(jsonEncode).join(',\n')}\n]\n';
    if (Platform.environment['UPDATE_VECTORS'] == '1') {
      file.writeAsStringSync(text);
    }
    expect(jsonDecode(file.readAsStringSync()), jsonDecode(text));
    expect(rows.where((r) => (r['result']! as List).isEmpty), hasLength(1));
  });
}
