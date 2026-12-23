import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';

/// Builds Vynl [ThemeData] across Light, Dark, and AMOLED variants.
abstract final class VynlTheme {
  static ThemeData light() {
    return _buildTheme(
      brightness: Brightness.light,
      colors: VynlColors.light,
    );
  }

  static ThemeData dark() {
    return _buildTheme(
      brightness: Brightness.dark,
      colors: VynlColors.dark,
    );
  }

  static ThemeData amoled() {
    return _buildTheme(
      brightness: Brightness.dark,
      colors: VynlColors.amoled,
    );
  }

  static ThemeData forVariant(VynlThemeVariant variant) {
    return switch (variant) {
      VynlThemeVariant.light => light(),
      VynlThemeVariant.dark => dark(),
      VynlThemeVariant.amoled => amoled(),
    };
  }

  static ThemeData _buildTheme({
    required Brightness brightness,
    required VynlColors colors,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: colors.onAccent,
      secondary: colors.inkSecondary,
      onSecondary: colors.canvas,
      error: colors.error,
      onError: colors.onAccent,
      surface: colors.surface,
      onSurface: colors.inkPrimary,
      surfaceContainerHighest: colors.surfaceMuted,
      onSurfaceVariant: colors.inkSecondary,
      outline: colors.border,
      outlineVariant: colors.border,
    );

    final baseText = brightness == Brightness.light
        ? ThemeData.light(useMaterial3: true).textTheme
        : ThemeData.dark(useMaterial3: true).textTheme;

    final textTheme = baseText.copyWith(
      displaySmall: TextStyle(
        fontSize: 28,
        height: 1.21,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.5,
        color: colors.inkPrimary,
      ),
      headlineSmall: TextStyle(
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: colors.inkPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.38,
        fontWeight: FontWeight.w600,
        color: colors.inkPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.43,
        fontWeight: FontWeight.w400,
        color: colors.inkPrimary,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.35,
        fontWeight: FontWeight.w400,
        color: colors.inkSecondary,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 1.33,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: colors.inkSecondary,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.canvas,
      canvasColor: colors.canvas,
      dividerColor: colors.border,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.canvas,
        foregroundColor: colors.inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.headlineSmall,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.border,
        thickness: 1,
        space: 1,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
          tapTargetSize: MaterialTapTargetSize.padded,
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: colors.border),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.selected)) {
              return colors.accent;
            }
            return colors.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.selected)) {
              return colors.onAccent;
            }
            return colors.inkPrimary;
          }),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[colors],
    );
  }
}
