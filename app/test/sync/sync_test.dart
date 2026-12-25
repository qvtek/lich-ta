import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lichta/data/database.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/recurrence/recurrence.dart';
import 'package:lichta/sync/sync_client.dart';
import 'package:lichta/sync/sync_service.dart';
import 'package:lichta/transfer/backup_file.dart';

import '../data/test_database.dart';
import 'fake_server.dart';

final _day = DateTime.utc(2026, 12, 25);

/// Một máy có app, đồng hồ riêng chỉnh được.
class _Device {
  _Device(FakeServer server, this.now) {
    sync = SyncService(
      repository: repo,
      http: server.client,
      now: () => now,
      setBackground: (on) async => background = on,
    );
    addTearDown(() async {
      sync.dispose();
      await db.close();
    });
  }

  DateTime now;
  bool? background;
  final AppDatabase db = testDatabase();
  late final repo = PlannerRepository(
    db,
    timezone: () async => 'Asia/Ho_Chi_Minh',
    now: () => now,
  );
  late final SyncService sync;

  Future<void> signIn() async {
    await sync.signIn('lich.example.com', 'ba', 'mat-khau');
    await run();
  }

  /// Mỗi lần gọi là một phút sau.
  Future<void> run() async {
    now = now.add(const Duration(minutes: 1));
    await sync.sync();
    expect(sync.problem, isNull);
  }

  Future<String> add(String title, {Recurrence? recurrence}) async {
    await repo.saveEvent(_event(title, recurrence));
    return (await db.select(db.events).get())
        .firstWhere((e) => e.title == title)
        .id;
  }

  Future<void> rename(String id, String title) =>
      repo.saveEvent(_event(title), id: id);

  static EventDraft _event(String title, [Recurrence? recurrence]) =>
      EventDraft.allDay(
        title: title,
        firstDay: _day,
        lastDay: _day,
        recurrence: recurrence,
        reminders: const [960],
      );

  Future<List<String>> titles() async => [
    for (final o in await repo.occurrences(_day, _day)) o.title,
  ];

  /// Toàn bộ nội dung lịch, để so hai máy.
  Future<Object?> dump() async {
    final data = await repo.transfer.readAll(deleted: true);
    final json = jsonDecode(
      utf8.decode(encodeBackup(data, _day)),
    ) as Map<String, dynamic>;
    for (final value in json.values.whereType<List<dynamic>>()) {
      for (final row in value.cast<Map<String, dynamic>>()) {
        // Máy chủ chỉ giữ giờ tới phần nghìn giây.
        for (final key in ['updatedAt', 'deletedAt']) {
          if (row[key] case final String time) {
            row[key] = DateTime.parse(time).millisecondsSinceEpoch;
          }
        }
      }
      value.sort((a, b) => jsonEncode(a).compareTo(jsonEncode(b)));
    }
    return json;
  }
}

void main() {
  late FakeServer server;
  late _Device a;
  late _Device b;

  setUp(() {
    server = FakeServer();
    final start = DateTime.utc(2026, 12, 25, 1, 0, 0, 0, 123);
    a = _Device(server, start);
    b = _Device(server, start);
  });

  test('Hai máy có sẵn lịch: gộp lại, giống hệt nhau', () async {
    await a.add(
      'Giỗ ông',
      recurrence: LunarRecurrence.yearly(day: 17, month: 11),
    );
    final one = (await a.repo.occurrences(_day, _day)).single;
    await a.repo.setOccurrenceCancelled(one, true);
    await a.repo.saveTask(TaskDraft(title: 'Việc', reminders: const [0]));
    await b.add('Của máy B');
    await a.signIn();
    await b.signIn();
    await a.run();
    expect(await a.titles(), ['Của máy B']);
    expect((await a.repo.tasks()).single.title, 'Việc');
    expect(await a.dump(), await b.dump());
    expect([a.sync.pending, b.sync.pending], [0, 0]);
    expect(a.background, isTrue);
  });

  test('Sửa, xoá, hoàn tác xoá đều qua máy kia', () async {
    await a.signIn();
    await b.signIn();
    final id = await a.add('Cũ');
    await a.run();
    await b.run();
    expect(await b.titles(), ['Cũ']);

    await b.rename(id, 'Mới');
    await b.run();
    await a.run();
    expect(await a.titles(), ['Mới']);

    await a.repo.setEventDeleted(id, true);
    await a.run();
    await b.run();
    expect(await b.titles(), isEmpty);

    await b.repo.setEventDeleted(id, false);
    await b.run();
    await a.run();
    expect(await a.titles(), ['Mới']);
    expect(await a.dump(), await b.dump());
  });

  test('Hai máy cùng sửa lúc mất mạng: bản sửa sau thắng', () async {
    await a.signIn();
    await b.signIn();
    final id = await a.add('Gốc');
    await a.run();
    await b.run();
    a.now = DateTime.utc(2026, 12, 25, 5);
    await a.rename(id, 'A sửa lúc 5 giờ');
    b.now = DateTime.utc(2026, 12, 25, 4);
    await b.rename(id, 'B sửa lúc 4 giờ');
    await a.run();
    await b.run();
    await a.run();
    expect(await a.titles(), ['A sửa lúc 5 giờ']);
    expect(await b.titles(), ['A sửa lúc 5 giờ']);
  });

  test('Đồng hồ chạy chậm vẫn sửa được mục vừa nhận', () async {
    await a.signIn();
    await b.signIn();
    final id = await a.add('Gốc');
    await a.run();
    await b.run();
    b.now = DateTime.utc(2026, 12, 20);
    await b.rename(id, 'B sửa');
    await b.run();
    await a.run();
    expect(await a.titles(), ['B sửa']);
  });

  test('Mất mạng: lịch vẫn sửa được, đếm số chờ, có mạng thì gửi', () async {
    await a.signIn();
    server.offline = true;
    await a.add('Lúc mất mạng');
    await a.sync.sync();
    expect(a.sync.problem, SyncProblem.offline);
    // Sự kiện và lời nhắc của nó.
    expect(a.sync.pending, 2);
    expect(await a.titles(), ['Lúc mất mạng']);
    server.offline = false;
    await a.run();
    expect(a.sync.pending, 0);
    expect(server.find('Lúc mất mạng'), isNotNull);
  });

  test('Sửa đúng lúc đang chờ máy chủ thì không bị đè mất', () async {
    await a.signIn();
    final id = await a.add('Một');
    server.beforeAnswer = () async {
      server.beforeAnswer = null;
      a.now = a.now.add(const Duration(seconds: 1));
      await a.rename(id, 'Hai');
    };
    await a.run();
    expect(await a.titles(), ['Hai']);
    expect(a.sync.pending, 1);
    await a.run();
    expect(server.find('Hai'), isNotNull);
  });

  test('Đăng xuất đúng lúc đang chờ thì không ghi gì thêm', () async {
    await b.signIn();
    await b.add('Của B');
    await b.run();
    await a.signIn();
    await b.add('Tới sau');
    await b.run();
    server.beforeAnswer = () async {
      server.beforeAnswer = null;
      await a.repo.syncStore.signOut();
    };
    await a.sync.sync();
    expect(await a.titles(), ['Của B']);
    expect(a.sync.account, isNull);
  });

  test('Khôi phục file cũ: các máy khác về đúng như file', () async {
    await a.signIn();
    await b.signIn();
    final id = await a.add('Giữ');
    await a.run();
    final backup = openFile(
      encodeBackup(await a.repo.transfer.readAll(), _day),
    ) as BackupFile;
    await a.rename(id, 'Đã đổi tên');
    await a.add('Thêm sau khi sao lưu');
    await a.run();
    await b.run();
    expect(await b.titles(), hasLength(2));

    await a.repo.transfer.replaceAll(backup.data);
    await a.run();
    await b.run();
    expect(await a.titles(), ['Giữ']);
    expect(await b.titles(), ['Giữ']);
    expect(await a.dump(), await b.dump());
  });

  test('Máy chủ mất dữ liệu: hai máy gửi lại đủ, kể cả mục đã xoá', () async {
    await a.signIn();
    await b.signIn();
    final gone = await a.add('Đã xoá');
    await a.add('Của A');
    await b.add('Của B');
    for (final device in [a, b, a]) {
      await device.run();
    }
    await a.repo.setEventDeleted(gone, true);
    await a.run();
    server.loseEverything();
    // Máy B còn bản chưa xoá, nhưng bản xoá mới hơn.
    await b.run();
    await a.run();
    await b.run();
    expect(await b.titles(), unorderedEquals(['Của A', 'Của B']));
    expect(await a.dump(), await b.dump());
  });

  test('Lịch lớn: chia nhiều lần gửi, nhiều trang nhận', () async {
    server.pageSize = 70;
    for (var i = 0; i < 300; i++) {
      await a.add('Việc $i');
    }
    await a.signIn();
    await b.signIn();
    expect(await b.titles(), hasLength(300));
    await a.run();
    expect(await a.dump(), await b.dump());
    // Không có gì mới thì không gửi lại.
    final before = server.requests;
    await a.run();
    expect(server.requests - before, 1);
  });

  test('Ghi chú quá dài thì chừa lại, các mục khác vẫn đi', () async {
    await a.repo.saveTask(TaskDraft(title: 'Dài', note: 'x' * 70000));
    await a.repo.saveTask(TaskDraft(title: 'Ngắn'));
    await a.signIn();
    expect(a.sync.tooLong, 1);
    expect(server.find('Ngắn'), isNotNull);
    expect(server.find('Dài'), isNull);
  });

  test('Một mục hỏng không chặn các mục khác', () async {
    await b.signIn();
    final bad = await b.add(
      'Hỏng',
      recurrence: SolarRecurrence.simple(SolarFrequency.yearly),
    );
    await b.add('Tốt');
    await b.run();
    (server.find('Hỏng')!['data'] as Map)['rrule'] = 'linh tinh';
    await a.signIn();
    expect(await a.titles(), ['Tốt']);
    expect(bad, isNotEmpty);
  });

  test('Mật khẩu đổi ở máy khác: báo đăng nhập lại, lịch còn nguyên', () async {
    await a.signIn();
    await b.signIn();
    await a.add('Còn');
    await b.sync.changePassword('mat-khau', 'mat-khau-moi');
    await a.sync.sync();
    expect(a.sync.problem, SyncProblem.signedOut);
    expect(await a.titles(), ['Còn']);
    await b.run();
  });

  test('Đăng xuất, xoá tài khoản: lịch trong máy còn nguyên', () async {
    await a.signIn();
    await a.add('Còn');
    await a.run();
    server.offline = true;
    await a.sync.signOut();
    expect(a.sync.account, isNull);
    expect(a.background, isFalse);
    server.offline = false;
    await a.signIn();
    await expectLater(a.sync.deleteAccount('sai'), throwsA(isA<SyncFailure>()));
    expect(a.sync.account, isNotNull);
    await a.sync.deleteAccount('mat-khau');
    expect(server.items, isEmpty);
    expect(a.sync.account, isNull);
    expect(await a.titles(), ['Còn']);
  });

  test('File sao lưu không có mã đăng nhập', () async {
    await a.signIn();
    final file = encodeBackup(
      await a.repo.transfer.readAll(deleted: true),
      _day,
    );
    expect(utf8.decode(file), isNot(contains(server.tokens.single)));
  });

  test('Địa chỉ máy chủ: tự thêm https, chặn http ngoài mạng nhà', () {
    for (final (input, address) in [
      (' lich.example.com/ ', 'https://lich.example.com'),
      ('https://example.com/lich/', 'https://example.com/lich'),
      ('lich.example.com:8443', 'https://lich.example.com:8443'),
      ('http://192.168.1.5:8080', 'http://192.168.1.5:8080'),
      ('http://nas.local', 'http://nas.local'),
    ]) {
      expect('${parseServerAddress(input)}', address);
    }
    for (final (input, problem) in [
      ('http://lich.example.com', SyncProblem.insecureAddress),
      ('http://10.evil.com', SyncProblem.insecureAddress),
      ('http://192.168.1.5.evil.com', SyncProblem.insecureAddress),
      ('ftp://a.com', SyncProblem.badAddress),
      ('có dấu cách', SyncProblem.badAddress),
      ('https://a@b.com', SyncProblem.badAddress),
      ('', SyncProblem.badAddress),
    ]) {
      expect(
        () => parseServerAddress(input),
        throwsA(isA<SyncFailure>().having((f) => f.problem, input, problem)),
      );
    }
  });

  test('Không phải máy chủ Lịch Ta thì không gửi mật khẩu', () async {
    Future<SyncProblem> problemOf(http.Response response) async {
      final paths = <String>[];
      final sync = SyncService(
        repository: a.repo,
        http: () => MockClient((request) async {
          paths.add(request.url.path);
          return response;
        }),
      );
      addTearDown(sync.dispose);
      try {
        await sync.signIn('a.com', 'ba', 'mat-khau');
      } on SyncFailure catch (failure) {
        expect(paths, ['/v1/info']);
        return failure.problem;
      }
      fail('phải báo lỗi');
    }

    expect(
      await problemOf(http.Response('<html>', 200)),
      SyncProblem.notServer,
    );
    expect(
      await problemOf(
        http.Response('', 302, headers: {'location': 'https://sso.a.com'}),
      ),
      SyncProblem.notServer,
    );
    expect(
      await problemOf(http.Response('{"app":"lichta","api":2}', 200)),
      SyncProblem.newerServer,
    );
    expect(await problemOf(http.Response('', 502)), SyncProblem.offline);
  });
}
