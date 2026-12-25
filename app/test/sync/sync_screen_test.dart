import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/data/planner_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';
import 'fake_server.dart';

void main() {
  late FakeServer server;
  setUp(() => server = FakeServer());

  Future<PlannerRepository> open(
    WidgetTester tester, {
    Map<String, Object> settings = const {},
    Size size = const Size(390, 844),
  }) async {
    final repo = await pumpApp(
      tester,
      now: () => DateTime(2026, 12, 25, 9, 20),
      server: server.client,
      settings: settings,
      size: size,
    );
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Đồng bộ nhiều máy'), 100);
    await tester.tap(find.text('Đồng bộ nhiều máy'));
    await tester.pumpAndSettle();
    return repo;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> signIn(
    WidgetTester tester, {
    String address = 'lich.example.com',
    String password = 'mat-khau',
  }) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), address);
    await tester.enterText(fields.at(1), 'ba');
    await tester.enterText(fields.at(2), password);
    await tap(tester, find.widgetWithText(FilledButton, 'Đăng nhập'));
  }

  /// Gỡ app để dừng đồng hồ tự đồng bộ.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }

  testWidgets('Chưa bật đồng bộ thì không gọi mạng', (tester) async {
    await open(tester);
    expect(server.requests, 0);
    await tap(tester, find.widgetWithText(FilledButton, 'Đăng nhập'));
    expect(find.text('Chưa nhập'), findsNWidgets(3));
    expect(server.requests, 0);
  });

  testWidgets('Báo lỗi địa chỉ, mật khẩu, mạng; rồi vào được', (tester) async {
    await open(tester);
    await signIn(tester, address: 'http://lich.example.com');
    expect(find.textContaining('không an toàn'), findsOneWidget);
    await signIn(tester, password: 'sai');
    expect(find.text('Sai tên hoặc mật khẩu.'), findsOneWidget);
    server.offline = true;
    await signIn(tester);
    expect(find.textContaining('Không kết nối được'), findsOneWidget);
    server.offline = false;
    await signIn(tester);
    expect(find.text('Đã đồng bộ'), findsOneWidget);
    expect(find.text('lich.example.com'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Đã đồng bộ'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Sửa lịch là tự gửi; mất mạng thì báo đang chờ', (tester) async {
    final repo = await open(tester);
    await signIn(tester);
    await repo.saveTask(TaskDraft(title: 'Tự gửi'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(server.find('Tự gửi'), isNotNull);

    server.offline = true;
    await repo.saveTask(TaskDraft(title: 'Chờ mạng'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Chưa kết nối được'), findsOneWidget);
    expect(find.textContaining('1 thay đổi đang chờ.'), findsOneWidget);

    server.offline = false;
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Đã đồng bộ'), findsOneWidget);
    expect(server.find('Chờ mạng'), isNotNull);
    await close(tester);
  });

  testWidgets('Đổi mật khẩu, đăng xuất, xoá tài khoản', (tester) async {
    await open(tester);
    await signIn(tester);
    await tap(tester, find.text('Đổi mật khẩu'));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'sai');
    await tester.enterText(fields.at(1), 'mat-khau-moi');
    final change = find.widgetWithText(FilledButton, 'Đổi mật khẩu');
    await tap(tester, change);
    expect(find.text('Mật khẩu hiện tại không đúng.'), findsOneWidget);
    await tester.enterText(fields.at(0), 'mat-khau');
    await tap(tester, change);
    expect(find.textContaining('Đã đổi mật khẩu.'), findsOneWidget);

    await tap(tester, find.text('Đăng xuất'));
    await tap(tester, find.widgetWithText(FilledButton, 'Đăng xuất'));
    // Địa chỉ và tên được điền sẵn cho lần sau.
    expect(find.text('lich.example.com'), findsWidgets);
    await signIn(tester, password: 'mat-khau-moi');

    await tap(tester, find.text('Xoá tài khoản'));
    await tester.enterText(find.byType(TextFormField), 'mat-khau-moi');
    await tap(tester, find.widgetWithText(FilledButton, 'Xoá'));
    expect(find.text('Đã xoá tài khoản'), findsOneWidget);
    expect(server.tokens, isEmpty);
    await close(tester);
  });

  testWidgets('Phiên bị huỷ thì mời đăng nhập lại', (tester) async {
    await open(tester);
    await signIn(tester);
    server.tokens.clear();
    await tap(tester, find.text('Đồng bộ ngay'));
    expect(find.text('Cần đăng nhập lại'), findsOneWidget);
    await tap(tester, find.text('Đăng nhập lại'));
    expect(find.widgetWithText(FilledButton, 'Đăng nhập'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Máy nhỏ, chữ to: không tràn ở cả bốn giao diện', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final look in ['bloc', 'clean', 'moon', 'glass']) {
      server = FakeServer();
      await open(tester, settings: {'look': look}, size: const Size(320, 640));
      await signIn(tester);
      server.offline = true;
      await tap(tester, find.text('Đồng bộ ngay'));
      expect(find.text('Chưa kết nối được'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Đổi mật khẩu'), 100);
      await tap(tester, find.text('Đổi mật khẩu'));
      expect(tester.takeException(), isNull);
      await close(tester);
    }
  });
}
