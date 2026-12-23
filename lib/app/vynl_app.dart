import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/settings/domain/theme_preferences.dart';
import 'package:vynl/features/shell/presentation/vynl_shell.dart';

/// Root widget wiring persisted Vynl themes and the three-tab shell.
class VynlApp extends ConsumerWidget {
  const VynlApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(themeControllerProvider);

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
      home: const VynlShell(),
    );
  }
}
