import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/database.dart';
import '../data/planner_repository.dart';
import 'sync_client.dart';
import 'sync_item.dart';

/// Giữ lịch trong máy khớp với máy chủ, khi người dùng đã đăng nhập.
class SyncService extends ChangeNotifier {
  SyncService({
    required this._repository,
    http.Client Function() http = http.Client.new,
    this._setBackground,
    this._now = DateTime.now,
  }) : _newHttp = http;

  /// Giới hạn của máy chủ cho một lần gửi.
  static const _maxItems = 500;
  static const _maxBytes = 4 * 1024 * 1024;
  static const _maxItemLength = 60 * 1024;

  final PlannerRepository _repository;
  final http.Client Function() _newHttp;

  /// Bật, tắt việc đồng bộ khi app đóng.
  final Future<void> Function(bool on)? _setBackground;
  final DateTime Function() _now;

  late final _store = _repository.syncStore;
  late final http.Client _http = _newHttp();

  /// Null là chưa đăng nhập.
  SyncAccount? get account => _account;
  SyncAccount? _account;

  /// Tài khoản vừa rời, để điền sẵn khi đăng nhập lại.
  SyncAccount? get lastAccount => _lastAccount;
  SyncAccount? _lastAccount;

  /// Lỗi của lần đồng bộ gần nhất.
  SyncProblem? get problem => _problem;
  SyncProblem? _problem;

  bool get isSyncing => _running != null;
  Future<void>? _running;
  bool _again = false;

  /// Số thay đổi chưa gửi.
  int get pending => _pending;
  int _pending = 0;

  /// Số mục quá dài nên máy chủ không nhận, chỉ nằm trong máy này.
  int get tooLong => _tooLong;
  int _tooLong = 0;

  StreamSubscription<void>? _changes;
  Timer? _soon;
  Timer? _everyMinute;
  int _minutes = 0;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _reload() async {
    _account = await _store.account();
    _pending = _account == null ? 0 : await _store.pendingCount();
  }

  /// Đồng bộ ngay, rồi tự đồng bộ trong lúc app mở.
  Future<void> start() async {
    await _reload();
    _notify();
    if (_account != null) _watch();
    await sync();
  }

  void _watch() {
    if (_disposed) return;
    _changes ??= _repository.changes.listen((_) {
      // Chờ người dùng sửa xong một loạt rồi gửi một lần.
      _soon?.cancel();
      _soon = Timer(const Duration(seconds: 3), () async {
        await _reload();
        _notify();
        if (_pending > _tooLong) await sync();
      });
    });
    _everyMinute ??= Timer.periodic(const Duration(minutes: 1), (_) {
      // Lỗi mạng thì thử lại mỗi phút, bình thường năm phút hỏi một lần.
      if (_problem == SyncProblem.offline || ++_minutes % 5 == 0) sync();
      _notify();
    });
  }

  void _unwatch() {
    _changes?.cancel();
    _changes = null;
    _soon?.cancel();
    _everyMinute?.cancel();
    _everyMinute = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _unwatch();
    _http.close();
    super.dispose();
  }

  SyncClient _client(SyncAccount account) =>
      SyncClient(_http, Uri.parse(account.server), token: account.token);

  /// Ném [SyncFailure] nếu không vào được.
  Future<void> signIn(String server, String username, String password) async {
    final address = parseServerAddress(server);
    final client = SyncClient(_http, address);
    await client.check();
    final login = await client.login(username, password);
    // Chờ lần đang chạy của tài khoản cũ xong hẳn.
    await _running;
    await _store.signIn('$address', login.username, login.token);
    _problem = null;
    _tooLong = 0;
    await _reload();
    _notify();
    _watch();
    await _background(true);
    unawaited(sync());
  }

  /// Mất mạng thì vẫn đăng xuất được ở máy này.
  Future<void> signOut() async {
    final account = _account;
    if (account == null) return;
    await _forget();
    try {
      await _client(account).logout();
    } on SyncFailure {
      // Máy chủ còn giữ phiên này, nhưng mã đăng nhập đã bị xoá khỏi máy.
    }
  }

  Future<void> changePassword(String password, String newPassword) =>
      _client(_account!).changePassword(password, newPassword);

  /// Xoá tài khoản và mọi thứ trên máy chủ. Lịch trong máy vẫn còn.
  Future<void> deleteAccount(String password) async {
    await _client(_account!).deleteAccount(password);
    await _forget();
  }

  Future<void> _forget() async {
    _lastAccount = _account;
    _unwatch();
    await _store.signOut();
    _problem = null;
    _tooLong = 0;
    await _reload();
    _notify();
    await _background(false);
  }

  Future<void> _background(bool on) async {
    try {
      await _setBackground?.call(on);
    } catch (error, stack) {
      _report(error, stack);
    }
  }

  static void _report(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );

  /// Gọi dồn dập thì gộp lại, không chạy chồng nhau.
  Future<void> sync() {
    _again = true;
    return _running ??= _run();
  }

  Future<void> _run() async {
    while (_again && !_disposed) {
      _again = false;
      try {
        final account = _account = await _store.account();
        if (account == null) break;
        _notify();
        await _syncOnce(account);
        _problem = null;
      } on SyncFailure catch (failure) {
        _problem = failure.problem;
      } catch (error, stack) {
        _report(error, stack);
        _problem = SyncProblem.server;
      }
      if (_disposed) break;
      await _reload();
      if (_account == null) _problem = null;
    }
    _running = null;
    _notify();
  }

  Future<void> _syncOnce(SyncAccount account) async {
    final client = _client(account);
    final items = await _store.collect(_now().toUtc());
    var queue = _sendable(items.pending);
    _tooLong = items.pending.length - queue.length;

    final sent = <SyncKey, SyncItem>{};
    final received = <SyncKey, SyncItem>{};
    var cursor = account.cursor;
    // Nhận hết các trang rồi mới ghi, vì mục ở trang trước có thể trỏ tới mục ở
    // trang sau. Rớt mạng giữa chừng thì lần sau làm lại, không hỏng gì.
    while (true) {
      final batch = _nextBatch(queue);
      queue = queue.sublist(batch.length);
      final page = await client.sync(cursor, batch);
      for (final item in batch) {
        sent[item.key] = item;
      }
      for (final item in page.changes) {
        received[item.key] = item;
      }
      cursor = page.cursor;
      // Máy chủ vừa chạy lại, có thể từ bản sao lưu cũ: gửi lại mọi thứ.
      if (page.reset) queue = _sendable(items.all);
      if (queue.isEmpty && !page.more) break;
    }
    await _store.apply(
      token: account.token,
      cursor: cursor,
      now: _now().toUtc(),
      sent: sent.values,
      received: received.values,
    );
  }

  static List<SyncItem> _sendable(List<SyncItem> items) => [
    for (final item in items)
      if (item.content.length <= _maxItemLength && item.id.length <= 200) item,
  ];

  static List<SyncItem> _nextBatch(List<SyncItem> queue) {
    final batch = <SyncItem>[];
    var bytes = 0;
    for (final item in queue.take(_maxItems)) {
      bytes += utf8.encode(item.content).length + 1;
      if (batch.isNotEmpty && bytes > _maxBytes) break;
      batch.add(item);
    }
    return batch;
  }
}
