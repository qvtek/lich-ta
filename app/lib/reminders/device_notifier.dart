import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../l10n/app_localizations.dart';
import 'reminder_service.dart';

/// Đặt thông báo qua hệ thống báo thức của Android.
class DeviceNotifier implements ReminderNotifier {
  DeviceNotifier(this._l10n);

  static const _settings = MethodChannel('lichta/settings');

  final L10n _l10n;
  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// [onOpen] được gọi với ngày của thông báo mà người dùng bấm vào.
  Future<void> initialize({void Function(DateTime day)? onOpen}) async {
    void open(NotificationResponse? response) {
      final day = DateTime.tryParse(response?.payload ?? '');
      if (day != null) onOpen?.call(day);
    }

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
      onDidReceiveNotificationResponse: open,
    );
    if (onOpen == null) return;
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      open(launch!.notificationResponse);
    }
  }

  @override
  Future<Set<int>> pendingIds() async => {
    for (final r in await _plugin.pendingNotificationRequests()) r.id,
  };

  @override
  Future<Set<int>> lostIds(Set<int> ids) async {
    if (ids.isEmpty) return const {};
    try {
      final lost = await _settings.invokeListMethod<int>(
        'lostAlarms',
        ids.toList(),
      );
      return {...?lost};
    } on MissingPluginException {
      // Chạy nền thì không hỏi được. App bị buộc dừng cũng không chạy nền, nên
      // lần mở app kế tiếp sẽ kiểm tra.
      return const {};
    }
  }

  @override
  Future<void> schedule(PlannedReminder reminder) =>
      _schedule(reminder.id, reminder);

  Future<void> _schedule(int id, PlannedReminder reminder) async {
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    await _plugin.zonedSchedule(
      id: id,
      title: reminder.title,
      body: reminder.body,
      payload: reminder.day.toIso8601String(),
      scheduledDate: tz.TZDateTime.from(reminder.fireAt, tz.UTC),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          _l10n.reminders,
          channelDescription: _l10n.remindersChannel,
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
        ),
      ),
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<bool> isEnabled() async =>
      await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> requestPermission() async =>
      await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<void> openNotificationSettings() =>
      _plugin.openAppNotificationSettings();

  @override
  Future<void> openAppSettings() =>
      _settings.invokeMethod<void>('openAppSettings');

  @override
  Future<void> scheduleTest(PlannedReminder reminder) =>
      _schedule(ReminderService.testId, reminder);
}
