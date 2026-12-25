import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'sync_item.dart';

/// Vì sao không đồng bộ được, để giao diện chọn câu báo.
enum SyncProblem {
  offline,
  badAddress,
  insecureAddress,
  notServer,
  newerServer,
  wrongLogin,
  tooManyTries,
  badPassword,
  signedOut,
  server,
}

class SyncFailure implements Exception {
  const SyncFailure(this.problem);

  final SyncProblem problem;

  @override
  String toString() => 'SyncFailure(${problem.name})';
}

typedef SyncPage = ({
  String cursor,
  bool more,
  bool reset,
  List<SyncItem> changes,
});

/// Địa chỉ người dùng gõ, thêm https nếu thiếu.
///
/// Lịch và mật khẩu không được đi trần qua Internet, nên http chỉ nhận với máy
/// trong nhà.
Uri parseServerAddress(String input) {
  var text = input.trim();
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text.replaceFirst(RegExp(r'/+$'), ''));
  if (uri == null ||
      uri.host.isEmpty ||
      uri.host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      !(uri.isScheme('https') || uri.isScheme('http'))) {
    throw const SyncFailure(SyncProblem.badAddress);
  }
  if (uri.isScheme('http') && !_isHome(uri.host)) {
    throw const SyncFailure(SyncProblem.insecureAddress);
  }
  return uri;
}

bool _isHome(String host) =>
    host == 'localhost' ||
    host.endsWith('.local') ||
    RegExp(r'^(127|10|192\.168|172\.(1[6-9]|2\d|3[01]))(\.\d{1,3}){2,3}$')
        .hasMatch(host);

/// Nói chuyện với máy chủ, theo server/README.md.
class SyncClient {
  SyncClient(this._http, this._server, {this.token});

  static const _api = 1;
  static const _timeout = Duration(seconds: 30);

  final http.Client _http;
  final Uri _server;
  final String? token;

  /// Đúng là máy chủ Lịch Ta thì mới gửi mật khẩu.
  Future<void> check() async {
    final info = await _send('GET', 'info');
    if (info['app'] != 'lichta') {
      throw const SyncFailure(SyncProblem.notServer);
    }
    if (info['api'] != _api) throw const SyncFailure(SyncProblem.newerServer);
  }

  Future<({String token, String username})> login(
    String username,
    String password,
  ) async {
    final result = await _send('POST', 'login', {
      'username': username,
      'password': password,
      'device': Platform.operatingSystem,
    });
    return (
      token: result['token'] as String,
      username: result['username'] as String,
    );
  }

  Future<void> logout() => _send('POST', 'logout', {});

  Future<void> changePassword(String password, String newPassword) => _send(
    'POST',
    'password',
    {'password': password, 'newPassword': newPassword},
  );

  Future<void> deleteAccount(String password) =>
      _send('POST', 'account/delete', {'password': password});

  Future<SyncPage> sync(String since, List<SyncItem> changes) async {
    final result = await _send('POST', 'sync', {
      'since': since,
      'changes': [for (final item in changes) item.toJson()],
    });
    return (
      cursor: result['cursor'] as String,
      more: result['more'] as bool,
      reset: result['reset'] as bool,
      changes: [
        for (final item in result['changes'] as List)
          SyncItem.fromJson(item as Map<String, dynamic>),
      ],
    );
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final request = http.Request(method, Uri.parse('$_server/v1/$path'))
      // Chuyển hướng là gặp trang khác, đừng đưa mật khẩu theo.
      ..followRedirects = false;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _http.send(request).timeout(_timeout),
      ).timeout(_timeout);
    } on TimeoutException {
      throw const SyncFailure(SyncProblem.offline);
    } on IOException {
      // Mất mạng, sai tên miền, chứng chỉ hỏng.
      throw const SyncFailure(SyncProblem.offline);
    } on http.ClientException {
      throw const SyncFailure(SyncProblem.offline);
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      json = null;
    }
    if (response.statusCode == 200 && json is Map<String, dynamic>) return json;
    final error = json is Map<String, dynamic> ? json['error'] : null;
    throw SyncFailure(switch (error) {
      'wrong_login' => SyncProblem.wrongLogin,
      'too_many_tries' => SyncProblem.tooManyTries,
      'bad_password' => SyncProblem.badPassword,
      'signed_out' => SyncProblem.signedOut,
      String() => SyncProblem.server,
      // Reverse proxy còn chạy mà máy chủ phía sau đang tắt.
      _ when response.statusCode >= 500 => SyncProblem.offline,
      _ => SyncProblem.notServer,
    });
  }
}
