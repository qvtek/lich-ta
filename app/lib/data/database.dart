import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

enum RecurrenceType { none, solar, lunar }

enum LunarFrequency { monthly, yearly }

enum ReminderOwner { event, task }

const defaultCalendarId = 'default';

/// Cột chung cho mọi bảng, để sau này đồng bộ được. Xoá là xoá mềm.
mixin Synced on Table {
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

class Calendars extends Table with Synced {
  TextColumn get id => text()();

  /// Để trống ở lịch mặc định; giao diện tự đặt tên theo ngôn ngữ.
  TextColumn get name => text()();
  IntColumn get color => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Sự kiện.
///
/// Có giờ: [startAt] và [endAt] là thời điểm UTC. Cả ngày: là 0 giờ UTC mang
/// đúng ngày trên lịch, [endAt] là ngày kế sau ngày cuối, như chuẩn .ics.
class Events extends Table with Synced {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get location => text().withDefault(const Constant(''))();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get endAt => dateTime()();
  BoolColumn get allDay => boolean()();
  TextColumn get timezone => text()();
  TextColumn get calendarId => text().references(Calendars, #id)();
  TextColumn get recurrenceType =>
      textEnum<RecurrenceType>().withDefault(const Constant('none'))();
  TextColumn get rrule => text().nullable()();
  IntColumn get lunarDay => integer().nullable()();
  IntColumn get lunarMonth => integer().nullable()();
  BoolColumn get lunarLeap => boolean().nullable()();
  TextColumn get lunarFreq => textEnum<LunarFrequency>().nullable()();
  BoolColumn get lunarIncludeLeap =>
      boolean().withDefault(const Constant(false))();

  /// Ngày cuối còn lặp theo ngày âm. Lặp ngày dương thì nằm trong [rrule].
  DateTimeColumn get lunarUntil => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Một lần của sự kiện lặp bị huỷ hoặc sửa riêng. Cột null là giữ như gốc.
///
/// [originalDate] là ngày lặp theo quy tắc, dạng 0 giờ UTC mang ngày trên lịch.
class EventExceptions extends Table with Synced {
  TextColumn get eventId => text().references(Events, #id)();
  DateTimeColumn get originalDate => dateTime()();
  BoolColumn get cancelled => boolean().withDefault(const Constant(false))();
  TextColumn get title => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get location => text().nullable()();
  DateTimeColumn get startAt => dateTime().nullable()();
  DateTimeColumn get endAt => dateTime().nullable()();
  BoolColumn get allDay => boolean().nullable()();

  @override
  Set<Column> get primaryKey => {eventId, originalDate};
}

/// Công việc. [dueAt] theo cùng quy ước giờ với [Events.startAt].
class Tasks extends Table with Synced {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get dueAt => dateTime().nullable()();

  /// Hạn chỉ có ngày, không có giờ.
  BoolColumn get dueAllDay => boolean().withDefault(const Constant(true))();
  DateTimeColumn get doneAt => dateTime().nullable()();

  /// 0 là thường, 1 là quan trọng.
  IntColumn get priority => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Reminders extends Table with Synced {
  TextColumn get id => text()();
  TextColumn get ownerType => textEnum<ReminderOwner>()();
  TextColumn get ownerId => text()();
  IntColumn get minutesBefore => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Tài khoản đồng bộ của máy này, nhiều nhất một dòng. Không nằm trong file
/// sao lưu.
class SyncAccounts extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get server => text()();
  TextColumn get username => text()();
  TextColumn get token => text()();

  /// Chỗ đã nhận tới, do máy chủ đặt.
  TextColumn get cursor => text().withDefault(const Constant(''))();
  DateTimeColumn get lastSyncAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Bản của từng mục mà máy này và máy chủ đã khớp nhau lần gần nhất. Khác với
/// bản đang có trong máy nghĩa là còn thay đổi chưa gửi.
class SyncBases extends Table {
  TextColumn get kind => text()();
  TextColumn get id => text()();
  TextColumn get content => text()();

  @override
  Set<Column> get primaryKey => {kind, id};
}

@DriftDatabase(
  tables: [
    Calendars,
    Events,
    EventExceptions,
    Tasks,
    Reminders,
    SyncAccounts,
    SyncBases,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Dùng chung một kết nối giữa app và tác vụ nền.
  AppDatabase.onDevice()
    : super(
        driftDatabase(
          name: 'lichta',
          native: const DriftNativeOptions(shareAcrossIsolates: true),
        ),
      );

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await into(calendars).insert(
        CalendarsCompanion.insert(
          id: defaultCalendarId,
          name: '',
          color: 0xFFB3261E,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.addColumn(events, events.lunarUntil);
      if (from < 3) {
        await m.createTable(syncAccounts);
        await m.createTable(syncBases);
      }
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
