import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/database.dart';
import 'package:lichta/data/days.dart';
import 'package:lichta/data/occurrence.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/recurrence/recurrence.dart';

import 'test_database.dart';

void main() {
  late AppDatabase db;
  late PlannerRepository repo;
  setUp(() {
    db = testDatabase();
    repo = PlannerRepository(db, timezone: () async => 'Asia/Ho_Chi_Minh');
  });
  tearDown(() => db.close());

  final day = DateTime.utc(2026, 12, 25);
  Future<List<Occurrence>> between(DateTime a, DateTime b) =>
      repo.watchOccurrences(a, b).first;
  EventDraft daily(String title, {DateTime? until}) => EventDraft.allDay(
    title: title,
    firstDay: day,
    lastDay: day,
    recurrence: SolarRecurrence.simple(SolarFrequency.daily, until: until),
  );

  test('Giỗ lưu quy tắc âm lịch, đọc lại đúng', () async {
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Giỗ',
        firstDay: DateTime.utc(2026, 4, 26),
        lastDay: DateTime.utc(2026, 4, 26),
        recurrence: LunarRecurrence.yearly(
          day: 10,
          month: 3,
          until: DateTime.utc(2028, 1, 1),
        ),
      ),
    );
    final row = await db.select(db.events).getSingle();
    expect(row.recurrenceType, RecurrenceType.lunar);
    expect((row.lunarDay, row.lunarMonth, row.lunarLeap), (10, 3, false));
    final all = await between(DateTime.utc(2026), DateTime.utc(2030));
    expect(all.map((o) => o.firstDay), [
      DateTime.utc(2026, 4, 26),
      DateTime.utc(2027, 4, 16),
    ]);
  });

  test('Sửa riêng, dời và bỏ một lần, hoàn tác', () async {
    await repo.saveEvent(daily('Tập'));
    var week = await between(day, addDays(day, 3));
    expect(week, hasLength(4));

    await repo.setOccurrenceCancelled(week[1], true);
    await repo.saveOccurrence(
      week[2],
      EventDraft.allDay(
        title: 'Tập bù',
        firstDay: addDays(day, 40),
        lastDay: addDays(day, 40),
      ),
    );
    week = await between(day, addDays(day, 3));
    expect(week.map((o) => o.firstDay), [day, addDays(day, 3)]);
    final moved = await between(addDays(day, 40), addDays(day, 40));
    expect(moved.map((o) => o.title), ['Tập', 'Tập bù']);
    expect(moved.last.originalDay, addDays(day, 2));

    // Đổi tên mọi lần thì giữ các lần đã bỏ và đã sửa riêng.
    await repo.saveEvent(daily('Chạy bộ'), id: week.first.event.id);
    week = await between(day, addDays(day, 3));
    expect(week.map((o) => o.title), ['Chạy bộ', 'Chạy bộ']);

    final cancelled = Occurrence(
      event: week.first.event,
      originalDay: addDays(day, 1),
      title: '',
      note: '',
      location: '',
      allDay: true,
      startAt: day,
      endAt: day,
    );
    await repo.setOccurrenceCancelled(cancelled, false);
    expect(await between(day, addDays(day, 3)), hasLength(3));
  });

  test('Chỉ đổi tên một lần thì giờ vẫn theo bản gốc', () async {
    // 2 giờ UTC là 9 giờ sáng Việt Nam, 7 giờ UTC là 14 giờ.
    EventDraft at(int utcHour, String title) => EventDraft.timed(
      title: title,
      start: DateTime.utc(2026, 12, 25, utcHour),
      end: DateTime.utc(2026, 12, 25, utcHour + 1),
      recurrence: SolarRecurrence.simple(SolarFrequency.daily),
    );
    await repo.saveEvent(at(2, 'Họp'));
    final second = (await between(
      day,
      addDays(day, 3),
    )).singleWhere((o) => o.originalDay == addDays(day, 1));
    await repo.saveOccurrence(
      second,
      EventDraft.timed(
        title: 'Họp tổng kết',
        start: second.startAt,
        end: second.endAt,
      ),
    );
    await repo.saveEvent(at(7, 'Họp'), id: second.event.id);
    final after = (await between(
      day,
      addDays(day, 3),
    )).singleWhere((o) => o.originalDay == addDays(day, 1));
    expect(after.title, 'Họp tổng kết');
    expect(after.startAt, DateTime.utc(2026, 12, 26, 7));
  });

  test('Đổi quy tắc lặp thì bỏ các lần sửa riêng', () async {
    await repo.saveEvent(daily('Tập'));
    final first = (await between(day, day)).single;
    await repo.setOccurrenceCancelled(first, true);
    expect(await between(day, day), isEmpty);
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Tập',
        firstDay: day,
        lastDay: day,
        recurrence: SolarRecurrence.simple(SolarFrequency.weekly),
      ),
      id: first.event.id,
    );
    expect(await between(day, day), hasLength(1));
  });

  test('Sự kiện lặp nhiều ngày hiện ở mọi ngày nó chạm tới', () async {
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Lễ hội',
        firstDay: day,
        lastDay: addDays(day, 4),
        recurrence: SolarRecurrence.simple(SolarFrequency.yearly),
      ),
    );
    final d = DateTime.utc(2028, 12, 29);
    expect(await between(d, d), hasLength(1));
    expect(await between(addDays(d, 1), addDays(d, 1)), isEmpty);
  });

  test('Giữ giờ trên đồng hồ ở múi giờ gốc khi đổi giờ mùa hè', () async {
    repo = PlannerRepository(db, timezone: () async => 'America/New_York');
    // 9 giờ sáng New York: mùa đông là 14 giờ UTC, mùa hè là 13 giờ UTC.
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Họp',
        start: DateTime.utc(2027, 3, 13, 14),
        end: DateTime.utc(2027, 3, 13, 15),
        recurrence: SolarRecurrence.simple(SolarFrequency.daily),
      ),
    );
    final all = await between(
      DateTime.utc(2027, 3, 13),
      DateTime.utc(2027, 3, 15),
    );
    expect(
      all.map((o) => o.startAt),
      containsAllInOrder([
        DateTime.utc(2027, 3, 13, 14),
        DateTime.utc(2027, 3, 14, 13),
      ]),
    );
  });
}
