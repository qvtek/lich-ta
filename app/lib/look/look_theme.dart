import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';

/// Theme cho cả app theo kiểu giao diện [look].
ThemeData lookTheme(Look look, Brightness brightness) {
  final s = lookStyle(look, brightness);
  final dark = brightness == Brightness.dark;
  Color over(Color color, double opacity) =>
      Color.alphaBlend(color.withValues(alpha: opacity), s.solidCard);
  final base = ColorScheme.fromSeed(
    seedColor: look == Look.moon || look == Look.glass
        ? const Color(0xFF33428F)
        : const Color(0xFFC1291F),
    brightness: brightness,
  );
  final colors = base.copyWith(
    primary: s.accent,
    onPrimary: s.onAccent,
    secondaryContainer: over(s.accent, 0.16),
    onSecondaryContainer: s.text,
    tertiary: s.event,
    tertiaryContainer: over(s.event, dark ? 0.42 : 0.28),
    onTertiaryContainer: s.text,
    surface: s.isGlass ? s.solidCard : s.background,
    onSurface: s.text,
    onSurfaceVariant: s.muted,
    surfaceContainerLowest: s.solidCard,
    surfaceContainerLow: s.solidCard,
    surfaceContainer: s.solidCard,
    surfaceContainerHigh: s.solidCard,
    surfaceContainerHighest: over(s.text, 0.1),
    surfaceTint: Colors.transparent,
    outline: s.muted,
    outlineVariant: s.line,
  );
  final theme = ThemeData(
    colorScheme: colors,
    fontFamily: 'BeVietnamPro',
    scaffoldBackgroundColor: s.isGlass ? Colors.transparent : s.background,
    extensions: [s],
  );
  final text = theme.textTheme;
  return theme.copyWith(
    textTheme: text.copyWith(
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: s.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        color: s.text,
      ),
      // Nền trong suốt nên phải tự nói màu biểu tượng của thanh trạng thái.
      systemOverlayStyle:
          (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(statusBarColor: Colors.transparent),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: s.button,
      foregroundColor: s.onButton,
      elevation: s.isGlass ? 0 : 4,
      highlightElevation: s.isGlass ? 0 : 6,
      shape: s.isGlass
          ? CircleBorder(side: BorderSide(color: s.shine))
          : RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: s.nav,
      elevation: 0,
      indicatorColor: over(s.accent, 0.18),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected) ? s.accent : s.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? s.accent : s.muted,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: ShapeDecoration(
        color: s.tab,
        shape: s.isGlass
            ? StadiumBorder(side: BorderSide(color: s.line))
            : RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      labelColor: s.onTab,
      unselectedLabelColor: s.muted,
      labelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      unselectedLabelStyle: text.labelLarge,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dividerTheme: DividerThemeData(color: s.line),
  );
}
