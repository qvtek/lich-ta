import 'dart:convert';

import 'package:drift/drift.dart';

import '../data/database.dart';
import 'sync_item.dart';

/// Phần đồng bộ nằm trong database của máy: tài khoản, và những gì chưa gửi.
class SyncStore {
  SyncStore(this._db);

  final AppDatabase _db;

  Future<SyncAccount?> account() =>
      _db.select(_db.syncAccounts).getSingleOrNull();

  /// Vào tài khoản mới: coi như chưa từng gửi gì, để gộp hai bên với nhau.
  Future<void> signIn(String server, String username, String token) =>
      _db.transaction(() async {
        await signOut();
        await _db
            .into(_db.syncAccounts)
            .insert(
              SyncAccountsCompanion.insert(
                server: server,
                username: username,
                token: token,
              ),
            );
      });

  /// Quên tài khoản. Lịch trong máy vẫn còn nguyên.
  Future<void> signOut() => _db.transaction(() async {
    await _db.delete(_db.syncAccounts).go();
    await _db.delete(_db.syncBases).go();
  });

  /// Mọi mục trong máy, kể cả đã xoá mềm.
  Future<Map<SyncKey, SyncItem>> _items() async {
    final tables = <TableInfo<Table, DataClass>>[
      _db.calendars,
      _db.events,
      _db.eventExceptions,
      _db.tasks,
      _db.reminders,
    ];
    final items = <SyncKey, SyncItem>{};
    for (final table in tables) {
      for (final row in await _db.select(table).get()) {
        final item = SyncItem.ofRow(row);
        items[item.key] = item;
      }
    }
    return items;
  }

  Future<Map<SyncKey, SyncItem>> _bases() async => {
    for (final row in await _db.select(_db.syncBases).get())
      (SyncKind.values.byName(row.kind), row.id): SyncItem.fromJson(
        jsonDecode(row.content) as Map<String, dynamic>,
      ),
  };

  /// Số mục khác với bản máy chủ đang giữ.
  Future<int> pendingCount() => _db.transaction(() async {
    final items = await _items();
    final bases = await _bases();
    return items.values
            .where((item) => item.content != bases[item.key]?.content)
            .length +
        bases.keys.where((key) => !items.containsKey(key)).length;
  });

  /// Lấy mọi mục, và những mục cần gửi.
  ///
  /// Khôi phục từ file cũ có thể đưa về các mục mang giờ sửa cũ, hoặc làm mất
  /// hẳn một số dòng. Đó là ý của người dùng lúc này, nên ghi giờ mới cho chúng
  /// để không thua bản trên máy chủ.
  Future<({List<SyncItem> all, List<SyncItem> pending})> collect(
    DateTime now,
  ) => _db.transaction(() async {
    final items = await _items();
    final bases = await _bases();
    // Ghi theo thứ tự loại, vì dòng này trỏ tới dòng kia.
    final fixes = <SyncItem>[];
    DateTime after(SyncItem base) {
      final next = base.updatedAt.add(const Duration(milliseconds: 1));
      return now.isAfter(next) ? now : next;
    }

    for (final base in bases.values) {
      final item = items[base.key];
      if (item == null) {
        final time = after(base);
        fixes.add(base.at(time, deletedAt: base.deletedAt ?? time));
      } else if (item.content != base.content &&
          !item.updatedAt.isAfter(base.updatedAt)) {
        fixes.add(item.at(after(base)));
      }
    }
    for (final fix in _ordered(fixes)) {
      items[fix.key] = await _write(fix);
    }
    return (
      all: items.values.toList(),
      pending: [
        for (final item in items.values)
          if (item.content != bases[item.key]?.content) item,
      ],
    );
  });

  /// Ghi kết quả một lần đồng bộ.
  ///
  /// [sent] là những gì đã gửi, [received] là những gì máy chủ trả về. Trả về
  /// false nếu trong lúc chờ người dùng đã đăng xuất hoặc đổi tài khoản.
  Future<bool> apply({
    required String token,
    required String cursor,
    required DateTime now,
    required Iterable<SyncItem> sent,
    required Iterable<SyncItem> received,
  }) => _db.transaction(() async {
    if ((await account())?.token != token) return false;
    final items = await _items();
    final bases = await _bases();
    final sentByKey = {for (final item in sent) item.key: item};
    final agreed = {...sentByKey};

    for (final item in _ordered(received)) {
      final mine = items[item.key];
      final editedMeanwhile =
          mine != null &&
          mine.content != bases[item.key]?.content &&
          mine.content != sentByKey[item.key]?.content;
      if (editedMeanwhile && !item.updatedAt.isAfter(mine.updatedAt)) {
        // Vừa sửa trong lúc chờ mạng: giữ bản mới, lần sau gửi.
        agreed[item.key] = item;
        continue;
      }
      try {
        final written = await _write(item);
        items[item.key] = agreed[item.key] = written;
      } catch (_) {
        // Một mục hỏng, hay của bản app mới hơn, không được chặn các mục khác.
        agreed.remove(item.key);
      }
    }
    await _db.batch((b) {
      b.insertAllOnConflictUpdate(_db.syncBases, [
        for (final item in agreed.values)
          SyncBase(kind: item.kind.name, id: item.id, content: item.content),
      ]);
    });
    await _db
        .update(_db.syncAccounts)
        .write(
          SyncAccountsCompanion(cursor: Value(cursor), lastSyncAt: Value(now)),
        );
    return true;
  });

  static List<SyncItem> _ordered(Iterable<SyncItem> items) =>
      items.toList()..sort((a, b) => a.kind.index.compareTo(b.kind.index));

  /// Ghi đè cả dòng, trả về bản đọc lại từ dòng vừa ghi.
  Future<SyncItem> _write(SyncItem item) async {
    final row = item.toRow();
    // Bọc riêng: ghi hỏng một dòng thì chỉ bỏ dòng đó.
    await _db.transaction(() async {
      switch (row) {
        case Calendar():
          await _db
              .into(_db.calendars)
              .insertOnConflictUpdate(row.toCompanion(false));
        case Event():
          await _db
              .into(_db.events)
              .insertOnConflictUpdate(row.toCompanion(false));
        case EventException():
          await _db
              .into(_db.eventExceptions)
              .insertOnConflictUpdate(row.toCompanion(false));
        case Task():
          await _db
              .into(_db.tasks)
              .insertOnConflictUpdate(row.toCompanion(false));
        case Reminder():
          await _db
              .into(_db.reminders)
              .insertOnConflictUpdate(row.toCompanion(false));
      }
    });
    return SyncItem.ofRow(row);
  }
}
