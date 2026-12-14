import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../common.dart';

/// MO YOUNG Desk — design tokens.
///
/// A single source of truth for the rebuilt UI: colour, radius, spacing,
/// elevation and type ramp. Every new screen pulls from here so the product
/// reads as one system instead of the stock RustDesk parts.
class MzPalette {
  final bool isDark;
  final Color canvas;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceSoft;
  final Color ink;
  final Color inkSub;
  final Color muted;
  final Color stroke;
  final Color primary;
  final Color primaryDeep;
  final Color accent;
  final Color success;
  final Color warn;
  final Color danger;

  const MzPalette({
    required this.isDark,
    required this.canvas,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceSoft,
    required this.ink,
    required this.inkSub,
    required this.muted,
    required this.stroke,
    required this.primary,
    required this.primaryDeep,
    required this.accent,
    required this.success,
    required this.warn,
    required this.danger,
  });

  static const light = MzPalette(
    isDark: false,
    canvas: Color(0xFFF1F4FA),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF7F9FD),
    surfaceSoft: Color(0xFFEDF2FB),
    ink: Color(0xFF0A1020),
    inkSub: Color(0xFF34415A),
    muted: Color(0xFF7A889E),
    stroke: Color(0xFFE2E8F3),
    primary: Color(0xFF2F62FF),
    primaryDeep: Color(0xFF1B3FCC),
    accent: Color(0xFF00B3F0),
    success: Color(0xFF12A87A),
    warn: Color(0xFFD9971A),
    danger: Color(0xFFE14D5C),
  );

  static const dark = MzPalette(
    isDark: true,
    canvas: Color(0xFF070B12),
    surface: Color(0xFF0F1520),
    surfaceAlt: Color(0xFF141C2A),
    surfaceSoft: Color(0xFF1A2434),
    ink: Color(0xFFEAF1FB),
    inkSub: Color(0xFFB9C6DA),
    muted: Color(0xFF8194AC),
    stroke: Color(0xFF1E2839),
    primary: Color(0xFF4E7BFF),
    primaryDeep: Color(0xFF2D51D6),
    accent: Color(0xFF22C3FF),
    success: Color(0xFF2FC79A),
    warn: Color(0xFFF2B93C),
    danger: Color(0xFFF2606E),
  );

  static MzPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  LinearGradient get brandGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [primary, accent],
      );

  LinearGradient get railGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? const [Color(0xFF0C1220), Color(0xFF080D16)]
            : const [Color(0xFF131D33), Color(0xFF0A1120)],
      );

  Color get hairline =>
      isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F3);

  BoxShadow get cardShadow => isDark
      ? const BoxShadow(
          color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 12))
      : const BoxShadow(
          color: Color(0x0F1B2B4B), blurRadius: 26, offset: Offset(0, 10));

  BoxShadow get glowShadow => BoxShadow(
        color: primary.withValues(alpha: isDark ? 0.42 : 0.26),
        blurRadius: 26,
        offset: const Offset(0, 12),
      );
}

/// Shared metrics.
class MzSize {
  MzSize._();
  static const double rXs = 8;
  static const double rSm = 12;
  static const double rMd = 16;
  static const double rLg = 22;
  static const double railWidth = 82;
  static const double pagePadding = 22;
}

/// Type ramp. Sizes are intentionally compact: the main window is ~800x600.
class MzType {
  MzType._();

  static TextStyle display(BuildContext c) => TextStyle(
        fontSize: 30,
        height: 1.1,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: MzPalette.of(c).ink,
      );

  static TextStyle h1(BuildContext c) => TextStyle(
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: MzPalette.of(c).ink,
      );

  static TextStyle h2(BuildContext c) => TextStyle(
        fontSize: 15.5,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: MzPalette.of(c).ink,
      );

  static TextStyle body(BuildContext c) => TextStyle(
        fontSize: 13.5,
        height: 1.5,
        fontWeight: FontWeight.w400,
        color: MzPalette.of(c).inkSub,
      );

  static TextStyle small(BuildContext c) => TextStyle(
        fontSize: 12,
        height: 1.45,
        fontWeight: FontWeight.w400,
        color: MzPalette.of(c).muted,
      );

  static TextStyle label(BuildContext c) => TextStyle(
        fontSize: 10.5,
        height: 1.3,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
        color: MzPalette.of(c).muted,
      );

  static TextStyle mono(BuildContext c) => TextStyle(
        fontSize: 25,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: 2.4,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: MzPalette.of(c).ink,
      );
}

/// App-level [ThemeData] built on top of the inherited theme so existing
/// screens (dialogs, remote-session chrome) keep working while the surface
/// treatment changes everywhere at once.
class MzTheme {
  MzTheme._();

  static final ThemeData light = _build(MyTheme.lightTheme, MzPalette.light);
  static final ThemeData dark = _build(MyTheme.darkTheme, MzPalette.dark);

  static ThemeData _build(ThemeData base, MzPalette p) {
    final radius = BorderRadius.circular(MzSize.rSm);
    final outline = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: p.stroke),
    );
    return base.copyWith(
      scaffoldBackgroundColor: p.canvas,
      canvasColor: p.canvas,
      cardColor: p.surfaceAlt,
      dividerColor: p.stroke,
      hintColor: p.muted,
      disabledColor: p.muted.withValues(alpha: 0.6),
      colorScheme: base.colorScheme.copyWith(
        primary: p.primary,
        secondary: p.accent,
        surface: p.surface,
        error: p.danger,
        onPrimary: Colors.white,
      ),
      iconTheme: IconThemeData(color: p.inkSub, size: 20),
      textTheme: base.textTheme.copyWith(
        titleLarge: TextStyle(
            fontSize: 20,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: p.ink),
        titleMedium: TextStyle(
            fontSize: 15.5,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: p.ink),
        titleSmall: TextStyle(
            fontSize: 13.5,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: p.ink),
        bodyLarge: TextStyle(fontSize: 14.5, height: 1.5, color: p.inkSub),
        bodyMedium: TextStyle(fontSize: 13.5, height: 1.5, color: p.inkSub),
        bodySmall: TextStyle(fontSize: 12, height: 1.45, color: p.muted),
        labelLarge: TextStyle(
            fontSize: 14, fontWeight: FontWeight.w600, color: p.primary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceAlt,
        isDense: true,
        hintStyle: TextStyle(color: p.muted, fontWeight: FontWeight.w400),
        labelStyle: TextStyle(color: p.muted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: outline,
        enabledBorder: outline,
        disabledBorder: outline,
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: p.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: p.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: p.danger, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.transparent,
          foregroundColor: p.ink,
          side: BorderSide(color: p.stroke),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle:
              const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primary,
          textStyle:
              const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        elevation: 24,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MzSize.rLg),
          side: BorderSide(color: p.stroke),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        elevation: 16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MzSize.rMd),
          side: BorderSide(color: p.stroke),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MzSize.rSm),
        ),
        iconColor: p.inkSub,
        textColor: p.ink,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 320),
        decoration: BoxDecoration(
          color: p.isDark ? const Color(0xFF1C2637) : const Color(0xFF16203A),
          borderRadius: BorderRadius.circular(MzSize.rXs),
        ),
        textStyle: const TextStyle(
            fontSize: 12, color: Colors.white, fontWeight: FontWeight.w500),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Colors.white
              : (p.isDark ? const Color(0xFF7A889E) : const Color(0xFFB4BFD0)),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.primary : p.surfaceSoft,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.primary : p.stroke,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: BorderSide(color: p.stroke, width: 1.4),
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.primary : null,
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.primary : p.muted,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        linearTrackColor: p.surfaceSoft,
        circularTrackColor: p.surfaceSoft,
      ),
      dividerTheme: DividerThemeData(color: p.stroke, thickness: 1, space: 1),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(7),
        radius: const Radius.circular(8),
        thumbColor: WidgetStateProperty.all(
            p.isDark ? const Color(0xFF2A3550) : const Color(0xFFC7D2E4)),
      ),
    );
  }
}
