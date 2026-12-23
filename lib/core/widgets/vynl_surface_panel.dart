import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';

/// Flat structural surface container using 1dp hairline borders.
class VynlSurfacePanel extends StatelessWidget {
  const VynlSurfacePanel({
    required this.child,
    this.padding = const EdgeInsets.all(VynlSpacing.md),
    this.backgroundColor,
    this.borderRadius = VynlSpacing.panelRadius,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;

    return Material(
      color: backgroundColor ?? colors.surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        side: BorderSide(color: colors.border),
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}
