import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';

/// Typography builders enforcing Analog Precision scale and tabular numerals.
abstract final class VynlTypography {
  static const List<FontFeature> tabularFeatures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static TextTheme buildTextTheme({
    required Brightness brightness,
    required VynlColors colors,
  }) {
    final baseText = brightness == Brightness.light
        ? ThemeData.light(useMaterial3: true).textTheme
        : ThemeData.dark(useMaterial3: true).textTheme;

    return baseText.copyWith(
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
      labelSmall: TextStyle(
        fontSize: 11,
        height: 1.36,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.3,
        color: colors.inkSecondary,
        fontFeatures: tabularFeatures,
      ),
    );
  }

  static TextStyle? tabular(TextStyle? style) {
    return style?.copyWith(fontFeatures: tabularFeatures);
  }
}
