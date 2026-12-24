import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_emblem.dart';

/// Displays cached local artwork with DPR-aware decode sizing and fallback.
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
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final decodePx = (size * dpr).round().clamp(48, 1024);

    return RepaintBoundary(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surfaceMuted,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: isActive ? colors.accent : colors.border,
            width: isActive ? 1.2 : 1,
          ),
        ),
        child: hasFile
            ? Image.file(
                File(path),
                width: size,
                height: size,
                cacheWidth: decodePx,
                cacheHeight: decodePx,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                filterQuality: FilterQuality.low,
                errorBuilder: (context, error, stackTrace) =>
                    _buildFallback(colors),
              )
            : _buildFallback(colors),
      ),
    );
  }

  Widget _buildFallback(VynlColors colors) {
    if (useEmblemFallback) {
      return Center(
        child: VynlEmblem(
          size: (size * 0.62).clamp(24.0, 112.0),
          semanticLabel: null,
        ),
      );
    }

    return Center(
      child: Icon(
        fallbackIcon,
        color: isActive ? colors.accent : colors.inkSecondary,
        size: (size * 0.44).clamp(18.0, 48.0),
      ),
    );
  }
}
