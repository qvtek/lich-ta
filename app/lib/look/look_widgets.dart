import 'dart:math';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../lunar/lunar_calendar.dart';
import 'look.dart';

/// Nền phía sau mỗi màn hình: màu trơn, riêng kiểu kính có các vệt màu loang.
class LookBackdrop extends StatelessWidget {
  const LookBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: BackdropPainter(LookStyle.of(context)),
    child: child,
  );
}

class BackdropPainter extends CustomPainter {
  const BackdropPainter(this.style);

  final LookStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(rect)
      ..drawRect(rect, Paint()..color = style.background);
    for (final glow in style.glows) {
      final center = glow.center.alongSize(size);
      final radius = glow.radius * min(size.width, size.height * 0.8);
      final circle = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              glow.color,
              glow.color.withValues(alpha: 0.55),
              glow.color.withValues(alpha: 0),
            ],
            stops: const [0, 0.5, 1],
          ).createShader(circle),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BackdropPainter old) => old.style != style;
}

/// Tấm nền bo góc của thẻ, lưới tháng, thanh chọn. Kiểu kính có viền sáng.
class LookPanel extends StatelessWidget {
  const LookPanel({
    super.key,
    required this.child,
    this.radius,
    this.color,
    this.blur = false,
  });

  final Widget child;
  final double? radius;
  final Color? color;

  /// Làm mờ thứ nằm phía sau. Chỉ bật khi có nội dung cuộn qua bên dưới, vì
  /// tốn sức máy.
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final style = LookStyle.of(context);
    final corner = BorderRadius.circular(radius ?? (style.isGlass ? 22 : 16));
    Widget panel = CustomPaint(
      painter: _PanelPainter(style, corner, color ?? style.card),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: corner,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
    if (blur) {
      panel = ClipRRect(
        borderRadius: corner,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: panel,
        ),
      );
    }
    return panel;
  }
}

class _PanelPainter extends CustomPainter {
  const _PanelPainter(this.style, this.corner, this.color);

  final LookStyle style;
  final BorderRadius corner;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(corner.toRRect(rect), Paint()..color = color);
    if (!style.isGlass) return;
    // Ánh sáng hắt từ góc trên trái và dưới phải như mép kính thật.
    final shine = style.shine;
    canvas
      ..drawRRect(
        corner.toRRect(rect),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              shine.withValues(alpha: shine.a * 0.22),
              shine.withValues(alpha: 0),
            ],
            stops: const [0, 0.5],
          ).createShader(rect),
      )
      ..drawRRect(
        corner.toRRect(rect).deflate(0.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              shine,
              shine.withValues(alpha: shine.a * 0.25),
              shine.withValues(alpha: shine.a * 0.25),
              shine.withValues(alpha: shine.a * 0.8),
            ],
            stops: const [0, 0.35, 0.65, 1],
          ).createShader(rect),
      );
  }

  @override
  bool shouldRepaint(_PanelPainter old) =>
      old.style != style || old.corner != corner || old.color != color;
}

/// Thanh chọn cách xem nằm dưới tên màn hình.
class LookTabBar extends StatelessWidget implements PreferredSizeWidget {
  const LookTabBar({
    super.key,
    required this.controller,
    required this.names,
    this.onTap,
  });

  final TabController controller;
  final List<String> names;
  final ValueChanged<int>? onTap;

  @override
  Size get preferredSize => const Size.fromHeight(50);

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: LookPanel(
        radius: LookStyle.of(context).isGlass ? 24 : 13,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: TabBar(
            controller: controller,
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            onTap: onTap,
            tabs: [
              for (final name in names)
                Tab(
                  height: 34,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(name)),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Tờ lịch bloc: nửa đỏ và nửa kem.
class BlocPaper extends StatelessWidget {
  const BlocPaper({
    super.key,
    required this.red,
    required this.paper,
    this.height = 156,
  });

  final List<Widget> red;
  final List<Widget> paper;
  final double height;

  static const redColor = Color(0xFFC1291F);
  static const cream = Color(0xFFFFF6E6);
  static const ink = Color(0xFF2A1D16);
  static const brown = Color(0xFF9A4A22);
  static const faint = Color(0xFF735E4D);

  static TextStyle digits(double size, Color color) => TextStyle(
    fontFamily: 'LichTaSo',
    fontFeatures: const [FontFeature.liningFigures()],
    fontSize: size,
    height: 1.12,
    letterSpacing: 0,
    color: color,
  );

  static Widget _half(int flex, Color color, List<Widget> children) => Expanded(
    flex: flex,
    child: ColoredBox(
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        // Tờ lịch cao cố định, chữ to quá thì co lại cho vừa.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      boxShadow: const [
        BoxShadow(
          color: Color(0x33000000),
          blurRadius: 14,
          offset: Offset(0, 5),
        ),
      ],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_half(8, redColor, red), _half(7, cream, paper)],
    ),
  );
}

/// Màu chữ cho điều tốt, đọc được trên mọi giao diện.
Color goodColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF7FDDA8)
    : const Color(0xFF17663F);

/// Màu chữ cho điều nên tránh.
Color badColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFF9A8C)
    : const Color(0xFFA8261B);

/// Thẻ cho một sự kiện, công việc hoặc ngày lễ.
class LookCard extends StatelessWidget {
  const LookCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: LookPanel(
      child: ListTileTheme.merge(
        titleTextStyle: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontSize: 15,
          letterSpacing: 0,
          color: LookStyle.of(context).text,
        ),
        visualDensity: const VisualDensity(vertical: -2),
        child: child,
      ),
    ),
  );
}

/// Vạch màu đứng đầu thẻ, cho biết loại.
class ColorBar extends StatelessWidget {
  const ColorBar(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 4,
    height: 34,
    decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
  );
}

/// Chỗ chừa dưới cùng để nút thêm và thanh dưới không che mất nội dung.
double bottomGap(BuildContext context) => LookStyle.of(context).isGlass
    ? MediaQuery.paddingOf(context).bottom + 16
    : 88;

/// Mặt trăng của ngày âm [lunar], tròn khuyết đúng theo ngày.
class MoonDisc extends StatelessWidget {
  const MoonDisc({super.key, required this.lunar, this.size = 48});

  final LunarDate lunar;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = LookStyle.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      size: Size.square(size),
      painter: MoonPainter(
        day: lunar.day,
        lit: style.isGlass
            ? Colors.white
            : dark
            ? const Color(0xFFF4D58A)
            : const Color(0xFFE0A72E),
        shade: style.muted.withValues(alpha: 0.28),
      ),
    );
  }
}

class MoonPainter extends CustomPainter {
  const MoonPainter({
    required this.day,
    required this.lit,
    required this.shade,
  });

  final int day;
  final Color lit;
  final Color shade;

  /// Phần trong chu kỳ trăng: 0 là không trăng, 0,5 là rằm.
  static double phase(int day) => ((day - 1) / 29.53).clamp(0, 1);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final disc = Rect.fromCircle(center: Offset(r, r), radius: r);
    canvas.drawOval(disc, Paint()..color = shade);
    final p = phase(day);
    final k = cos(2 * pi * p);
    // Trăng non sáng bên phải, trăng già sáng bên trái.
    final half = Path()
      ..addArc(disc, p < 0.5 ? -pi / 2 : pi / 2, pi)
      ..close();
    final middle = Path()
      ..addOval(
        Rect.fromCenter(
          center: disc.center,
          width: 2 * r * k.abs(),
          height: 2 * r,
        ),
      );
    canvas.drawPath(
      Path.combine(
        k > 0 ? PathOperation.difference : PathOperation.union,
        half,
        middle,
      ),
      Paint()..color = lit,
    );
  }

  @override
  bool shouldRepaint(MoonPainter old) =>
      old.day != day || old.lit != lit || old.shade != shade;
}
