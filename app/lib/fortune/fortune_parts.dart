import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import '../lunar/can_chi.dart';

/// Danh sách cuộn của một thẻ con, cuối trang có dòng nhắc chỉ để tham khảo.
class FortuneList extends StatelessWidget {
  const FortuneList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.only(top: 6, bottom: bottomGap(context)),
    children: [
      ...children,
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
        child: Text(
          L10n.of(context).fortuneNote,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: LookStyle.of(context).muted),
        ),
      ),
    ],
  );
}

/// Thẻ có tên và nội dung bên dưới.
class TitledCard extends StatelessWidget {
  const TitledCard({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => LookCard(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: LookStyle.of(context).accent,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    ),
  );
}

/// Một dòng trong [FactCard]; có [onTap] thì bấm vào để coi giải thích.
typedef Fact = ({String label, Widget child, VoidCallback? onTap});

Fact fact(String label, InlineSpan content, {VoidCallback? onTap}) =>
    (label: label, child: Text.rich(content), onTap: onTap);

/// Một dòng nhãn và nội dung.
class FactRow extends StatelessWidget {
  const FactRow(this.row, {super.key});

  final Fact row;

  @override
  Widget build(BuildContext context) {
    final style = LookStyle.of(context);
    final value = Theme.of(context).textTheme.bodyMedium!
        .copyWith(color: style.text, letterSpacing: 0, height: 1.4);
    final (:label, :child, :onTap) = row;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: onTap == null ? 0 : 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(label, style: value.copyWith(color: style.muted)),
                ),
              ),
              Expanded(
                flex: 5,
                child: DefaultTextStyle(style: value, child: child),
              ),
              if (onTap != null)
                Icon(Icons.chevron_right, size: 20, color: style.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thẻ có tên và các dòng nhãn, nội dung.
class FactCard extends StatelessWidget {
  const FactCard({super.key, required this.title, required this.rows});

  final String title;
  final List<Fact> rows;

  @override
  Widget build(BuildContext context) => TitledCard(
    title: title,
    child: Column(children: [for (final row in rows) FactRow(row)]),
  );
}

/// Chữ chính đậm, phần giải thích nhạt trong ngoặc.
TextSpan strong(
  BuildContext context,
  String main, {
  String? note,
  Color? color,
}) => TextSpan(
  children: [
    TextSpan(
      text: main,
      style: TextStyle(fontWeight: FontWeight.w600, color: color),
    ),
    if (note != null)
      TextSpan(
        text: ' ($note)',
        style: TextStyle(color: LookStyle.of(context).muted),
      ),
  ],
);

/// Nền của mảng nổi bật: trời đêm ở kiểu Đêm trăng, giấy ở Lịch bloc, còn lại
/// như thẻ thường.
class HighlightPanel extends StatelessWidget {
  const HighlightPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = LookStyle.of(context);
    final Decoration? decoration = switch (style.look) {
      Look.bloc => BoxDecoration(
        color: BlocPaper.cream,
        borderRadius: BorderRadius.circular(18),
      ),
      Look.moon => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: nightSky(Theme.of(context).brightness),
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      Look.clean || Look.glass => null,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: decoration == null
          ? LookPanel(child: child)
          : DecoratedBox(decoration: decoration, child: child),
    );
  }
}

/// Hình con giáp một nét, tô theo màu giao diện.
class ZodiacIcon extends StatelessWidget {
  const ZodiacIcon(this.chi, {super.key, required this.size, this.color});

  final Chi chi;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(
      String.fromCharCode(0xE000 + chi.index),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontFamily: 'ConGiap',
        fontSize: size,
        height: 1.15,
        letterSpacing: 0,
        fontWeight: FontWeight.w400,
        color: color ?? LookStyle.of(context).text,
      ),
    ),
  );
}

/// Nút tròn dài để chọn một trong nhiều mục.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.name,
    required this.onTap,
    this.selected = false,
    this.outlined = false,
    this.onRemove,
    this.removeLabel,
  });

  final String name;
  final bool selected;
  final bool outlined;
  final VoidCallback onTap;

  /// Có thì hiện dấu x ở cuối.
  final VoidCallback? onRemove;
  final String? removeLabel;

  @override
  Widget build(BuildContext context) {
    final style = LookStyle.of(context);
    final color = selected ? style.onTab : style.muted;
    final button = InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: EdgeInsets.only(
              left: 14,
              right: onRemove == null ? 14 : 4,
            ),
            child: Text(
              name,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
    final pill = LookPanel(
      radius: 22,
      color: selected
          ? style.tab
          : outlined
          ? Colors.transparent
          : null,
      child: onRemove == null
          ? button
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                button,
                IconButton(
                  tooltip: removeLabel,
                  onPressed: onRemove,
                  color: color,
                  iconSize: 18,
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 44,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: outlined
          ? DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(
                shape: StadiumBorder(
                  side: BorderSide(color: style.muted.withValues(alpha: 0.5)),
                ),
              ),
              child: pill,
            )
          : pill,
    );
  }
}

/// Hàng nút cuộn ngang.
class PillRow extends StatelessWidget {
  const PillRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Row(spacing: 8, children: children),
  );
}

/// Bảng trượt từ dưới lên để giải thích.
Future<T?> showFortuneSheet<T>(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext context, TextStyle body) children,
}) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) {
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final body = text.bodyMedium!.copyWith(
      color: style.text,
      letterSpacing: 0,
      height: 1.45,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              title,
              style: text.titleLarge?.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: style.accent,
              ),
            ),
            ...children(context, body),
          ],
        ),
      ),
    );
  },
);
