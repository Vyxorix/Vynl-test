import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';

/// Displays a playlist's custom cover image, a 2x2 track-art mosaic, or icon.
class PlaylistArtwork extends StatelessWidget {
  const PlaylistArtwork({
    this.customArtworkPath,
    this.previewArtPaths = const <String>[],
    this.size = 56,
    this.borderRadius = VynlSpacing.artworkRadius,
    super.key,
  });

  final String? customArtworkPath;
  final List<String> previewArtPaths;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final custom = customArtworkPath;
    if (custom != null && custom.isNotEmpty) {
      return VynlArtwork(
        artworkPath: custom,
        size: size,
        borderRadius: borderRadius,
        fallbackIcon: Icons.queue_music_rounded,
      );
    }
    if (previewArtPaths.isEmpty) {
      return VynlArtwork(
        size: size,
        borderRadius: borderRadius,
        fallbackIcon: Icons.queue_music_rounded,
      );
    }
    if (previewArtPaths.length == 1) {
      return VynlArtwork(
        artworkPath: previewArtPaths.first,
        size: size,
        borderRadius: borderRadius,
        fallbackIcon: Icons.queue_music_rounded,
      );
    }

    final colors = context.vynlColors;
    final half = (size - 2) / 2;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              _tile(previewArtPaths[0], half),
              _tile(
                  previewArtPaths.length > 1 ? previewArtPaths[1] : null, half),
            ],
          ),
          Row(
            children: <Widget>[
              _tile(
                  previewArtPaths.length > 2 ? previewArtPaths[2] : null, half),
              _tile(
                  previewArtPaths.length > 3 ? previewArtPaths[3] : null, half),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tile(String? path, double size) {
    return VynlArtwork(
      artworkPath: path,
      size: size,
      borderRadius: 0,
      fallbackIcon: Icons.music_note_rounded,
    );
  }
}
