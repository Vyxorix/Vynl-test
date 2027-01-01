import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_emblem.dart';

/// Deterministic, cohesive muted gradient pairs for tracks without cover art.
const List<(Color, Color)> kFallbackArtworkPalettes = <(Color, Color)>[
  (Color(0xFF4F2B1D), Color(0xFF191522)), // Warm terracotta / dusk
  (Color(0xFF1B455E), Color(0xFF0B141D)), // Ocean cobalt / midnight
  (Color(0xFF1A4338), Color(0xFF091311)), // Deep emerald / obsidian
  (Color(0xFF43295E), Color(0xFF120C1C)), // Soft plum / night
  (Color(0xFF5A431E), Color(0xFF18140D)), // Burnished ochre / charcoal
  (Color(0xFF2D3A4E), Color(0xFF101318)), // Cool slate / silver-dark
  (Color(0xFF552635), Color(0xFF170D14)), // Muted wine / ink
  (Color(0xFF2B463F), Color(0xFF101816)), // Sage / pine
];

/// Returns a deterministic gradient pair for [seed] with zero flicker.
(Color, Color) fallbackArtworkColorsForSeed(String seed) {
  var hash = 2166136261;
  for (final code in seed.codeUnits) {
    hash ^= code;
    hash = (hash * 16777619) & 0x7FFFFFFF;
  }
  return kFallbackArtworkPalettes[hash % kFallbackArtworkPalettes.length];
}

/// Displays cached local artwork or (when allowed) remote cover art with
/// DPR-aware decode sizing and deterministic varied fallback artwork.
class VynlArtwork extends StatelessWidget {
  const VynlArtwork({
    this.artworkPath,
    this.artworkUrl,
    this.allowNetwork = true,
    this.fallbackSeed,
    this.size = 48,
    this.borderRadius = VynlSpacing.artworkRadius,
    this.fallbackIcon = Icons.music_note_rounded,
    this.useEmblemFallback = false,
    this.isActive = false,
    super.key,
  });

  final String? artworkPath;
  final String? artworkUrl;
  final bool allowNetwork;
  final String? fallbackSeed;
  final double size;
  final double borderRadius;
  final IconData fallbackIcon;
  final bool useEmblemFallback;
  final bool isActive;

  static String? normalizeHttpUrl(String? raw) {
    var trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    if (trimmed.startsWith('//')) {
      trimmed = 'https:$trimmed';
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return null;
    }
    // Upgrade low-res Google/music cover art URLs to crisp 1080px HD.
    if (trimmed.contains('googleusercontent.com') ||
        trimmed.contains('ggpht.com')) {
      final sizeRe = RegExp(r'=w\d+-h\d+[^/?&]*|=s\d+[^/?&]*');
      if (sizeRe.hasMatch(trimmed)) {
        return trimmed.replaceFirst(sizeRe, '=w1080-h1080-l90-rj');
      }
    }
    if (trimmed.contains('i.ytimg.com/vi/')) {
      return trimmed
          .replaceAll('/default.jpg', '/sddefault.jpg')
          .replaceAll('/mqdefault.jpg', '/sddefault.jpg');
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final path = artworkPath;
    final hasFile = path != null && path.isNotEmpty;
    final normalizedUrl = allowNetwork ? normalizeHttpUrl(artworkUrl) : null;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final decodePx = (size * dpr).round().clamp(64, 1440);

    Widget buildNetworkOrFallback() {
      if (normalizedUrl == null) {
        return _buildFallback(colors);
      }
      return Image.network(
        normalizedUrl,
        width: size,
        height: size,
        cacheWidth: decodePx,
        cacheHeight: decodePx,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
        errorBuilder: (context, error, stackTrace) => _buildFallback(colors),
      );
    }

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
            width: isActive ? 1.4 : 1,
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
                    buildNetworkOrFallback(),
              )
            : buildNetworkOrFallback(),
      ),
    );
  }

  Widget _buildFallback(VynlColors colors) {
    final seed = fallbackSeed;
    final palette = seed != null && seed.trim().isNotEmpty
        ? fallbackArtworkColorsForSeed(seed.trim().toLowerCase())
        : null;

    Widget content;
    if (useEmblemFallback) {
      content = Center(
        child: VynlEmblem(
          size: (size * 0.56).clamp(24.0, 112.0),
          semanticLabel: null,
        ),
      );
    } else {
      content = Center(
        child: Icon(
          fallbackIcon,
          color: palette != null
              ? const Color(0xFFF5F4F0).withValues(alpha: 0.85)
              : (isActive ? colors.accent : colors.inkSecondary),
          size: (size * 0.42).clamp(18.0, 48.0),
        ),
      );
    }

    if (palette == null) {
      return content;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[palette.$1, palette.$2],
        ),
      ),
      child: content,
    );
  }
}
