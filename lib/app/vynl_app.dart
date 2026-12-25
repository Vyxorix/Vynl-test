import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/localization/vynl_localizations.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/security/presentation/app_lock_gate.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/settings/domain/theme_preferences.dart';
import 'package:vynl/features/shell/presentation/vynl_shell.dart';

/// Root widget wiring persisted Vynl themes, localization, lock gate, and shell.
class VynlApp extends ConsumerWidget {
  const VynlApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(themeControllerProvider);
    final localePref = ref.watch(localeControllerProvider);

    final ThemeData lightTheme = VynlTheme.light();
    final ThemeData darkTheme = switch (prefs.preference) {
      VynlThemePreference.amoled => VynlTheme.amoled(),
      VynlThemePreference.system when prefs.useAmoledForSystemDark =>
        VynlTheme.amoled(),
      VynlThemePreference.system ||
      VynlThemePreference.light ||
      VynlThemePreference.dark =>
        VynlTheme.dark(),
    };

    return MaterialApp(
      title: AppInfo.appName,
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: prefs.materialThemeMode,
      locale: localePref.locale,
      supportedLocales: VynlLocalizations.supportedLocales,
      localizationsDelegates: const [
        VynlLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: const AppLockGate(child: VynlShell()),
    );
  }
}
