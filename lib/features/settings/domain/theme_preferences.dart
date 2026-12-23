import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';

/// User-selectable theme modes for Vynl.
enum VynlThemePreference {
  system,
  light,
  dark,
  amoled,
}

/// Persisted appearance configuration resolving to concrete theme variants.
@immutable
class ThemePreferences {
  const ThemePreferences({
    this.preference = VynlThemePreference.system,
    this.useAmoledForSystemDark = false,
  });

  final VynlThemePreference preference;
  final bool useAmoledForSystemDark;

  VynlThemeVariant resolveVariant(Brightness platformBrightness) {
    return switch (preference) {
      VynlThemePreference.system => platformBrightness == Brightness.dark
          ? (useAmoledForSystemDark
                ? VynlThemeVariant.amoled
                : VynlThemeVariant.dark)
          : VynlThemeVariant.light,
      VynlThemePreference.light => VynlThemeVariant.light,
      VynlThemePreference.dark => VynlThemeVariant.dark,
      VynlThemePreference.amoled => VynlThemeVariant.amoled,
    };
  }

  ThemeMode get materialThemeMode {
    return switch (preference) {
      VynlThemePreference.system => ThemeMode.system,
      VynlThemePreference.light => ThemeMode.light,
      VynlThemePreference.dark || VynlThemePreference.amoled => ThemeMode.dark,
    };
  }

  String get displayLabel {
    return switch (preference) {
      VynlThemePreference.system =>
        useAmoledForSystemDark ? 'System (AMOLED dark)' : 'System',
      VynlThemePreference.light => 'Light',
      VynlThemePreference.dark => 'Dark',
      VynlThemePreference.amoled => 'AMOLED',
    };
  }

  ThemePreferences copyWith({
    VynlThemePreference? preference,
    bool? useAmoledForSystemDark,
  }) {
    return ThemePreferences(
      preference: preference ?? this.preference,
      useAmoledForSystemDark:
          useAmoledForSystemDark ?? this.useAmoledForSystemDark,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ThemePreferences &&
        other.preference == preference &&
        other.useAmoledForSystemDark == useAmoledForSystemDark;
  }

  @override
  int get hashCode {
    return Object.hash(preference, useAmoledForSystemDark);
  }
}
