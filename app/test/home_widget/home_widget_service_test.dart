import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/database.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:lichta/home_widget/home_widget_service.dart';
import 'package:lichta/l10n/app_localizations.dart';
import 'package:lichta/look/look.dart';
import 'package:lichta/recurrence/recurrence.dart';
import 'package:lichta/settings/app_settings.dart';
import 'package:lichta_widget/lichta_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../data/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late PlannerRepository repo;
  late AppSettings settings;
  late HomeWidgetService service;
  late List<Map<String, Object?>> saved;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    db = testDatabase();
    repo = PlannerRepository(db, timezone: () async => 'Asia/Ho_Chi_Minh');
    settings = await AppSettings.load();
    saved = [];
    service = HomeWidgetService(
      repository: repo,
      settings: settings,
      l10n: lookupL10n(const Locale('vi')),
      now: () => DateTime(2026, 12, 25, 9),
      save: (data) async => saved.add(data),
    );
  });
  tearDown(() async {
    await service.dispose();
    await db.close();
  });

  Future<Map<String, Object?>> day(String iso) async =>
      ((await service.data())['days']! as Map)[iso] as Map<String, Object?>;

  test('Soạn đủ chữ cho từng ngày, gửi sang Android được', () async {
    final data = await service.data();
    expect(jsonDecode(jsonEncode(data)), data);
    final days = data['days']! as Map;
    // Từ ô đầu của lưới tháng này tới 100 ngày sau.
    expect(days.keys.first, '2026-11-30');
    expect(days.keys.last, '2027-04-04');
    expect((data['version'], data['look']), (2, 'bloc'));
    final christmas = days['2026-12-25'] as Map;
    expect(christmas['weekday'], 'Thứ Sáu');
    expect(christmas['monthTitle'], 'Tháng 12, 2026');
    expect(christmas['month'], 'Tháng 12');
    expect(christmas['lunar'], '17/11 âm');
    expect(christmas['lunarDay'], 17);
    expect(christmas['lunarMonth'], 'Tháng 11');
    expect(christmas['lunarTitle'], '17 tháng 11');
    expect(christmas['lunarCell'], '17');
    expect(christmas['canChi'], 'Quý Dậu');
    expect(christmas['yearCanChi'], 'Năm Bính Ngọ');
    expect((christmas['items'] as List).single, {
      'title': 'Giáng sinh',
      'kind': 'holiday',
      'note': 'Ngày lễ',
    });
    expect(christmas['red'], false);
    final tet = days['2027-02-06'] as Map;
    expect(tet['lunarCell'], '1/1');
    expect((tet['mark'], tet['red']), (true, true));
    expect((days['2026-12-23'] as Map)['mark'], true);
  });

  test('Sự kiện, giỗ và công việc chưa xong nằm đúng ngày', () async {
    await repo.saveEvent(
      EventDraft.timed(
        title: 'Trực đêm',
        start: DateTime(2026, 12, 26, 22),
        end: DateTime(2026, 12, 27, 6),
      ),
    );
    await repo.saveEvent(
      EventDraft.allDay(
        title: 'Giỗ ông',
        firstDay: DateTime.utc(2026, 12, 28),
        lastDay: DateTime.utc(2026, 12, 28),
        recurrence: const LunarRecurrence.yearly(day: 20, month: 11),
      ),
    );
    final task = TaskDraft(
      title: 'Mua hoa',
      due: DateTime(2026, 12, 28, 17),
      dueAllDay: false,
    );
    await repo.saveTask(task);
    expect((await day('2026-12-26'))['items'], [
      {'title': 'Trực đêm', 'kind': 'event', 'note': '22:00'},
    ]);
    expect((await day('2026-12-27'))['items'], [
      {'title': 'Trực đêm', 'kind': 'event', 'note': 'Đến 06:00'},
    ]);
    expect((await day('2026-12-28'))['items'], [
      {'title': 'Giỗ ông', 'kind': 'memorial', 'note': '20/11 âm'},
      {'title': 'Mua hoa', 'kind': 'task', 'note': '17:00'},
    ]);
    await repo.setTaskDone((await repo.tasks()).single.id, true);
    expect((await day('2026-12-28'))['items'], hasLength(1));
  });

  test('Lịch hay giao diện đổi thì gửi lại', () async {
    service.start();
    await pumpEventQueue();
    expect(saved, isNotEmpty);
    final before = saved.last['dark'];
    settings.look = Look.moon;
    settings.brightness = ThemeMode.dark;
    await pumpEventQueue();
    expect(saved.last['brightness'], 'dark');
    expect(saved.last['dark'], isNot(before));
    expect(saved.last['look'], 'moon');
    expect((saved.last['dark']! as Map)['sky'], hasLength(3));
    settings.weekStart = DateTime.sunday;
    await pumpEventQueue();
    expect(saved.last['weekStart'], 7);
    expect((saved.last['days']! as Map).keys.first, '2026-11-29');
    final count = saved.length;
    await repo.saveTask(TaskDraft(title: 'Việc mới'));
    await pumpEventQueue();
    expect(saved.length, greaterThan(count));
  });

  test('Kéo độ trong suốt: nền nhạt dần, chung một kiểu', () async {
    final normal = await service.data();
    int alpha(Map<dynamic, dynamic> palette, String name) =>
        (palette[name] as int) >> 24;
    Future<Map<dynamic, dynamic>> paletteAt(int percent) async {
      settings.widgetClarity = percent;
      await pumpEventQueue();
      return saved.last['dark']! as Map;
    }

    service.start();
    final half = await paletteAt(50);
    expect((saved.last['look'], saved.last['brightness']), ('glass', 'dark'));
    expect(jsonDecode(jsonEncode(saved.last)), saved.last);
    expect(half.keys.toSet(), (normal['dark']! as Map).keys.toSet());
    expect(alpha(half, 'panel'), closeTo(128, 1));
    final more = await paletteAt(80);
    expect(alpha(more, 'panel'), closeTo(51, 1));
    // Nền càng trong thì chữ vẫn đặc, bóng chữ đậm hơn.
    expect(alpha(more, 'text'), 255);
    expect(alpha(more, 'shadow'), greaterThan(alpha(half, 'shadow')));
    // Viền còn nguyên tới 60%, rồi nhạt dần; 100% thì chỉ còn chữ.
    expect(alpha(half, 'shine'), alpha(await paletteAt(60), 'shine'));
    expect(alpha(more, 'shine'), inExclusiveRange(0, alpha(half, 'shine')));
    final full = await paletteAt(100);
    for (final name in ['panel', 'card', 'shine']) {
      expect(alpha(full, name), 0, reason: name);
    }
    expect(alpha(full, 'text'), 255);
    settings.look = Look.moon;
    await pumpEventQueue();
    expect(saved.last['look'], 'glass');
    expect((await AppSettings.load()).widgetClarity, 100);
    // Kéo về 0 thì trở lại giao diện của app.
    expect((await paletteAt(0))['shadow'], 0);
    expect(saved.last['look'], 'moon');
  });

  test('Gửi hỏng một lần thì lần sau vẫn chạy', () async {
    var broken = true;
    final fragile = HomeWidgetService(
      repository: repo,
      settings: settings,
      l10n: lookupL10n(const Locale('vi')),
      now: () => DateTime(2026, 12, 25),
      save: (data) async {
        if (broken) throw StateError('hỏng');
        saved.add(data);
      },
    );
    final report = FlutterError.onError;
    final errors = <Object>[];
    FlutterError.onError = (details) => errors.add(details.exception);
    await fragile.update();
    FlutterError.onError = report;
    expect(errors, hasLength(1));
    broken = false;
    await fragile.update();
    expect(saved, hasLength(1));
  });

  test('Bấm trên widget thì mở đúng ngày', () async {
    const channel = MethodChannel('lichta/widget');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'takeDay' ? '2026-12-25' : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final opened = <DateTime>[];
    await const LichtaWidget().listen(opened.add);
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('openDay', '2027-02-06')),
      (_) {},
    );
    expect(opened, [DateTime.utc(2026, 12, 25), DateTime.utc(2027, 2, 6)]);
  });
}
