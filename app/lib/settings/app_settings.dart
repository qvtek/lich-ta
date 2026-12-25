import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cách xem lịch, theo thứ tự trên thanh chọn.
enum CalendarView { month, week, day, list }

/// Cài đặt của riêng máy này, không nằm trong file sao lưu.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._store);

  static const _weekStartKey = 'weekStart';
  static const _viewKey = 'calendarView';

  /// Null khi không mở được chỗ lưu: vẫn chạy, chỉ là không nhớ cho lần sau.
  final SharedPreferencesWithCache? _store;

  late int _weekStart = _readWeekStart();
  late CalendarView _view = _readView();

  static Future<AppSettings> load() async {
    try {
      return AppSettings._(
        await SharedPreferencesWithCache.create(
          cacheOptions: const SharedPreferencesWithCacheOptions(
            allowList: {_weekStartKey, _viewKey},
          ),
        ),
      );
    } catch (error, stack) {
      // Mất cài đặt thì lịch vẫn phải mở được.
      _report(error, stack);
      return AppSettings._(null);
    }
  }

  /// Ngày đầu tuần: thứ Hai hoặc Chủ Nhật, theo số của [DateTime.weekday].
  int get weekStart => _weekStart;

  set weekStart(int value) {
    if (value == _weekStart) return;
    _weekStart = value;
    _save((store) => store.setInt(_weekStartKey, value));
    notifyListeners();
  }

  /// Kiểu xem dùng lần gần nhất. Chỉ đọc lúc mở app nên đổi thì không báo.
  CalendarView get view => _view;

  set view(CalendarView value) {
    if (value == _view) return;
    _view = value;
    _save((store) => store.setString(_viewKey, value.name));
  }

  int _readWeekStart() => _read((store) => store.getInt(_weekStartKey)) == 7
      ? DateTime.sunday
      : DateTime.monday;

  CalendarView _readView() {
    final name = _read((store) => store.getString(_viewKey));
    return CalendarView.values.asNameMap()[name] ?? CalendarView.month;
  }

  T? _read<T>(T? Function(SharedPreferencesWithCache store) read) {
    final store = _store;
    if (store == null) return null;
    try {
      return read(store);
    } on TypeError {
      return null;
    }
  }

  Future<void> _save(
    Future<void> Function(SharedPreferencesWithCache store) write,
  ) async {
    final store = _store;
    if (store == null) return;
    try {
      await write(store);
    } catch (error, stack) {
      _report(error, stack);
    }
  }

  static void _report(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
}

/// Đưa [AppSettings] xuống mọi màn hình; đổi cài đặt thì vẽ lại.
class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;

  /// Lấy cài đặt mà không theo dõi thay đổi, dùng được trong `initState`.
  static AppSettings read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}
