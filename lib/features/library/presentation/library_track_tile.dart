import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Calm product-grade track row supporting active state, overflow, and select.
class LibraryTrackTile extends StatelessWidget {
  const LibraryTrackTile({
    required this.track,
    required this.onTap,
    this.onLongPress,
    this.onToggleLike,
    this.onMorePressed,
    this.trailing,
    this.showTrackNumber = false,
    this.subtitleOverride,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.isChecked = false,
    this.showOfflineBadge = false,
    super.key,
  });

  final LibraryTrack track;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onToggleLike;
  final VoidCallback? onMorePressed;
  final Widget? trailing;
  final bool showTrackNumber;
  final String? subtitleOverride;
  final bool isSelected;
  final bool isSelectionMode;
  final bool isChecked;
  final bool showOfflineBadge;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final subtitle = subtitleOverride ??
        (track.album.isNotEmpty
            ? '${track.artist} · ${track.album}'
            : track.artist);

    final activeStyleColor = isChecked
        ? colors.surfaceMuted
        : (isSelected
            ? colors.surface.withValues(alpha: 0.92)
            : Colors.transparent);

    return Material(
      color: activeStyleColor,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: VynlSpacing.minTouchTarget + 12,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: VynlSpacing.md,
              vertical: VynlSpacing.xs,
            ),
            child: Row(
              children: <Widget>[
                if (isSelectionMode)
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Checkbox(
                      value: isChecked,
                      onChanged: (_) => onTap(),
                      activeColor: colors.accent,
                    ),
                  )
                else if (showTrackNumber)
                  SizedBox(
                    width: 32,
                    child: Text(
                      track.trackNumber?.toString() ?? '–',
                      textAlign: TextAlign.center,
                      style: VynlTypography.tabular(
                        textTheme.labelMedium?.copyWith(
                          color:
                              isSelected ? colors.accent : colors.inkSecondary,
                        ),
                      ),
                    ),
                  )
                else
                  VynlArtwork(
                    artworkPath: track.artworkPath,
                    fallbackSeed: '${track.album}|${track.artist}',
                    size: 48,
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
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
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
                const SizedBox(width: VynlSpacing.xs),
                if (showOfflineBadge) ...<Widget>[
                  Semantics(
                    label: 'Available offline',
                    child: Icon(
                      Icons.offline_pin_outlined,
                      size: 16,
                      color: colors.inkSecondary,
                    ),
                  ),
                  const SizedBox(width: VynlSpacing.xxs),
                ],
                if (isSelected && !isSelectionMode) ...<Widget>[
                  Icon(
                    Icons.equalizer_rounded,
                    size: 16,
                    color: colors.accent,
                  ),
                  const SizedBox(width: VynlSpacing.xxs),
                ],
                Text(
                  formatPlaybackDuration(track.duration),
                  style: VynlTypography.tabular(textTheme.labelSmall),
                ),
                if (!isSelectionMode && onMorePressed != null)
                  IconButton(
                    tooltip: 'More actions for ${track.title}',
                    onPressed: onMorePressed,
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 20,
                      color: colors.inkSecondary,
                    ),
                  )
                else if (!isSelectionMode && onToggleLike != null)
                  IconButton(
                    tooltip: track.isLiked ? 'Unlike track' : 'Like track',
                    onPressed: onToggleLike,
                    icon: Icon(
                      track.isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 20,
                      color:
                          track.isLiked ? colors.accent : colors.inkSecondary,
                    ),
                  ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
