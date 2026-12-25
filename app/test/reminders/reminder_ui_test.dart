import 'package:flutter_test/flutter_test.dart';
import 'package:lichta/reminders/reminder_service.dart';
import 'package:material_ui/material_ui.dart';

import '../pump_app.dart';
import 'fake_notifier.dart';

void main() {
  DateTime now() => DateTime(2026, 12, 25, 9, 20);
  late FakeNotifier notifier;
  setUp(() => notifier = FakeNotifier());

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> newEvent(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Thêm'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Sự kiện');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), 'Họp');
  }

  testWidgets('Lưu mục có lời nhắc lần đầu thì giải thích rồi xin quyền', (
    tester,
  ) async {
    notifier.enabled = false;
    await pumpApp(tester, now: now, notifier: notifier);
    await newEvent(tester);
    expect(find.text('Trước 15 phút'), findsOneWidget);
    await tapText(tester, 'Lưu');
    expect(find.text('Cho Lịch Ta gửi thông báo?'), findsOneWidget);
    await tapText(tester, 'Cho phép');
    expect(notifier.asked, 1);
    expect(notifier.inOrder.single.fireAt, DateTime(2026, 12, 25, 9, 45));
  });

  testWidgets('Để sau thì không hỏi lại trong lần mở app đó', (tester) async {
    notifier.enabled = false;
    await pumpApp(tester, now: now, notifier: notifier);
    await newEvent(tester);
    await tapText(tester, 'Lưu');
    await tapText(tester, 'Để sau');
    await newEvent(tester);
    await tapText(tester, 'Lưu');
    expect(find.text('Cho Lịch Ta gửi thông báo?'), findsNothing);
    expect(notifier.asked, 0);
  });

  testWidgets('Giỗ tự có lời nhắc trước 1 ngày; thêm, bỏ lời nhắc', (
    tester,
  ) async {
    await pumpApp(tester, now: now, notifier: notifier);
    await newEvent(tester);
    await tapText(tester, 'Lặp lại');
    await tapText(tester, 'Hằng năm theo ngày âm (giỗ)');
    expect(find.text('Trước 1 ngày, lúc 08:00'), findsOneWidget);
    expect(find.text('Trước 15 phút'), findsNothing);
    await tapText(tester, 'Thêm lời nhắc');
    await tapText(tester, 'Trước 1 ngày');
    await tapText(tester, 'Trước 3 ngày');
    await tapText(tester, 'Xong');
    expect(find.text('Trước 3 ngày, lúc 08:00'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(InputChip, 'Trước 1 ngày, lúc 08:00'),
        matching: find.byType(Icon),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trước 1 ngày, lúc 08:00'), findsNothing);
  });

  testWidgets('Công việc có giờ thì nhắc đúng giờ', (tester) async {
    await pumpApp(tester, now: now, notifier: notifier);
    await tester.tap(find.byTooltip('Thêm'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Công việc');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tên'), 'Gọi');
    expect(find.text('Không nhắc'), findsOneWidget);
    await tapText(tester, 'Hạn: T6, 25/12/2026');
    await tapText(tester, '26');
    await tapText(tester, 'OK');
    await tapText(tester, 'Thêm giờ');
    await tapText(tester, 'OK');
    expect(find.text('Đúng giờ'), findsOneWidget);
    await tapText(tester, 'Lưu');
    expect(notifier.inOrder.single.fireAt, DateTime(2026, 12, 26, 9));
  });

  testWidgets('Bấm thông báo thì mở đúng ngày', (tester) async {
    late ReminderService service;
    await pumpApp(
      tester,
      now: now,
      notifier: notifier,
      onService: (s) => service = s..openDay.value = DateTime.utc(2027, 2, 6),
    );
    expect(find.text('Thứ Bảy, 6 tháng 2, 2027'), findsOneWidget);
    await tapText(tester, 'Công việc');
    service.openDay.value = DateTime.utc(2026, 12, 28);
    await tester.pumpAndSettle();
    expect(find.text('Thứ Hai, 28 tháng 12, 2026'), findsOneWidget);
  });

  testWidgets('Trang nhắc giờ: bật quyền, thử thông báo', (tester) async {
    notifier.enabled = false;
    await pumpApp(tester, now: now, notifier: notifier);
    await tester.tap(find.byTooltip('Thêm mục khác'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhắc giờ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bật thông báo'));
    await tester.pumpAndSettle();
    expect(find.text('Thông báo đang bật'), findsOneWidget);
    await tester.tap(find.text('Thử thông báo'));
    await tester.pumpAndSettle();
    expect(
      notifier.tests.single.fireAt,
      now().add(const Duration(seconds: 10)),
    );
  });
}
