import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/widgets/vynl_motion.dart';

/// Selectable pill chip guaranteeing readable high-contrast label & checkmark
/// colors across Light, Dark, AMOLED, and every accent preset.
class VynlFilterChip extends StatelessWidget {
  const VynlFilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final Widget label;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final fg = selected ? colors.canvas : colors.inkPrimary;
    final bg = selected ? colors.inkPrimary : colors.surface;
    final border = selected ? colors.inkPrimary : colors.border;

    return VynlPressScale(
      pressedScale: 0.94,
      child: FilterChip(
        label: label,
        selected: selected,
        onSelected: onSelected,
        backgroundColor: bg,
        selectedColor: bg,
        checkmarkColor: fg,
        side: BorderSide(color: border),
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelMedium?.copyWith(
          color: fg,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
    );
  }
}
