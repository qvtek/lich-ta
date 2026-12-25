import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/database.dart';
import 'package:lichta/data/days.dart';
import 'package:lichta/data/occurrence.dart';
import 'package:lichta/data/planner_data.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/planner/repeat_section.dart';
import 'package:lichta/recurrence/recurrence.dart';
import 'package:lichta/transfer/ics_reader.dart';
import 'package:lichta/transfer/ics_writer.dart';

import '../data/test_database.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25, 2);

  IcsResult read(
    String body, {
    String head = '',
    String tz = 'Asia/Ho_Chi_Minh',
  }) => readIcs(
    ['BEGIN:VCALENDAR\r\n$head$body\r\nEND:VCALENDAR'],
    timezone: tz,
    now: now,
  );
  String event(String lines) => 'BEGIN:VEVENT\r\n$lines\r\nEND:VEVENT';

  List<Occurrence> between(PlannerData d, DateTime a, DateTime b) => [
    for (final e in d.events)
      ...expandEvent(
        e,
        [
          for (final x in d.exceptions)
            if (x.eventId == e.id) x,
        ],
        a,
        b,
      ),
  ];

  group('Đọc file kiểu Google Lịch', () {
    const google =
        'PRODID:-//Google Inc//Google Calendar 70.9054//EN\r\n'
        'X-WR-CALNAME:Lịch mẫu\r\nX-WR-TIMEZONE:Asia/Ho_Chi_Minh\r\n';

    test('Một lần, giờ UTC, chữ đặc biệt, dòng gãy, HTML', () {
      final r = read(
        event(
          'DTSTART:20261225T030000Z\r\nDTEND:20261225T040000Z\r\n'
          'UID:abc@google.com\r\nSUMMARY:Họp\\, nhóm\\; A\r\n'
          'LOCATION:Quán cà \r\n phê\r\n'
          'DESCRIPTION:Mang <b>sổ</b><br>và bút &amp\\; giấy\r\nSTATUS:CONFIRMED',
        ),
        head: google,
      );
      final e = r.data.events.single;
      expect(r.failed, 0);
      expect(e.title, 'Họp, nhóm; A');
      expect(e.location, 'Quán cà phê');
      expect(e.note, 'Mang sổ\nvà bút & giấy');
      expect(e.startAt, DateTime.utc(2026, 12, 25, 3));
      expect(e.timezone, 'Asia/Ho_Chi_Minh');
    });

    test('Cả ngày, nhiều ngày', () {
      final e = read(
        event(
          'DTSTART;VALUE=DATE:20261230\r\nDTEND;VALUE=DATE:20270102\r\n'
          'UID:a\r\nSUMMARY:Về quê',
        ),
      ).data.events.single;
      expect(e.allDay, isTrue);
      final o = Occurrence.base(e);
      expect(
        (o.firstDay, o.lastDay),
        (DateTime.utc(2026, 12, 30), DateTime.utc(2027, 1, 1)),
      );
    });

    test('Lặp tuần có múi giờ, ngày bỏ, lần dời, hạn UTC', () {
      final d = read(
        [
          event(
            'DTSTART;TZID=Asia/Ho_Chi_Minh:20261207T070000\r\n'
            'DTEND;TZID=Asia/Ho_Chi_Minh:20261207T080000\r\n'
            // 23:59:59 ngày 28/12 giờ Việt Nam.
            'RRULE:FREQ=WEEKLY;WKST=MO;UNTIL=20261228T165959Z;BYDAY=MO\r\n'
            'EXDATE;TZID=Asia/Ho_Chi_Minh:20261214T070000\r\n'
            'UID:w@google.com\r\nSUMMARY:Bơi',
          ),
          event(
            'DTSTART;TZID=Asia/Ho_Chi_Minh:20261222T170000\r\n'
            'DTEND;TZID=Asia/Ho_Chi_Minh:20261222T180000\r\n'
            'RECURRENCE-ID;TZID=Asia/Ho_Chi_Minh:20261221T070000\r\n'
            'UID:w@google.com\r\nSUMMARY:Bơi bù',
          ),
        ].join('\r\n'),
        head: google,
      ).data;
      expect(d.events.single.rrule, contains('UNTIL=20261228T235959Z'));
      final all = between(d, DateTime.utc(2026, 12), DateTime.utc(2027, 2));
      expect(
        {for (final o in all) o.startAt: o.title},
        {
          DateTime.utc(2026, 12, 7): 'Bơi',
          DateTime.utc(2026, 12, 28): 'Bơi',
          DateTime.utc(2026, 12, 22, 10): 'Bơi bù',
        },
      );
      // Giao diện sửa được như sự kiện tạo trong app.
      final choice = RepeatChoice.from(
        d.events.single.recurrence,
        DateTime.utc(2026, 12, 7),
      );
      expect(choice.kind, RepeatKind.weekly);
    });

    test('Quy tắc phức tạp: tính đúng và không bị sửa mất', () {
      for (final (rule, days) in [
        ('FREQ=WEEKLY;INTERVAL=2;BYDAY=MO', [7, 21]),
        ('FREQ=DAILY;COUNT=3', [7, 8, 9]),
        ('FREQ=MONTHLY;BYDAY=1MO', [7]),
      ]) {
        final d = read(
          event(
            'DTSTART;VALUE=DATE:20261207\r\nRRULE:$rule\r\nUID:x\r\nSUMMARY:X',
          ),
        ).data;
        final all = between(
          d,
          DateTime.utc(2026, 12),
          DateTime.utc(2026, 12, 31),
        );
        expect(all.map((o) => o.firstDay.day), days, reason: rule);
        final choice = RepeatChoice.from(
          d.events.single.recurrence,
          DateTime.utc(2026, 12, 7),
        );
        expect(choice.kind, RepeatKind.custom, reason: rule);
        expect(
          (choice.recurrence! as SolarRecurrence).rrule,
          d.events.single.rrule,
        );
      }
    });

    test('Lời nhắc, độ dài, công việc', () {
      final d = read(
        '${event('DTSTART:20261225T030000Z\r\nDURATION:PT1H30M\r\nUID:a\r\n'
        'SUMMARY:A\r\nBEGIN:VALARM\r\nACTION:DISPLAY\r\nTRIGGER:-P0DT0H30M0S\r\n'
        'END:VALARM')}\r\n'
        'BEGIN:VTODO\r\nUID:t\r\nSUMMARY:Việc\r\nDUE;VALUE=DATE:20261226\r\n'
        'PRIORITY:1\r\nSTATUS:COMPLETED\r\nEND:VTODO',
      ).data;
      expect(d.events.single.endAt, DateTime.utc(2026, 12, 25, 4, 30));
      expect(d.reminders.single.minutesBefore, 30);
      final t = d.tasks.single;
      expect(
        (t.dueAt, t.dueAllDay, t.priority),
        (DateTime.utc(2026, 12, 26), true, 1),
      );
      expect(t.doneAt, isNotNull);
    });

    test('Múi giờ lạ, kiểu Outlook, giờ không ghi múi giờ', () {
      DateTime start(String tzid, {String head = ''}) => read(
        event('DTSTART;TZID=$tzid:20261225T100000\r\nUID:a\r\nSUMMARY:A'),
        head: head,
      ).data.events.single.startAt;
      final ten = DateTime.utc(2026, 12, 25, 3);
      expect(start('SE Asia Standard Time'), ten);
      expect(start('"/mozilla.org/2005/Asia/Ho_Chi_Minh"'), ten);
      expect(
        start(
          'Giờ riêng',
          head:
              'BEGIN:VTIMEZONE\r\nTZID:Giờ riêng\r\nBEGIN:STANDARD\r\n'
              'TZOFFSETTO:+0900\r\nEND:STANDARD\r\nEND:VTIMEZONE\r\n',
        ),
        DateTime.utc(2026, 12, 25, 1),
      );
      final floating = read(
        event('DTSTART:20261225T100000\r\nUID:a\r\nSUMMARY:A'),
        tz: 'America/New_York',
      ).data.events.single;
      expect(floating.startAt, DateTime.utc(2026, 12, 25, 15));
    });

    test('Mục hỏng không làm hỏng cả file', () {
      final r = read(
        [
          event('DTSTART:hôm nay\r\nUID:a\r\nSUMMARY:Sai'),
          event('UID:b\r\nSUMMARY:Thiếu giờ'),
          event('DTSTART:20261225T030000Z\r\nUID:c\r\nSUMMARY:Đúng'),
          event(
            'DTSTART:20261225T030000Z\r\nRRULE:FREQ=HOURLY\r\nUID:d\r\n'
            'SUMMARY:Mỗi giờ',
          ),
          event('DTSTART:20261225T030000Z\r\nSTATUS:CANCELLED\r\nUID:e'),
          event(
            'DTSTART;VALUE=DATE:16040315\r\nRRULE:FREQ=YEARLY\r\nUID:f\r\n'
            'SUMMARY:Sinh nhật',
          ),
        ].join('\r\n'),
      );
      expect(r.failed, 2);
      expect(r.simplified, 1);
      expect(r.data.events.map((e) => e.title), [
        'Đúng',
        'Mỗi giờ',
        'Sinh nhật',
      ]);
      expect(r.data.events.last.startAt, DateTime.utc(1904, 3, 15));
    });
  });

  group('Xuất rồi nhập lại', () {
    late AppDatabase db;
    late PlannerRepository repo;
    setUp(() {
      db = testDatabase();
      repo = PlannerRepository(
        db,
        timezone: () async => 'America/New_York',
        now: () => now,
      );
    });
    tearDown(() => db.close());

    Future<(String, PlannerData)> roundTrip() async {
      final text = writeIcs(await repo.transfer.readAll(), now: now);
      return (
        text,
        readIcs([text], timezone: 'America/New_York', now: now).data,
      );
    }

    test('Giữ nguyên id, chữ, lời nhắc; dòng không quá 75 byte', () async {
      await repo.saveEvent(
        EventDraft.timed(
          title: 'Họp; với, "sếp" \\ 100%',
          start: DateTime.utc(2026, 12, 25, 3),
          end: DateTime.utc(2026, 12, 25, 4),
          note: 'Dòng một\nDòng hai ${'dài ' * 40}cuối',
          reminders: [0, 15],
        ),
      );
      await repo.saveTask(
        TaskDraft(
          title: 'Việc',
          due: DateTime.utc(2026, 12, 26),
          important: true,
          reminders: [-480],
        ),
      );
      final before = await repo.transfer.readAll();
      final (text, after) = await roundTrip();
      for (final line in text.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75));
      }
      expect(after.events.single.id, before.events.single.id);
      expect(after.events.single.title, before.events.single.title);
      expect(after.events.single.note, before.events.single.note);
      expect(after.tasks.single.id, before.tasks.single.id);
      expect(after.tasks.single.priority, 1);
      expect(after.reminders.map((r) => r.minutesBefore), [0, 15, -480]);
    });

    test('Lặp qua lúc đổi giờ mùa hè, có lần bỏ và lần sửa', () async {
      await repo.saveEvent(
        EventDraft.timed(
          title: 'Gọi về nhà',
          // 8 giờ sáng ở New York, trước ngày đổi giờ 14/03/2027.
          start: DateTime.utc(2027, 3, 12, 13),
          end: DateTime.utc(2027, 3, 12, 14),
          recurrence: SolarRecurrence.simple(
            SolarFrequency.daily,
            until: DateTime.utc(2027, 3, 17),
          ),
        ),
      );
      final from = DateTime.utc(2027, 3);
      final to = DateTime.utc(2027, 4);
      var all = await repo.occurrences(from, to);
      await repo.setOccurrenceCancelled(all[1], true);
      await repo.saveOccurrence(
        all[3],
        EventDraft.timed(
          title: 'Gọi muộn',
          start: DateTime.utc(2027, 3, 15, 20),
          end: DateTime.utc(2027, 3, 15, 21),
        ),
      );
      all = await repo.occurrences(from, to);
      final (text, after) = await roundTrip();
      expect(text, contains('BEGIN:DAYLIGHT'));
      expect(text, contains('UNTIL=20270318T035959Z'));
      expect(
        {for (final o in between(after, from, to)) (o.startAt, o.title)},
        {for (final o in all) (o.startAt, o.title)},
      );
    });

    test('Giỗ: app khác thấy từng ngày, Lịch Ta giữ quy tắc âm', () async {
      await repo.saveEvent(
        EventDraft.allDay(
          title: 'Giỗ',
          firstDay: DateTime.utc(2026, 4, 26),
          lastDay: DateTime.utc(2026, 4, 26),
          recurrence: const LunarRecurrence.yearly(
            day: 10,
            month: 3,
            includeLeap: true,
          ),
        ),
      );
      final (text, after) = await roundTrip();
      expect(text, contains('DTSTART;VALUE=DATE:20260426'));
      expect(text, contains('DTSTART;VALUE=DATE:20270416'));
      expect(text, contains('DTSTART;VALUE=DATE:2036'));
      expect(text, isNot(contains('DTSTART;VALUE=DATE:2037')));
      final e = after.events.single;
      expect((e.lunarDay, e.lunarMonth, e.lunarIncludeLeap), (10, 3, true));
      expect(e.recurrenceType, RecurrenceType.lunar);
    });

    test('Nhập hai lần không nhân đôi, giữ bản đã sửa trong máy', () async {
      final d = read(
        event('DTSTART:20261225T030000Z\r\nUID:a\r\nSUMMARY:Từ file'),
      ).data;
      expect(await repo.transfer.addNew(d), (added: 1, existing: 0));
      final id = d.events.single.id;
      await repo.saveEvent(
        EventDraft.allDay(
          title: 'Đã sửa',
          firstDay: dayOf(now),
          lastDay: dayOf(now),
          reminders: [-480],
        ),
        id: id,
      );
      expect(await repo.transfer.addNew(d), (added: 0, existing: 1));
      expect((await db.select(db.events).getSingle()).title, 'Đã sửa');
      // Đã xoá thì nhập lại sẽ lấy về.
      await repo.setEventDeleted(id, true);
      expect(await repo.transfer.addNew(d), (added: 1, existing: 0));
      expect((await db.select(db.events).getSingle()).title, 'Từ file');
      expect(await repo.remindersOf(ReminderOwner.event, id), isEmpty);
    });
  });
}
