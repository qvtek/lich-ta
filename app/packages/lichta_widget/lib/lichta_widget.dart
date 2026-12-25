import 'dart:convert';

import 'package:flutter/services.dart';

/// Cầu nối tới widget trên màn hình chính của Android.
///
/// Dùng được cả khi app chạy nền.
class LichtaWidget {
  const LichtaWidget();

  static const _channel = MethodChannel('lichta/widget');

  /// Gửi dữ liệu mới, mọi widget đang đặt vẽ lại ngay.
  Future<void> save(Map<String, Object?> data) =>
      _channel.invokeMethod<void>('save', jsonEncode(data));

  /// Gọi [onOpen] với ngày người dùng vừa bấm trên widget.
  Future<void> listen(void Function(DateTime day) onOpen) async {
    void open(Object? text) {
      final day = DateTime.tryParse('${text}T00:00:00Z');
      if (day != null) onOpen(day);
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openDay') open(call.arguments);
    });
    // App vừa được mở từ widget.
    open(await _channel.invokeMethod<String>('takeDay'));
  }
}
