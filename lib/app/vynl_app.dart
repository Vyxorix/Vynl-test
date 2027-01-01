import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/localization/vynl_localizations.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/security/presentation/app_lock_gate.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';
import 'package:vynl/features/settings/domain/theme_preferences.dart';
import 'package:vynl/features/shell/presentation/vynl_shell.dart';

/// Root widget wiring persisted Vynl themes, localization, lock gate, and shell.
class VynlApp extends ConsumerWidget {
  const VynlApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(themeControllerProvider);
    final visualPrefs = ref.watch(visualAndScanPrefsProvider);
    final localePref = ref.watch(localeControllerProvider);
    final accentOverride = visualPrefs.accentPreset.color;

    final ThemeData lightTheme = VynlTheme.light(
      accentOverride: accentOverride,
    );
    final ThemeData darkTheme = switch (prefs.preference) {
      VynlThemePreference.amoled => VynlTheme.amoled(
          accentOverride: accentOverride,
        ),
      VynlThemePreference.system when prefs.useAmoledForSystemDark =>
        VynlTheme.amoled(accentOverride: accentOverride),
      VynlThemePreference.system ||
      VynlThemePreference.light ||
      VynlThemePreference.dark =>
        VynlTheme.dark(accentOverride: accentOverride),
    };

    return MaterialApp(
      title: AppInfo.appName,
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: prefs.materialThemeMode,
      locale: localePref.locale,
      supportedLocales: VynlLocalizations.supportedLocales,
      localizationsDelegates: [
        VynlLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarContrastEnforced: false,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const AppLockGate(child: VynlShell()),
    );
  }
}
