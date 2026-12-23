import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/foundation/presentation/foundation_screen.dart';

/// Root widget configuring Vynl's theme and initial Milestone 0 foundation.
class VynlApp extends StatefulWidget {
  const VynlApp({
    this.initialVariant = VynlThemeVariant.amoled,
    super.key,
  });

  final VynlThemeVariant initialVariant;

  @override
  State<VynlApp> createState() => _VynlAppState();
}

class _VynlAppState extends State<VynlApp> {
  late VynlThemeVariant _variant;

  @override
  void initState() {
    super.initState();
    _variant = widget.initialVariant;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppInfo.appName,
      debugShowCheckedModeBanner: false,
      theme: VynlTheme.forVariant(_variant),
      home: FoundationScreen(
        selectedVariant: _variant,
        onVariantChanged: (nextVariant) {
          if (nextVariant != _variant) {
            setState(() {
              _variant = nextVariant;
            });
          }
        },
      ),
    );
  }
}
