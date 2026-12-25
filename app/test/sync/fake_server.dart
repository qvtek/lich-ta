import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Máy chủ trong bộ nhớ, làm theo server/README.md, chỉ có một tài khoản.
class FakeServer {
  String password = 'mat-khau';
  bool offline = false;
  int requests = 0;

  /// Chạy ngay trước khi trả lời một lần đồng bộ.
  Future<void> Function()? beforeAnswer;

  final tokens = <String>{};
  int pageSize = 500;
  int _epoch = 1;
  int _seq = 0;
  final _records = <String, ({int seq, Map<String, dynamic> item})>{};

  Iterable<Map<String, dynamic>> get items =>
      _records.values.map((record) => record.item);

  Map<String, dynamic>? find(String title) {
    for (final item in items) {
      if ((item['data'] as Map)['title'] == title) return item;
    }
    return null;
  }

  /// Khôi phục từ bản sao lưu trống.
  void loseEverything() {
    _records.clear();
    _seq = 0;
    _epoch++;
  }

  http.Client client() => MockClient((request) async {
    requests++;
    if (offline) throw http.ClientException('mất mạng');
    http.Response answer(Object body, [int status = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(body)), status);
    http.Response error(int status, String code) =>
        answer({'error': code}, status);

    final path = request.url.path;
    if (path == '/v1/info') return answer({'app': 'lichta', 'api': 1});
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    if (path == '/v1/login') {
      if (body['username'] != 'ba' || body['password'] != password) {
        return error(401, 'wrong_login');
      }
      final token = 'ma-${tokens.length}';
      tokens.add(token);
      return answer({'token': token, 'username': 'ba'});
    }
    final token = request.headers['Authorization']?.replaceFirst('Bearer ', '');
    if (!tokens.contains(token)) return error(401, 'signed_out');
    switch (path) {
      case '/v1/logout':
        tokens.remove(token);
        return answer({});
      case '/v1/password':
        if (body['password'] != password) return error(401, 'wrong_login');
        password = body['newPassword'] as String;
        tokens.retainWhere((t) => t == token);
        return answer({});
      case '/v1/account/delete':
        if (body['password'] != password) return error(401, 'wrong_login');
        tokens.clear();
        _records.clear();
        return answer({});
      case '/v1/sync':
        final result = _sync(body);
        await beforeAnswer?.call();
        return answer(result);
    }
    return error(404, 'not_found');
  });

  Map<String, dynamic> _sync(Map<String, dynamic> body) {
    final since = body['since'] as String;
    final parts = since.split('.');
    final known = parts.first == '$_epoch';
    final changes = (body['changes'] as List).cast<Map<String, dynamic>>();
    if (changes.length > 500) throw StateError('gửi quá nhiều');
    final winners = <Map<String, dynamic>>[];
    for (final item in changes) {
      final key = '${item['kind']}/${item['id']}';
      final current = _records[key]?.item;
      if (jsonEncode(current) == jsonEncode(item)) continue;
      if (current != null &&
          DateTime.parse(item['updatedAt'] as String)
              .isBefore(DateTime.parse(current['updatedAt'] as String))) {
        winners.add(current);
        continue;
      }
      _records[key] = (seq: ++_seq, item: item);
    }
    final from = known ? int.parse(parts[1]) : 0;
    final page = _records.values.where((r) => r.seq > from).toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    final more = page.length > pageSize;
    final sent = page.take(pageSize).toList();
    return {
      'cursor': '$_epoch.${more ? sent.last.seq : _seq}',
      'more': more,
      'reset': since.isNotEmpty && !known,
      'changes': [...winners, ...sent.map((r) => r.item)],
    };
  }
}
