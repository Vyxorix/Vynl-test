import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';

/// Builds Vynl [ThemeData] across Light, Dark, and AMOLED Obsidian variants.
abstract final class VynlTheme {
  static ThemeData light({Color? accentOverride}) {
    return _buildTheme(
      brightness: Brightness.light,
      colors: _applyAccent(VynlColors.light, accentOverride, isDark: false),
    );
  }

  static ThemeData dark({Color? accentOverride}) {
    return _buildTheme(
      brightness: Brightness.dark,
      colors: _applyAccent(VynlColors.dark, accentOverride, isDark: true),
    );
  }

  static ThemeData amoled({Color? accentOverride}) {
    return _buildTheme(
      brightness: Brightness.dark,
      colors: _applyAccent(VynlColors.amoled, accentOverride, isDark: true),
    );
  }

  static VynlColors _applyAccent(
    VynlColors base,
    Color? accentOverride, {
    required bool isDark,
  }) {
    if (accentOverride == null) {
      return base;
    }
    final hsl = HSLColor.fromColor(accentOverride);
    final isMono = hsl.saturation < 0.08;
    final safeAccent = isMono
        ? hsl.withLightness(isDark ? 0.91 : 0.11).toColor()
        : (isDark
            ? hsl.withLightness(hsl.lightness.clamp(0.56, 0.88)).toColor()
            : hsl.withLightness(hsl.lightness.clamp(0.24, 0.44)).toColor());
    const darkInk = Color(0xFF111114);
    const lightInk = Color(0xFFFFFFFF);
    final onAccent = _contrastRatio(safeAccent, darkInk) >=
            _contrastRatio(safeAccent, lightInk)
        ? darkInk
        : lightInk;
    return base.copyWith(accent: safeAccent, onAccent: onAccent);
  }

  static double _contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final lighter = l1 > l2 ? l1 : l2;
    final darker = l1 > l2 ? l2 : l1;
    return (lighter + 0.05) / (darker + 0.05);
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
    final isDark = brightness == Brightness.dark;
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

    final navIndicatorColor = isDark
        ? Colors.white.withValues(alpha: 0.13)
        : colors.inkPrimary.withValues(alpha: 0.09);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.canvas,
      canvasColor: colors.canvas,
      dividerColor: colors.border,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: colors.inkPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.headlineSmall,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarContrastEnforced: false,
        ),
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
        color: colors.border.withValues(alpha: isDark ? 0.65 : 0.85),
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        textColor: colors.inkPrimary,
        iconColor: colors.inkPrimary,
        subtitleTextStyle: textTheme.bodySmall,
        titleTextStyle: textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
          color: colors.inkPrimary,
        ),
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
            borderRadius: BorderRadius.circular(VynlSpacing.pillRadius),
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
            borderRadius: BorderRadius.circular(VynlSpacing.pillRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.inkPrimary,
          minimumSize: const Size(
            VynlSpacing.minTouchTarget,
            VynlSpacing.minTouchTarget,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VynlSpacing.pillRadius),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surface,
        selectedColor: colors.inkPrimary,
        secondarySelectedColor: colors.inkPrimary,
        side: BorderSide(color: colors.border),
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelMedium?.copyWith(color: colors.inkPrimary),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: colors.canvas,
          fontWeight: FontWeight.w600,
        ),
        checkmarkColor: colors.canvas,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        height: 56,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((states) {
          final isSelected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            fontSize: 11,
            height: 1.0,
            color: isSelected ? colors.inkPrimary : colors.inkSecondary,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected ? colors.inkPrimary : colors.inkSecondary,
            size: 21,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surface,
        indicatorColor: navIndicatorColor,
        indicatorShape: const StadiumBorder(),
        minWidth: 72,
        selectedIconTheme: IconThemeData(color: colors.inkPrimary, size: 22),
        unselectedIconTheme: IconThemeData(
          color: colors.inkSecondary,
          size: 22,
        ),
        selectedLabelTextStyle: textTheme.labelSmall?.copyWith(
          fontSize: 11,
          color: colors.inkPrimary,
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
          shape: const WidgetStatePropertyAll<OutlinedBorder>(StadiumBorder()),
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
        labelStyle: textTheme.bodyMedium?.copyWith(color: colors.inkSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: VynlSpacing.md,
          vertical: VynlSpacing.sm,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: colors.inkPrimary,
        inactiveTrackColor: colors.surfaceMuted,
        thumbColor: colors.inkPrimary,
        overlayColor: colors.inkPrimary.withValues(alpha: 0.14),
        trackHeight: 3,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: colors.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(24),
          ),
          side: BorderSide(color: colors.border),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.16),
        menuPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: colors.border.withValues(alpha: isDark ? 0.9 : 1.0),
          ),
        ),
        textStyle: textTheme.bodyMedium?.copyWith(
          color: colors.inkPrimary,
          fontWeight: FontWeight.w500,
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((states) {
          final disabled = states.contains(WidgetState.disabled);
          return textTheme.bodyMedium?.copyWith(
            color: disabled ? colors.inkSecondary : colors.inkPrimary,
            fontWeight: FontWeight.w500,
          );
        }),
        iconColor: colors.accent,
      ),
      extensions: <ThemeExtension<dynamic>>[colors],
    );
  }
}
