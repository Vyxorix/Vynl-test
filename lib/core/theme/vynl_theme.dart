import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';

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

    final textTheme = VynlTypography.buildTextTheme(
      brightness: brightness,
      colors: colors,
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
          borderRadius: BorderRadius.circular(VynlSpacing.panelRadius),
          side: BorderSide(color: colors.border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.border,
        thickness: 1,
        space: 1,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(
            VynlSpacing.minTouchTarget,
            VynlSpacing.minTouchTarget,
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
          foregroundColor: colors.inkPrimary,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(
            VynlSpacing.minTouchTarget,
            VynlSpacing.minTouchTarget,
          ),
          backgroundColor: colors.accent,
          foregroundColor: colors.onAccent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(
            VynlSpacing.minTouchTarget,
            VynlSpacing.minTouchTarget,
          ),
          foregroundColor: colors.inkPrimary,
          side: BorderSide(color: colors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        indicatorColor: Colors.transparent,
        elevation: 0,
        height: 56,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((states) {
          final isSelected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            fontSize: 11,
            height: 1.0,
            color: isSelected ? colors.accent : colors.inkSecondary,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected ? colors.accent : colors.inkSecondary,
            size: 22,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surface,
        indicatorColor: Colors.transparent,
        minWidth: 64,
        selectedIconTheme: IconThemeData(color: colors.accent, size: 22),
        unselectedIconTheme: IconThemeData(
          color: colors.inkSecondary,
          size: 22,
        ),
        selectedLabelTextStyle: textTheme.labelSmall?.copyWith(
          fontSize: 11,
          color: colors.accent,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: textTheme.labelSmall?.copyWith(
          fontSize: 11,
          color: colors.inkSecondary,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(
            Size(VynlSpacing.minTouchTarget, VynlSpacing.minTouchTarget),
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
          side: WidgetStatePropertyAll<BorderSide>(
            BorderSide(color: colors.border),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
            ),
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
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return colors.onAccent;
          }
          return colors.inkSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return colors.accent;
          }
          return colors.surfaceMuted;
        }),
        trackOutlineColor: WidgetStatePropertyAll<Color>(colors.border),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        hintStyle: textTheme.bodyMedium?.copyWith(color: colors.inkSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: VynlSpacing.md,
          vertical: VynlSpacing.sm,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colors.accent,
        inactiveTrackColor: colors.surfaceMuted,
        thumbColor: colors.accent,
        overlayColor: colors.accent.withValues(alpha: 0.16),
        trackHeight: 3,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(VynlSpacing.panelRadius),
          ),
          side: BorderSide(color: colors.border),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[colors],
    );
  }
}
