import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';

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

/// Thẻ có tên và các dòng nhãn, nội dung.
class FactCard extends StatelessWidget {
  const FactCard({super.key, required this.title, required this.rows});

  final String title;
  final List<(String, InlineSpan)> rows;

  @override
  Widget build(BuildContext context) {
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final value = text.bodyMedium!.copyWith(
      color: style.text,
      letterSpacing: 0,
      height: 1.4,
    );
    return LookCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: text.titleMedium?.copyWith(
                color: style.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Table(
              columnWidths: const {
                0: FlexColumnWidth(3),
                1: FlexColumnWidth(8),
              },
              children: [
                for (final (label, content) in rows)
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(0, 3, 8, 3),
                        child: Text(
                          label,
                          style: value.copyWith(color: style.muted),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text.rich(content, style: value),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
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
