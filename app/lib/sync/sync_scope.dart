import 'dart:async';

import 'package:flutter/widgets.dart';

import 'sync_service.dart';

/// Đưa [SyncService] xuống mọi màn hình, đồng bộ khi mở và khi rời app.
class SyncScope extends StatefulWidget {
  const SyncScope({super.key, required this.service, required this.child});

  final SyncService service;
  final Widget child;

  static SyncService of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Inherited>()!.notifier!;

  /// Như [of] nhưng không vẽ lại khi có thay đổi.
  static SyncService read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Inherited>()!.notifier!;

  @override
  State<SyncScope> createState() => _SyncScopeState();
}

class _SyncScopeState extends State<SyncScope> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: widget.service.sync,
      // Vừa sửa xong là cất máy: gửi luôn, đừng chờ.
      onHide: widget.service.sync,
    );
    unawaited(widget.service.start());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Inherited(notifier: widget.service, child: widget.child);
}

class _Inherited extends InheritedNotifier<SyncService> {
  const _Inherited({required super.notifier, required super.child});
}
