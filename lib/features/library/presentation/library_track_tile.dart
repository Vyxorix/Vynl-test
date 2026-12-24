import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Shared Analog Precision track row used across Library, Search, and Details.
class LibraryTrackTile extends StatelessWidget {
  const LibraryTrackTile({
    required this.track,
    required this.onTap,
    this.onToggleLike,
    this.showTrackNumber = false,
    this.subtitleOverride,
    this.isSelected = false,
    super.key,
  });

  final LibraryTrack track;
  final VoidCallback onTap;
  final VoidCallback? onToggleLike;
  final bool showTrackNumber;
  final String? subtitleOverride;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final subtitle = subtitleOverride ??
        (track.album.isNotEmpty
            ? '${track.artist} · ${track.album}'
            : track.artist);

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: VynlSpacing.minTouchTarget,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VynlSpacing.md,
            vertical: VynlSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              if (showTrackNumber)
                SizedBox(
                  width: 32,
                  child: Text(
                    track.trackNumber?.toString() ?? '–',
                    textAlign: TextAlign.center,
                    style: VynlTypography.tabular(textTheme.labelMedium),
                  ),
                )
              else
                VynlArtwork(
                  artworkPath: track.artworkPath,
                  size: 44,
                  isActive: isSelected,
                ),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: isSelected ? colors.accent : colors.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: VynlSpacing.sm),
              Text(
                formatPlaybackDuration(track.duration),
                style: VynlTypography.tabular(textTheme.labelSmall),
              ),
              if (onToggleLike != null)
                IconButton(
                  tooltip: track.isLiked ? 'Unlike track' : 'Like track',
                  onPressed: onToggleLike,
                  icon: Icon(
                    track.isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 20,
                    color: track.isLiked ? colors.accent : colors.inkSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
