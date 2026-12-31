import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';

/// Typography builders enforcing Soft Modern Obsidian scale, crisp contrast
/// across every TextTheme role (including Light mode), and tabular numerals.
abstract final class VynlTypography {
  static const List<FontFeature> tabularFeatures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static TextTheme buildTextTheme({
    required Brightness brightness,
    required VynlColors colors,
  }) {
    final rawBase = brightness == Brightness.light
        ? ThemeData.light(useMaterial3: true).textTheme
        : ThemeData.dark(useMaterial3: true).textTheme;
    // Apply primary ink to every role so un-overridden Material slots never
    // inherit wrong-polarity text colors in Light/Dark/AMOLED transitions.
    final baseText = rawBase.apply(
      bodyColor: colors.inkPrimary,
      displayColor: colors.inkPrimary,
    );

    return baseText.copyWith(
      displaySmall: TextStyle(
        fontSize: 28,
        height: 1.2,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: colors.inkPrimary,
      ),
      headlineSmall: TextStyle(
        fontSize: 21,
        height: 1.28,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        color: colors.inkPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.28,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: colors.inkPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.36,
        fontWeight: FontWeight.w600,
        color: colors.inkPrimary,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        height: 1.36,
        fontWeight: FontWeight.w500,
        color: colors.inkPrimary,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        height: 1.42,
        fontWeight: FontWeight.w400,
        color: colors.inkPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.42,
        fontWeight: FontWeight.w400,
        color: colors.inkPrimary,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.36,
        fontWeight: FontWeight.w400,
        color: colors.inkSecondary,
      ),
      labelLarge: TextStyle(
        fontSize: 13,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: colors.inkPrimary,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 1.32,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.15,
        color: colors.inkSecondary,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        height: 1.34,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: colors.inkSecondary,
        fontFeatures: tabularFeatures,
      ),
    );
  }

  static TextStyle? tabular(TextStyle? style) {
    return style?.copyWith(fontFeatures: tabularFeatures);
  }
}
