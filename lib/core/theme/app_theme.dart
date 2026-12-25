import 'package:flutter/material.dart';

/// SaveMate visual tokens: a "savings passbook" look — deep forest ink,
/// jade for progress, coin gold for money moments, and a soft paper background.
abstract final class AppTheme {
  // Brand palette (light).
  static const Color ink = Color(0xFF0E2A25);
  static const Color jade = Color(0xFF1E7F67);
  static const Color jadeSoft = Color(0xFFDCEFE6);
  static const Color gold = Color(0xFFD99A1E);
  static const Color goldSoft = Color(0xFFFBEFD5);
  static const Color paper = Color(0xFFF4F6F1);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color line = Color(0xFFE1E7DF);

  // Dark palette.
  static const Color darkPaper = Color(0xFF0B1714);
  static const Color darkSurface = Color(0xFF13231F);
  static const Color darkSurfaceHigh = Color(0xFF1A2E29);
  static const Color darkLine = Color(0xFF253D37);
  static const Color darkJade = Color(0xFF4FC3A1);
  static const Color darkGold = Color(0xFFF0B94A);

  static const List<FontFeature> tabularNumbers = [
    FontFeature.tabularFigures(),
  ];

  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Background of the dark "passbook cover" hero, in both modes.
  static Color heroColor(BuildContext context) =>
      _isDark(context) ? darkSurfaceHigh : ink;

  static Color coin(BuildContext context) => _isDark(context) ? darkGold : gold;

  static Color coinSoft(BuildContext context) =>
      _isDark(context) ? darkGold.withValues(alpha: 0.16) : goldSoft;

  static Color mutedSurface(BuildContext context) =>
      _isDark(context) ? darkSurfaceHigh : paper;

  static Color subtleBorder(BuildContext context) =>
      _isDark(context) ? darkLine : line;

  static ThemeData light() => _build(
    brightness: Brightness.light,
    primary: jade,
    onPrimary: Colors.white,
    primaryContainer: jadeSoft,
    onPrimaryContainer: ink,
    secondary: gold,
    background: paper,
    surface: surfaceWhite,
    surfaceHigh: paper,
    onSurface: ink,
    onSurfaceVariant: const Color(0xFF4F625D),
    border: line,
  );

  static ThemeData dark() => _build(
    brightness: Brightness.dark,
    primary: darkJade,
    onPrimary: const Color(0xFF032B21),
    primaryContainer: const Color(0xFF1D4A3E),
    onPrimaryContainer: const Color(0xFFCDEFE3),
    secondary: darkGold,
    background: darkPaper,
    surface: darkSurface,
    surfaceHigh: darkSurfaceHigh,
    onSurface: const Color(0xFFE6EFEC),
    onSurfaceVariant: const Color(0xFFA3B6B0),
    border: darkLine,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color primary,
    required Color onPrimary,
    required Color primaryContainer,
    required Color onPrimaryContainer,
    required Color secondary,
    required Color background,
    required Color surface,
    required Color surfaceHigh,
    required Color onSurface,
    required Color onSurfaceVariant,
    required Color border,
  }) {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: primary,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: onPrimary,
          primaryContainer: primaryContainer,
          onPrimaryContainer: onPrimaryContainer,
          secondaryContainer: primaryContainer,
          onSecondaryContainer: onPrimaryContainer,
          secondary: secondary,
          surface: surface,
          onSurface: onSurface,
          onSurfaceVariant: onSurfaceVariant,
          surfaceContainerLowest: surface,
          surfaceContainerLow: background,
          surfaceContainer: surfaceHigh,
          surfaceContainerHigh: surfaceHigh,
          outline: border,
          outlineVariant: border,
        );

    final base =
        (brightness == Brightness.dark ? ThemeData.dark() : ThemeData.light())
            .textTheme
            .apply(bodyColor: onSurface, displayColor: onSurface);
    final textTheme = base.copyWith(
      displaySmall: base.displaySmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -1.2,
        fontFeatures: tabularNumbers,
      ),
      headlineMedium: base.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      labelMedium: base.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: onSurfaceVariant,
      ),
      bodyMedium: base.bodyMedium?.copyWith(color: onSurfaceVariant),
      bodySmall: base.bodySmall?.copyWith(color: onSurfaceVariant),
    );

    // Big radius for containers, smaller for controls: hierarchy, not one radius.
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: controlShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          side: BorderSide(color: border, width: 1.4),
          shape: controlShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: controlShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: brightness == Brightness.dark ? darkGold : ink,
        foregroundColor: brightness == Brightness.dark ? ink : Colors.white,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: controlShape,
      ),
      listTileTheme: ListTileThemeData(shape: controlShape),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: brightness == Brightness.dark ? darkLine : jadeSoft,
      ),
    );
  }
}
