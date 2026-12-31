import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';

/// Soft ambient glow and accent tint derived locally from album artwork.
@immutable
class ArtworkPalette {
  const ArtworkPalette({
    required this.accent,
    required this.glowPrimary,
    required this.glowSecondary,
  });

  final Color accent;
  final Color glowPrimary;
  final Color glowSecondary;

  static ArtworkPalette fallbackFor(
    VynlColors colors, {
    String? seed,
    bool preferFixedAccent = false,
  }) {
    if (!preferFixedAccent && seed != null && seed.trim().isNotEmpty) {
      final pair = fallbackArtworkColorsForSeed(seed.trim().toLowerCase());
      final hsl = HSLColor.fromColor(pair.$1);
      final lifted = hsl
          .withSaturation((hsl.saturation + 0.16).clamp(0.28, 0.72))
          .withLightness(0.62)
          .toColor();
      return ArtworkPalette(
        accent: lifted,
        glowPrimary: lifted,
        glowSecondary: pair.$1,
      );
    }
    return ArtworkPalette(
      accent: colors.accent,
      glowPrimary: colors.accent,
      glowSecondary: const Color(0xFF2B6073),
    );
  }
}

final Map<String, ArtworkPalette> _paletteCache = <String, ArtworkPalette>{};

/// Extracts a calm two-tone palette from local artwork bytes without any
/// network requests or third-party packages.
Future<ArtworkPalette?> extractLocalArtworkPalette(String? artworkPath) async {
  if (artworkPath == null || artworkPath.isEmpty) {
    return null;
  }
  final cached = _paletteCache[artworkPath];
  if (cached != null) {
    return cached;
  }
  try {
    final file = File(artworkPath);
    if (!await file.exists()) {
      return null;
    }
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 16,
      targetHeight: 16,
    );
    final frame = await codec.getNextFrame();
    final byteData = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    frame.image.dispose();
    codec.dispose();
    if (byteData == null) {
      return null;
    }

    var sumR1 = 0.0;
    var sumG1 = 0.0;
    var sumB1 = 0.0;
    var count1 = 0;

    var sumR2 = 0.0;
    var sumG2 = 0.0;
    var sumB2 = 0.0;
    var count2 = 0;
    var visibleCount = 0;

    final data = byteData.buffer.asUint8List();
    const halfY = 8;
    for (var i = 0; i < data.length; i += 4) {
      final a = data[i + 3];
      if (a < 180) {
        continue;
      }
      visibleCount++;
      final r = data[i].toDouble();
      final g = data[i + 1].toDouble();
      final b = data[i + 2].toDouble();
      final hsl = HSLColor.fromColor(
        Color.fromARGB(255, r.round(), g.round(), b.round()),
      );
      // Skip near-grayscale, near-black, and near-white pixels so monochrome
      // covers fall back cleanly to Vynl's warm copper accent instead of
      // producing unintended indigo/purple tints.
      if (hsl.saturation < 0.14 ||
          hsl.lightness < 0.08 ||
          hsl.lightness > 0.9) {
        continue;
      }
      final pxIndex = i ~/ 4;
      final row = pxIndex ~/ 16;
      if (row < halfY) {
        sumR1 += r;
        sumG1 += g;
        sumB1 += b;
        count1++;
      } else {
        sumR2 += r;
        sumG2 += g;
        sumB2 += b;
        count2++;
      }
    }
    final chromaticTotal = count1 + count2;
    if (visibleCount == 0 || chromaticTotal < visibleCount * 0.12) {
      return null;
    }

    final c1 = count1 > 0
        ? Color.fromARGB(
            255,
            (sumR1 / count1).round(),
            (sumG1 / count1).round(),
            (sumB1 / count1).round(),
          )
        : Color.fromARGB(
            255,
            (sumR2 / count2).round(),
            (sumG2 / count2).round(),
            (sumB2 / count2).round(),
          );
    final c2 = count2 > 0
        ? Color.fromARGB(
            255,
            (sumR2 / count2).round(),
            (sumG2 / count2).round(),
            (sumB2 / count2).round(),
          )
        : c1;

    final h1 = HSLColor.fromColor(c1);
    final h2 = HSLColor.fromColor(c2);
    final safeAccent = h1
        .withSaturation(h1.saturation.clamp(0.28, 0.72))
        .withLightness(h1.lightness.clamp(0.56, 0.72))
        .toColor();
    final safeSecondary = h2
        .withSaturation(h2.saturation.clamp(0.22, 0.62))
        .withLightness(h2.lightness.clamp(0.38, 0.58))
        .toColor();

    final palette = ArtworkPalette(
      accent: safeAccent,
      glowPrimary: safeAccent,
      glowSecondary: safeSecondary,
    );
    if (_paletteCache.length >= 48) {
      _paletteCache.remove(_paletteCache.keys.first);
    }
    _paletteCache[artworkPath] = palette;
    return palette;
  } on Object {
    return null;
  }
}

/// Resolves a calm ambient palette for the given `(artworkPath, fallbackSeed)`.
final artworkPaletteProvider = FutureProvider.family<ArtworkPalette?,
    ({String? artworkPath, String? fallbackSeed})>(
  (ref, key) async {
    return extractLocalArtworkPalette(key.artworkPath);
  },
);

/// Soft blurred radial ambient aura behind Home / Library / Now Playing.
class AmbientArtworkGlow extends StatelessWidget {
  const AmbientArtworkGlow({
    required this.palette,
    this.height = 320,
    this.intensity = 1.0,
    this.bottomGlow = false,
    super.key,
  });

  final ArtworkPalette palette;
  final double height;
  final double intensity;
  final bool bottomGlow;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final alpha1 = (isDark ? 0.28 : 0.14) * intensity;
    final alpha2 = (isDark ? 0.18 : 0.09) * intensity;

    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: bottomGlow
                  ? RadialGradient(
                      center: const Alignment(0, 1.0),
                      radius: 0.95,
                      colors: <Color>[
                        palette.glowPrimary.withValues(alpha: alpha1 * 0.72),
                        Colors.transparent,
                      ],
                    )
                  : RadialGradient(
                      center: const Alignment(-0.45, -0.55),
                      radius: 1.05,
                      colors: <Color>[
                        palette.glowPrimary.withValues(alpha: alpha1),
                        palette.glowSecondary.withValues(alpha: alpha2),
                        Colors.transparent,
                      ],
                      stops: const <double>[0.0, 0.45, 1.0],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
