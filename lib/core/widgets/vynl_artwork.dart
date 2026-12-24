import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_emblem.dart';

/// Displays cached local artwork cleanly with Analog Precision fallback.
class VynlArtwork extends StatelessWidget {
  const VynlArtwork({
    this.artworkPath,
    this.size = 48,
    this.borderRadius = VynlSpacing.artworkRadius,
    this.fallbackIcon = Icons.music_note_rounded,
    this.useEmblemFallback = false,
    this.isActive = false,
    super.key,
  });

  final String? artworkPath;
  final double size;
  final double borderRadius;
  final IconData fallbackIcon;
  final bool useEmblemFallback;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final path = artworkPath;
    final hasFile = path != null && path.isNotEmpty;

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: colors.border),
      ),
      child: hasFile
          ? Image.file(
              File(path),
              width: size,
              height: size,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, error, stackTrace) =>
                  _buildFallback(colors),
            )
          : _buildFallback(colors),
    );
  }

  Widget _buildFallback(VynlColors colors) {
    if (useEmblemFallback) {
      return Center(
        child: VynlEmblem(
          size: (size * 0.6).clamp(24.0, 96.0),
          semanticLabel: null,
        ),
      );
    }

    return Center(
      child: Icon(
        fallbackIcon,
        color: isActive ? colors.accent : colors.inkPrimary,
        size: (size * 0.45).clamp(18.0, 48.0),
      ),
    );
  }
}
