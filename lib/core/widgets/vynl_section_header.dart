import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';

/// Editorial section title with optional trailing metadata or action.
class VynlSectionHeader extends StatelessWidget {
  const VynlSectionHeader({
    required this.title,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              style: VynlTypography.tabular(textTheme.titleMedium),
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: VynlSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}
