import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../settings/app_settings.dart';
import 'look.dart';
import 'look_widgets.dart';

/// Chọn kiểu giao diện bằng hình thu nhỏ, và sáng hay tối.
class LookPicker extends StatelessWidget {
  const LookPicker({super.key});

  static String _name(L10n l10n, Look look) => switch (look) {
    Look.bloc => l10n.lookBloc,
    Look.clean => l10n.lookClean,
    Look.moon => l10n.lookMoon,
    Look.glass => l10n.lookGlass,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final settings = SettingsScope.of(context);
    final title = Theme.of(context).textTheme.titleMedium;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.look, style: title),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              for (final look in Look.values)
                Expanded(
                  child: _Choice(
                    look: look,
                    name: _name(l10n, look),
                    selected: look == settings.look,
                    onTap: () => settings.look = look,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(l10n.brightness, style: title),
          const SizedBox(height: 10),
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                for (final (mode, name) in [
                  (ThemeMode.system, l10n.brightnessSystem),
                  (ThemeMode.light, l10n.brightnessLight),
                  (ThemeMode.dark, l10n.brightnessDark),
                ])
                  ButtonSegment(value: mode, label: Text(name)),
              ],
              selected: {settings.brightness},
              onSelectionChanged: (modes) => settings.brightness = modes.single,
            ),
          ),
          // Chỉ Android mới có widget.
          if (defaultTargetPlatform == TargetPlatform.android)
            const _WidgetClarity(),
        ],
      ),
    );
  }
}

/// Thanh kéo độ trong suốt của widget; thả tay mới lưu và vẽ lại widget.
class _WidgetClarity extends StatefulWidget {
  const _WidgetClarity();

  @override
  State<_WidgetClarity> createState() => _WidgetClarityState();
}

class _WidgetClarityState extends State<_WidgetClarity> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context).textTheme;
    final settings = SettingsScope.of(context);
    final value = _dragging ?? settings.widgetClarity.toDouble();
    String name(double value) => value == 0
        ? l10n.widgetClarityOff
        : l10n.widgetClarityValue(value.round());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(l10n.widgetClarity, style: theme.titleMedium),
            Text(name(value), style: theme.labelLarge),
          ],
        ),
        Slider(
          padding: const EdgeInsets.symmetric(vertical: 14),
          max: 100,
          divisions: 20,
          value: value,
          semanticFormatterCallback: name,
          onChanged: (value) => setState(() => _dragging = value),
          onChangeEnd: (value) {
            settings.widgetClarity = value.round();
            setState(() => _dragging = null);
          },
        ),
        Text(l10n.widgetClarityHint, style: theme.bodySmall),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.look,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final Look look;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = LookStyle.of(context).accent;
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: name,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? accent : Colors.transparent,
                  width: 2.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: AspectRatio(
                  aspectRatio: 0.62,
                  child: CustomPaint(
                    painter: _PreviewPainter(lookStyle(look, theme.brightness)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? accent : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Màn hình tháng vẽ thu nhỏ, đủ để thấy màu và bố cục.
class _PreviewPainter extends CustomPainter {
  const _PreviewPainter(this.style);

  final LookStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    BackdropPainter(style).paint(canvas, size);
    // Vẽ theo khung 62 x 100 rồi phóng cho vừa.
    canvas.scale(size.width / 62, size.height / 100);
    void box(double x, double y, double w, double h, double r, Color color) =>
        canvas.drawRRect(
          RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(r)),
          Paint()..color = color,
        );
    box(6, 8, 24, 4, 2, style.text);
    var top = 18.0;
    final step = style.look == Look.clean ? 12.0 : 8.5;
    switch (style.look) {
      case Look.bloc:
        canvas.save();
        canvas.clipRRect(
          RRect.fromLTRBR(5, 16, 57, 38, const Radius.circular(4)),
        );
        box(5, 16, 28, 22, 0, const Color(0xFFC1291F));
        box(33, 16, 24, 22, 0, const Color(0xFFFFF6E6));
        canvas.restore();
        box(14, 21, 10, 12, 2, const Color(0xFFFFF6E6));
        box(41, 22, 8, 7, 2, const Color(0xFFC1291F));
        top = 44;
      case Look.clean:
        top = 20;
      case Look.moon || Look.glass:
        box(4, 16, 54, 46, 6, style.card);
        if (style.isGlass) {
          canvas.drawRRect(
            RRect.fromLTRBR(4, 16, 58, 62, const Radius.circular(6)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8
              ..color = style.shine,
          );
        }
        top = 20;
    }
    for (var row = 0; row < 5; row++) {
      for (var i = 0; i < 7; i++) {
        final x = 8 + i * 7.0;
        final y = top + row * step;
        final chosen = row == 3 && i == 4;
        if (chosen) {
          box(x - 1.6, y - 1.6, 6.8, 6.8, 2, switch (style.look) {
            Look.bloc || Look.clean => style.button,
            Look.moon || Look.glass => style.tab,
          });
        }
        box(x, y, 3.6, 3.6, 1.2, i == 6 ? style.sunday : style.text);
        if (style.look == Look.clean && (row * 7 + i) % 9 == 4) {
          box(x - 1.4, y + 5.4, 6.4, 2.6, 0.8, style.event);
        }
      }
    }
    if (style.look == Look.moon || style.isGlass) {
      canvas.drawCircle(
        const Offset(11, 71),
        4.5,
        Paint()
          ..color = style.isGlass
              ? const Color(0xFFFFFFFF)
              : const Color(0xFFE9BE5A),
      );
      box(19, 69, 28, 4, 2, style.text);
      box(5, 80, 52, 8, 4, style.card);
    } else {
      box(5, 88, 52, 7, 3, style.card);
    }
  }

  @override
  bool shouldRepaint(_PreviewPainter old) => old.style != style;
}
