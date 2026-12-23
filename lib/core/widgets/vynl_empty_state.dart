import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';

/// Honest empty-state container with optional primary action.
class VynlEmptyState extends StatelessWidget {
  const VynlEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    return VynlSurfacePanel(
      padding: const EdgeInsets.all(VynlSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.surfaceMuted,
              borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
              border: Border.all(color: colors.border),
            ),
            child: Icon(icon, color: colors.inkPrimary, size: 22),
          ),
          const SizedBox(height: VynlSpacing.md),
          Text(title, style: textTheme.titleMedium),
          const SizedBox(height: VynlSpacing.xs),
          Text(
            message,
            style: textTheme.bodyMedium?.copyWith(color: colors.inkSecondary),
          ),
          if (action != null) ...<Widget>[
            const SizedBox(height: VynlSpacing.md),
            action!,
          ],
        ],
      ),
    );
  }
}
