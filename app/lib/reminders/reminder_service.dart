import 'dart:async';

import 'package:flutter/foundation.dart';

import '../calendar/day_text.dart';
import '../data/database.dart';
import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import 'reminder_time.dart';

/// Một thông báo cần đặt.
class PlannedReminder {
  PlannedReminder({
    required String key,
    required this.fireAt,
    required this.title,
    required this.body,
    required this.day,
  }) : id = _hash('$key|${fireAt.millisecondsSinceEpoch}|$title|$body|$day');

  /// Đổi giờ hay nội dung là thành id khác, nên so id là biết cần đặt lại.
  final int id;

  /// Theo giờ của máy.
  final DateTime fireAt;
  final String title;
  final String body;

  /// Ngày mở ra khi bấm vào thông báo.
  final DateTime day;

  /// FNV-1a, vì hashCode của Dart không cố định giữa các lần chạy.
  static int _hash(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }
}

/// Phần giao tiếp với hệ thống thông báo của máy.
abstract interface class ReminderNotifier {
  Future<Set<int>> pendingIds();

  /// Những lời nhắc trong [ids] mà hệ thống đã xoá báo thức, như khi app bị
  /// buộc dừng. [pendingIds] không biết chuyện này.
  Future<Set<int>> lostIds(Set<int> ids);
  Future<void> schedule(PlannedReminder reminder);
  Future<void> cancel(int id);

  /// Đặt thông báo thử dưới id [ReminderService.testId].
  Future<void> scheduleTest(PlannedReminder reminder);
  Future<bool> isEnabled();
  Future<bool> requestPermission();
  Future<void> openNotificationSettings();
  Future<void> openAppSettings();
}

/// Giữ cho báo thức của máy khớp với lịch.
class ReminderService {
  ReminderService({
    required this._repository,
    required this.notifier,
    required this._l10n,
    this._now = DateTime.now,
  });

  /// Android giới hạn số báo thức, nên chỉ đặt cho một tháng tới rồi nối thêm.
  static const horizon = Duration(days: 30);
  static const maxPending = 300;

  /// Id riêng của thông báo thử, không bị dọn khi đồng bộ.
  static const testId = 1;

  final PlannerRepository _repository;
  final ReminderNotifier notifier;
  final L10n _l10n;
  final DateTime Function() _now;

  /// Ngày cần mở khi người dùng bấm vào thông báo.
  final openDay = ValueNotifier<DateTime?>(null);

  StreamSubscription<void>? _changes;
  Future<void>? _running;
  bool _again = false;

  /// Đồng bộ ngay, rồi đồng bộ lại mỗi khi dữ liệu đổi.
  void start() {
    _changes ??= _repository.changes.listen((_) => sync());
    sync();
  }

  Future<void> dispose() async {
    await _changes?.cancel();
    openDay.dispose();
  }

  /// Gọi dồn dập thì gộp lại, không chạy chồng nhau.
  Future<void> sync() {
    _again = true;
    return _running ??= _run();
  }

  Future<void> _run() async {
    while (_again) {
      _again = false;
      try {
        await _syncOnce();
      } catch (error, stack) {
        // Bắt mọi lỗi: một lần hỏng không được làm các lần sau đứng luôn.
        FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack),
        );
      }
    }
    // Đặt lại ngay tại đây, để lần gọi kế tiếp không rơi vào khoảng hở.
    _running = null;
  }

  Future<void> _syncOnce() async {
    final planned = {for (final r in await plan()) r.id: r};
    final pending = await notifier.pendingIds()
      ..remove(testId);
    for (final id in pending.difference(planned.keys.toSet())) {
      await notifier.cancel(id);
    }
    final kept = pending.intersection(planned.keys.toSet());
    final alive = kept.difference(await notifier.lostIds(kept));
    for (final reminder in planned.values) {
      if (!alive.contains(reminder.id)) await notifier.schedule(reminder);
    }
  }

  /// Thông báo thử, kêu sau [delay] để người dùng kịp tắt màn hình.
  Future<void> sendTest(Duration delay) {
    final now = _now();
    return notifier.scheduleTest(
      PlannedReminder(
        key: 'test',
        fireAt: now.add(delay),
        title: _l10n.testTitle,
        body: _l10n.testBody,
        day: dayOf(now),
      ),
    );
  }

  /// Các lời nhắc sắp tới, gần nhất trước.
  Future<List<PlannedReminder>> plan() async {
    final now = _now();
    final end = now.add(horizon);
    final reminders = await _repository.allReminders();
    if (reminders.isEmpty) return const [];

    final longest = reminders
        .map((r) => r.minutesBefore)
        .reduce((a, b) => a > b ? a : b);
    final first = addDays(dayOf(now), -1);
    final last = addDays(dayOf(end), longest ~/ (24 * 60) + 2);
    final byOwner = <(ReminderOwner, String), List<int>>{};
    for (final r in reminders) {
      byOwner
          .putIfAbsent((r.ownerType, r.ownerId), () => [])
          .add(r.minutesBefore);
    }

    final result = <PlannedReminder>[];
    void add({
      required String key,
      required String title,
      required DateTime startAt,
      required bool allDay,
      required DateTime day,
      required int minutesBefore,
      String location = '',
    }) {
      final fireAt = reminderTime(
        startAt: startAt,
        allDay: allDay,
        minutesBefore: minutesBefore,
      );
      if (!fireAt.isAfter(now) || fireAt.isAfter(end)) return;
      result.add(
        PlannedReminder(
          key: '$key|$minutesBefore',
          fireAt: fireAt,
          title: title,
          day: day,
          body: [
            _dayText(day, dayOf(fireAt)),
            if (!allDay) _l10n.timeText(startAt.toLocal()),
            if (allDay) _l10n.lunarShortText(day),
            if (location.isNotEmpty) location,
          ].join(' · '),
        ),
      );
    }

    for (final o in await _repository.occurrences(first, last)) {
      final times = byOwner[(ReminderOwner.event, o.event.id)] ?? const [];
      for (final minutes in times) {
        add(
          key: '${o.event.id}|${o.originalDay}',
          title: o.title,
          startAt: o.startAt,
          allDay: o.allDay,
          day: o.firstDay,
          minutesBefore: minutes,
          location: o.location,
        );
      }
    }
    for (final t in await _repository.tasks()) {
      final due = t.dueAt;
      if (due == null || t.doneAt != null) continue;
      for (final minutes in byOwner[(ReminderOwner.task, t.id)] ?? const []) {
        add(
          key: t.id,
          title: t.title,
          startAt: due,
          allDay: t.dueAllDay,
          day: t.dueDay!,
          minutesBefore: minutes,
        );
      }
    }
    result.sort((a, b) => a.fireAt.compareTo(b.fireAt));
    return result.take(maxPending).toList();
  }

  String _dayText(DateTime day, DateTime fireDay) {
    if (day == fireDay) return _l10n.today;
    if (day == addDays(fireDay, 1)) return _l10n.tomorrow;
    return _l10n.shortDateText(day);
  }
}
