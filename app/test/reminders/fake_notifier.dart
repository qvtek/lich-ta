import 'package:lichta/reminders/reminder_service.dart';

/// Hệ thống thông báo giả, ghi lại những gì được đặt.
class FakeNotifier implements ReminderNotifier {
  final scheduled = <int, PlannedReminder>{};

  /// Báo thức bị hệ thống xoá mà danh sách đã đặt không hay biết.
  final lost = <int>{};
  final tests = <PlannedReminder>[];
  bool enabled = true;
  bool fail = false;
  int asked = 0;
  int scheduleCalls = 0;

  List<PlannedReminder> get inOrder =>
      scheduled.values.toList()..sort((a, b) => a.fireAt.compareTo(b.fireAt));

  @override
  Future<Set<int>> pendingIds() async => scheduled.keys.toSet();

  @override
  Future<Set<int>> lostIds(Set<int> ids) async => ids.intersection(lost);

  @override
  Future<void> schedule(PlannedReminder reminder) async {
    if (fail) throw StateError('hỏng');
    scheduleCalls++;
    lost.remove(reminder.id);
    scheduled[reminder.id] = reminder;
  }

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);

  @override
  Future<void> scheduleTest(PlannedReminder reminder) async =>
      tests.add(reminder);

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<bool> requestPermission() async {
    asked++;
    return enabled = true;
  }

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<void> openAppSettings() async {}
}
