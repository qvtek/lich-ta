import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../look/look.dart';
import '../lunar/age.dart';

/// Cách xem lịch, theo thứ tự trên thanh chọn.
enum CalendarView { month, week, day, list }

/// Cài đặt của riêng máy này, không nằm trong file sao lưu.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._store);

  static const _weekStartKey = 'weekStart';
  static const _viewKey = 'calendarView';
  static const _lookKey = 'look';
  static const _brightnessKey = 'brightness';
  static const _widgetClarityKey = 'widgetClarity';
  static const _personKey = 'person';
  static const _partnerKey = 'partner';

  /// Null khi không mở được chỗ lưu: vẫn chạy, chỉ là không nhớ cho lần sau.
  final SharedPreferencesWithCache? _store;

  late int _weekStart = _readWeekStart();
  late CalendarView _view = _readEnum(
    _viewKey,
    CalendarView.values,
    CalendarView.month,
  );
  late Look _look = _readEnum(_lookKey, Look.values, Look.bloc);
  late ThemeMode _brightness = _readEnum(
    _brightnessKey,
    ThemeMode.values,
    ThemeMode.system,
  );
  late int _widgetClarity =
      (_read((store) => store.getInt(_widgetClarityKey)) ?? 0).clamp(0, 100);

  late Person? _person = Person.decode(
    _read((store) => store.getString(_personKey)),
  );
  late Person? _partner = Person.decode(
    _read((store) => store.getString(_partnerKey)),
  );

  static Future<AppSettings> load() async {
    try {
      return AppSettings._(
        await SharedPreferencesWithCache.create(
          cacheOptions: const SharedPreferencesWithCacheOptions(
            allowList: {
              _weekStartKey,
              _viewKey,
              _lookKey,
              _brightnessKey,
              _widgetClarityKey,
              _personKey,
              _partnerKey,
            },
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

  Look get look => _look;

  set look(Look value) {
    if (value == _look) return;
    _look = value;
    _save((store) => store.setString(_lookKey, value.name));
    notifyListeners();
  }

  /// Sáng, tối hay theo máy.
  ThemeMode get brightness => _brightness;

  set brightness(ThemeMode value) {
    if (value == _brightness) return;
    _brightness = value;
    _save((store) => store.setString(_brightnessKey, value.name));
    notifyListeners();
  }

  /// Widget trên màn hình chính trong suốt bao nhiêu phần trăm; 0 thì theo
  /// kiểu của [look].
  int get widgetClarity => _widgetClarity;

  set widgetClarity(int value) {
    if (value == _widgetClarity) return;
    _widgetClarity = value;
    _save((store) => store.setInt(_widgetClarityKey, value));
    notifyListeners();
  }

  /// Người xem tuổi lần gần nhất, và người so cùng. Chỉ nằm trong máy này.
  Person? get person => _person;

  set person(Person? value) {
    if (value == _person) return;
    _person = value;
    _savePerson(_personKey, value);
  }

  Person? get partner => _partner;

  set partner(Person? value) {
    if (value == _partner) return;
    _partner = value;
    _savePerson(_partnerKey, value);
  }

  void _savePerson(String key, Person? value) {
    _save(
      (store) => value == null
          ? store.remove(key)
          : store.setString(key, value.encode()),
    );
    notifyListeners();
  }

  int _readWeekStart() => _read((store) => store.getInt(_weekStartKey)) == 7
      ? DateTime.sunday
      : DateTime.monday;

  T _readEnum<T extends Enum>(String key, List<T> values, T fallback) =>
      values.asNameMap()[_read((store) => store.getString(key))] ?? fallback;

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
