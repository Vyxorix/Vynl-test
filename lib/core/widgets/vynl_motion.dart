import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';

/// Shared crisp press-scale wrapper respecting reduced-motion accessibility.
class VynlPressScale extends StatefulWidget {
  const VynlPressScale({
    required this.child,
    this.pressedScale = 0.95,
    this.enabled = true,
    super.key,
  });

  final Widget child;
  final double pressedScale;
  final bool enabled;

  @override
  State<VynlPressScale> createState() => _VynlPressScaleState();
}

class _VynlPressScaleState extends State<VynlPressScale> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next || !mounted) {
      return;
    }
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final disable = MediaQuery.disableAnimationsOf(context) || !widget.enabled;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled ? (_) => _setPressed(true) : null,
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: (_pressed && !disable) ? widget.pressedScale : 1.0,
        duration: disable
            ? Duration.zero
            : Duration(milliseconds: _pressed ? 95 : 175),
        curve: _pressed ? Curves.easeOut : Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Tactile animated pill toggle with smooth thumb glide, subtle stretch, and
/// theme-safe contrast across Light, Dark, AMOLED, and Mono accent.
class VynlSwitch extends StatelessWidget {
  const VynlSwitch({
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final disable = MediaQuery.disableAnimationsOf(context);
    final enabled = onChanged != null;
    final duration =
        disable ? Duration.zero : const Duration(milliseconds: 220);
    final trackColor = value
        ? colors.accent.withValues(alpha: enabled ? 1.0 : 0.45)
        : colors.surfaceMuted;
    final borderColor = value
        ? colors.accent.withValues(alpha: enabled ? 0.9 : 0.4)
        : colors.border;
    final thumbColor = value
        ? colors.onAccent.withValues(alpha: enabled ? 1.0 : 0.6)
        : colors.inkSecondary.withValues(alpha: enabled ? 1.0 : 0.5);

    return Semantics(
      toggled: value,
      enabled: enabled,
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: VynlSpacing.minTouchTarget,
            minHeight: VynlSpacing.minTouchTarget,
          ),
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              width: 50,
              height: 29,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(VynlSpacing.pillRadius),
                border: Border.all(color: borderColor, width: 1.2),
              ),
              child: AnimatedAlign(
                duration: duration,
                curve: Curves.easeOutBack,
                alignment: value
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                child: AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  width: value ? 22 : 20,
                  height: value ? 22 : 20,
                  decoration: BoxDecoration(
                    color: thumbColor,
                    shape: BoxShape.circle,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: AnimatedSwitcher(
                    duration: disable
                        ? Duration.zero
                        : const Duration(milliseconds: 150),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: value
                        ? Icon(
                            Icons.check_rounded,
                            key: const ValueKey<bool>(true),
                            size: 13,
                            color: colors.accent,
                          )
                        : const SizedBox.shrink(
                            key: ValueKey<bool>(false),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Settings-ready list tile pairing clean copy with [VynlSwitch].
class VynlSwitchListTile extends StatelessWidget {
  const VynlSwitchListTile({
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.contentPadding = const EdgeInsetsDirectional.symmetric(
      horizontal: VynlSpacing.md,
      vertical: VynlSpacing.xxs,
    ),
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;
  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final textTheme = Theme.of(context).textTheme;
    final colors = context.vynlColors;
    return InkWell(
      onTap: enabled ? () => onChanged!(!value) : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: VynlSpacing.minTouchTarget,
        ),
        child: Padding(
          padding: contentPadding,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DefaultTextStyle.merge(
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: enabled
                            ? colors.inkPrimary
                            : colors.inkSecondary,
                      ),
                      child: title,
                    ),
                    if (subtitle != null) ...<Widget>[
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(
                        style: textTheme.bodySmall,
                        child: subtitle!,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: VynlSpacing.xs),
              VynlSwitch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

/// Smoothly swaps play/pause/active icons with crisp scale + fade motion.
class VynlAnimatedIcon extends StatelessWidget {
  const VynlAnimatedIcon({
    required this.icon,
    this.size,
    this.color,
    this.semanticLabel,
    super.key,
  });

  final IconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final disable = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: disable ? Duration.zero : const Duration(milliseconds: 170),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.72, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: Icon(
        icon,
        key: ValueKey<int>(icon.codePoint),
        size: size,
        color: color,
        semanticLabel: semanticLabel,
      ),
    );
  }
}
