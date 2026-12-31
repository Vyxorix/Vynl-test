import 'package:material_ui/material_ui.dart';

/// Supported visual theme variants for Vynl.
enum VynlThemeVariant {
  light,
  dark,
  amoled,
}

/// Design-system color tokens exposed via [ThemeData.extensions].
@immutable
class VynlColors extends ThemeExtension<VynlColors> {
  const VynlColors({
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.accent,
    required this.onAccent,
    required this.error,
    required this.isAmoled,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color accent;
  final Color onAccent;
  final Color error;
  final bool isAmoled;

  static const VynlColors light = VynlColors(
    canvas: Color(0xFFF4F2EC),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFE7E3DA),
    border: Color(0xFFD8D4CA),
    inkPrimary: Color(0xFF161618),
    inkSecondary: Color(0xFF4A4842),
    accent: Color(0xFFB84A24),
    onAccent: Color(0xFFFFFFFF),
    error: Color(0xFFB3261E),
    isAmoled: false,
  );

  static const VynlColors dark = VynlColors(
    canvas: Color(0xFF111114),
    surface: Color(0xFF19191F),
    surfaceMuted: Color(0xFF24242D),
    border: Color(0xFF2F2F3A),
    inkPrimary: Color(0xFFF3F2EE),
    inkSecondary: Color(0xFFB8B6AE),
    accent: Color(0xFFE06D44),
    onAccent: Color(0xFF111114),
    error: Color(0xFFF2B8B5),
    isAmoled: false,
  );

  static const VynlColors amoled = VynlColors(
    canvas: Color(0xFF000000),
    surface: Color(0xFF0E0E12),
    surfaceMuted: Color(0xFF16161C),
    border: Color(0xFF24242E),
    inkPrimary: Color(0xFFF5F4F0),
    inkSecondary: Color(0xFFB0AFB8),
    accent: Color(0xFFE4734A),
    onAccent: Color(0xFF000000),
    error: Color(0xFFF2B8B5),
    isAmoled: true,
  );

  @override
  VynlColors copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? accent,
    Color? onAccent,
    Color? error,
    bool? isAmoled,
  }) {
    return VynlColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      error: error ?? this.error,
      isAmoled: isAmoled ?? this.isAmoled,
    );
  }

  @override
  VynlColors lerp(covariant ThemeExtension<VynlColors>? other, double t) {
    if (other is! VynlColors) {
      return this;
    }
    return VynlColors(
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceMuted:
          Color.lerp(surfaceMuted, other.surfaceMuted, t) ?? surfaceMuted,
      border: Color.lerp(border, other.border, t) ?? border,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t) ?? inkPrimary,
      inkSecondary:
          Color.lerp(inkSecondary, other.inkSecondary, t) ?? inkSecondary,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      onAccent: Color.lerp(onAccent, other.onAccent, t) ?? onAccent,
      error: Color.lerp(error, other.error, t) ?? error,
      isAmoled: t < 0.5 ? isAmoled : other.isAmoled,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is VynlColors &&
        other.canvas == canvas &&
        other.surface == surface &&
        other.surfaceMuted == surfaceMuted &&
        other.border == border &&
        other.inkPrimary == inkPrimary &&
        other.inkSecondary == inkSecondary &&
        other.accent == accent &&
        other.onAccent == onAccent &&
        other.error == error &&
        other.isAmoled == isAmoled;
  }

  @override
  int get hashCode {
    return Object.hash(
      canvas,
      surface,
      surfaceMuted,
      border,
      inkPrimary,
      inkSecondary,
      accent,
      onAccent,
      error,
      isAmoled,
    );
  }
}

/// Convenience helper for reading [VynlColors] from [BuildContext].
extension VynlColorsContext on BuildContext {
  VynlColors get vynlColors {
    final extension = Theme.of(this).extension<VynlColors>();
    assert(extension != null, 'VynlColors extension missing from ThemeData.');
    return extension ?? VynlColors.dark;
  }
}
