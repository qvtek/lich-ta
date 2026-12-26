import 'dart:async';

import 'package:lichta_widget/lichta_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../calendar/holidays.dart';
import '../calendar/month_grid.dart';
import '../data/database.dart';
import '../data/days.dart';
import '../data/occurrence.dart';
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

  /// Đổi khi cách soạn dữ liệu đổi, để phần Android bỏ qua dữ liệu của bản cũ.
  static const version = 2;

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
    final clear = _settings.widgetClarity > 0;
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
      'version': version,
      // Nền trong suốt dùng chung bố cục với kiểu kính.
      'look': (clear ? Look.glass : _settings.look).name,
      'weekStart': _settings.weekStart,
      'weekdays': [for (var i = 1; i <= 7; i++) _l10n.weekdayShort('d$i')],
      'today': _l10n.today,
      'free': _l10n.widgetFree,
      'lunarHeading': _l10n.lunarHeading,
      'stale': _l10n.widgetStale,
      // Nền trong suốt chỉ có một bản, sáng hay tối đều như nhau.
      'brightness': (clear ? ThemeMode.dark : _settings.brightness).name,
      'light': clear ? _clearPalette() : _palette(Brightness.light),
      'dark': clear ? _clearPalette() : _palette(Brightness.dark),
      'days': {for (final d in days) _iso(d): _day(d, today, items)},
    };
  }

  Map<String, Object?> _day(DateTime day, DateTime today, PlannerItems items) {
    final lunar = solarToLunar(day);
    final holidays = holidaysOn(day);
    return {
      'weekday': _l10n.weekdayLong('d${day.weekday}'),
      'label': _l10n.cellLabel(_l10n.solarText(day), _l10n.lunarText(lunar)),
      'lunarCell': _l10n.lunarCellText(lunar),
      'month': _l10n.monthOnly('${day.month}'),
      'monthTitle': _l10n.monthTitle(day.month, '${day.year}'),
      'lunar': _lunarText(lunar),
      'lunarDay': lunar.day,
      'lunarMonth': _l10n.monthOnly(_l10n.lunarMonthText(lunar)),
      'lunarTitle': _l10n.widgetLunarDay(lunar.day, lunar.month),
      'canChi': _l10n.canChiText(canChiOfDay(day)),
      'yearCanChi': _l10n.yearCanChi(
        _l10n.canChiText(canChiOfYear(lunar.year)),
      ),
      'mark': lunar.day == 1 || lunar.day == 15,
      'red': day.weekday == DateTime.sunday || holidays.any((h) => h.isDayOff),
      'items': [
        for (final h in holidays)
          _item(_l10n.holiday(h.name), 'holiday', _l10n.holidayLabel),
        for (final e in items.eventsOn(day))
          if (e.event.recurrenceType == RecurrenceType.lunar)
            _item(e.title, 'memorial', _eventNote(e, day, _lunarText(lunar)))
          else
            _item(e.title, 'event', _eventNote(e, day, _l10n.allDay)),
        for (final t in items.tasksOn(day))
          if (t.doneAt == null)
            _item(
              t.title,
              'task',
              t.dueAllDay ? _l10n.task : _l10n.timeText(t.dueAt!.toLocal()),
            ),
      ].take(maxItems).toList(),
    };
  }

  /// Dòng nhỏ dưới tên: giờ của ngày đang xem, hoặc [allDay] khi cả ngày.
  String _eventNote(Occurrence e, DateTime day, String allDay) {
    if (e.allDay) return allDay;
    if (day == e.firstDay) return _l10n.timeText(e.startAt.toLocal());
    if (day == e.lastDay) {
      return _l10n.widgetUntil(_l10n.timeText(e.endAt.toLocal()));
    }
    return allDay;
  }

  String _lunarText(LunarDate lunar) {
    final text = '${lunar.day}/${lunar.month}';
    return lunar.isLeap ? _l10n.widgetLunarLeap(text) : _l10n.widgetLunar(text);
  }

  Map<String, Object?> _item(String title, String kind, String note) => {
    'title': title,
    'kind': kind,
    'note': note,
  };

  /// Khói đen trong suốt, chữ trắng, viền mảnh; đặt trên hình nền nào cũng đọc
  /// được. Nền càng trong thì bóng dưới chữ càng đậm.
  Map<String, Object?> _clearPalette() {
    final clarity = _settings.widgetClarity / 100;
    // Viền và mặt ô nhạt dần từ 60%, tới 100% thì chỉ còn chữ.
    final edge = ((1 - clarity) * 2.5).clamp(0.0, 1.0);
    return {
      'panel': _tint(0xFF0B0D10, 1 - clarity),
      'shadow': _tint(0xFF0B0D10, ((clarity - 0.4) * 1.6).clamp(0, 0.9)),
      'card': _tint(0xFFFFFFFF, 0.06 * edge),
      'text': 0xFFFFFFFF,
      'muted': 0xD9FFFFFF,
      'accent': 0xFFFFFFFF,
      'shine': _tint(0xFFFFFFFF, 0.4 * edge),
      'today': 0xE6FFFFFF,
      'onToday': 0xFF14161A,
      'sunday': 0xFFFF9D92,
      'lunarMark': 0xFFFFD97A,
      'holiday': 0xFFFFC94D,
      'event': 0xFF7CC0FF,
      'memorial': 0xFFFF7F74,
      'task': 0xFFC4C9D1,
      'moon': 0xFFFFFFFF,
      'sky': <int>[],
      'glows': <Object>[],
    };
  }

  static int _tint(int color, double alpha) =>
      Color(color).withValues(alpha: alpha).toARGB32();

  Map<String, Object?> _palette(Brightness brightness) {
    final style = lookStyle(_settings.look, brightness);
    final dark = brightness == Brightness.dark;
    // Ngày hôm nay tô theo kiểu của từng giao diện, như lưới tháng trong app.
    final fillsCell = style.look == Look.moon || style.isGlass;
    return {
      for (final (name, color) in [
        (
          'panel',
          style.isGlass
              ? style.solidCard.withValues(alpha: 0.8)
              : style.solidCard,
        ),
        ('card', style.card),
        ('text', style.text),
        ('muted', style.muted),
        ('accent', style.accent),
        ('shine', style.shine),
        ('today', fillsCell ? style.tab : style.button),
        ('onToday', fillsCell ? style.onTab : style.onButton),
        ('sunday', style.sunday),
        ('lunarMark', style.lunarMark),
        ('holiday', style.holiday),
        ('event', style.event),
        ('memorial', style.memorial),
        ('task', taskColor),
        ('moon', dark ? style.accent : const Color(0xFFFFF6DC)),
      ])
        name: color.toARGB32(),
      'shadow': 0,
      // Trời đêm của kiểu Đêm trăng, từ trên xuống.
      'sky': [
        if (style.look == Look.moon)
          for (final color
              in dark
                  ? const [0xFF0C1130, 0xFF1B2458, 0xFF3A3473]
                  : const [0xFFC5CDF0, 0xFFE9ECFA, 0xFFF6E9DC])
            color,
      ],
      'glows': [
        for (final glow in style.glows)
          {
            'color': glow.color.toARGB32(),
            'x': glow.center.x,
            'y': glow.center.y,
            'radius': glow.radius,
          },
      ],
    };
  }

  static String _iso(DateTime day) => day.toIso8601String().substring(0, 10);
}
