import 'dart:async';

import 'package:lichta_widget/lichta_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../calendar/holidays.dart';
import '../calendar/month_grid.dart';
import '../data/database.dart';
import '../data/days.dart';
import '../data/planner_repository.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../lunar/can_chi.dart';
import '../lunar/lunar_calendar.dart';
import '../planner/planner_items.dart';
import '../settings/app_settings.dart';

/// Giữ cho widget trên màn hình chính khớp với lịch và giao diện đang chọn.
///
/// App soạn sẵn chữ và màu cho nhiều ngày, phần Android chỉ việc vẽ, nên
/// không phải viết lại cách tính ngày âm và ngày lặp lần nữa.
class HomeWidgetService {
  HomeWidgetService({
    required this._repository,
    required this._settings,
    required this._l10n,
    this._now = DateTime.now,
    this._save = _saveOnDevice,
  });

  /// Đủ dùng khi lâu không mở app và máy chặn luôn việc chạy nền.
  static const daysAhead = 100;

  /// Widget chỉ hiện được vài dòng mỗi ngày.
  static const maxItems = 10;

  final PlannerRepository _repository;
  final AppSettings _settings;
  final L10n _l10n;
  final DateTime Function() _now;
  final Future<void> Function(Map<String, Object?> data) _save;

  static Future<void> _saveOnDevice(Map<String, Object?> data) =>
      const LichtaWidget().save(data);

  StreamSubscription<void>? _changes;
  Future<void>? _running;
  bool _again = false;

  /// Cập nhật ngay, rồi cập nhật lại mỗi khi lịch hay cài đặt đổi.
  void start() {
    if (_changes != null) return;
    _changes = _repository.changes.listen((_) => update());
    _settings.addListener(update);
    update();
  }

  Future<void> dispose() async {
    _settings.removeListener(update);
    await _changes?.cancel();
  }

  /// Gọi dồn dập thì gộp lại, không chạy chồng nhau.
  Future<void> update() {
    _again = true;
    return _running ??= _run();
  }

  Future<void> _run() async {
    while (_again) {
      _again = false;
      try {
        await _save(await data());
      } catch (error, stack) {
        // Widget hỏng thì lịch vẫn phải chạy.
        FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack),
        );
      }
    }
    _running = null;
  }

  /// Những gì gửi sang phần Android, xem WidgetData.kt.
  Future<Map<String, Object?>> data() async {
    final today = dayOf(_now());
    // Lưới tháng này hiện cả vài ngày cuối tháng trước.
    final first = firstGridDay(today, _settings.weekStart);
    final last = addDays(today, daysAhead);
    final items = PlannerItems(
      await _repository.occurrences(first, last),
      await _repository.tasks(),
    );
    final days = [
      for (var d = first; !d.isAfter(last); d = addDays(d, 1))
        if (d.year >= minSupportedYear && d.year <= maxSupportedYear) d,
    ];
    return {
      'weekStart': _settings.weekStart,
      'weekdays': [for (var i = 1; i <= 7; i++) _l10n.weekdayShort('d$i')],
      'today': _l10n.today,
      'tomorrow': _l10n.tomorrow,
      'empty': _l10n.nothingOnDay,
      'stale': _l10n.widgetStale,
      'brightness': _settings.brightness.name,
      'light': _palette(Brightness.light),
      'dark': _palette(Brightness.dark),
      'months': {
        for (final d in days)
          _iso(d).substring(0, 7): _l10n.monthTitle(d.month, '${d.year}'),
      },
      'days': {for (final d in days) _iso(d): _day(d, today, items)},
    };
  }

  Map<String, Object?> _day(DateTime day, DateTime today, PlannerItems items) {
    final lunar = solarToLunar(day);
    final holidays = holidaysOn(day);
    return {
      'weekday': _l10n.weekdayLong('d${day.weekday}'),
      'heading': _l10n.shortDateText(day),
      'label': _l10n.cellLabel(_l10n.solarText(day), _l10n.lunarText(lunar)),
      'lunarCell': _l10n.lunarCellText(lunar),
      'lunar': _l10n.lunarShortText(day),
      'canChi': _l10n.yearCanChi(_l10n.canChiText(canChiOfYear(lunar.year))),
      'mark': lunar.day == 1 || lunar.day == 15,
      'red': day.weekday == DateTime.sunday || holidays.any((h) => h.isDayOff),
      'items': [
        for (final h in holidays) _item(_l10n.holiday(h.name), 'holiday'),
        for (final e in items.eventsOn(day))
          _item(
            e.title,
            e.event.recurrenceType == RecurrenceType.lunar
                ? 'memorial'
                : 'event',
            // Sự kiện kéo sang ngày sau thì giờ bắt đầu chỉ đúng ở ngày đầu.
            at: e.allDay || day != e.firstDay ? null : e.startAt,
          ),
        for (final t in items.tasksOn(day))
          if (t.doneAt == null)
            _item(t.title, 'task', at: t.dueAllDay ? null : t.dueAt),
      ].take(maxItems).toList(),
    };
  }

  Map<String, Object?> _item(String title, String kind, {DateTime? at}) => {
    'title': title,
    'kind': kind,
    'time': at == null ? '' : _l10n.timeText(at.toLocal()),
  };

  Map<String, int> _palette(Brightness brightness) {
    final style = lookStyle(_settings.look, brightness);
    return {
      for (final (name, color) in [
        // Widget không làm mờ được hình nền phía sau, nên kiểu kính chỉ hơi
        // trong để chữ vẫn rõ.
        (
          'background',
          style.isGlass
              ? style.solidCard.withValues(alpha: 0.82)
              : style.background,
        ),
        ('card', style.card),
        ('text', style.text),
        ('muted', style.muted),
        ('accent', style.accent),
        ('button', style.button),
        ('onButton', style.onButton),
        ('sunday', style.sunday),
        ('lunarMark', style.lunarMark),
        ('holiday', style.holiday),
        ('event', style.event),
        ('memorial', style.memorial),
        ('task', taskColor),
      ])
        name: color.toARGB32(),
    };
  }

  static String _iso(DateTime day) => day.toIso8601String().substring(0, 10);
}
