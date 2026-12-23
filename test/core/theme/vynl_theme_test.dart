import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_theme.dart';

double _relativeLuminance(Color color) {
  double linearize(double channel) {
    if (channel <= 0.03928) {
      return channel / 12.92;
    }
    return math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = linearize(color.r);
  final g = linearize(color.g);
  final b = linearize(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color foreground, Color background) {
  final l1 = _relativeLuminance(foreground);
  final l2 = _relativeLuminance(background);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('VynlTheme', () {
    test('builds light, dark, and pure black AMOLED themes', () {
      final light = VynlTheme.light();
      final dark = VynlTheme.dark();
      final amoled = VynlTheme.amoled();

      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(amoled.brightness, Brightness.dark);

      expect(light.extension<VynlColors>(), VynlColors.light);
      expect(dark.extension<VynlColors>(), VynlColors.dark);
      expect(amoled.extension<VynlColors>(), VynlColors.amoled);

      expect(amoled.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(amoled.extension<VynlColors>()!.isAmoled, isTrue);
      expect(dark.extension<VynlColors>()!.isAmoled, isFalse);
    });

    test('maintains >= 4.5:1 WCAG AA contrast across all theme palettes', () {
      const palettes = <VynlColors>[
        VynlColors.light,
        VynlColors.dark,
        VynlColors.amoled,
      ];

      for (final palette in palettes) {
        expect(
          _contrastRatio(palette.inkPrimary, palette.canvas),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(palette.inkPrimary, palette.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(palette.inkSecondary, palette.canvas),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(palette.inkSecondary, palette.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(palette.accent, palette.canvas),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(palette.onAccent, palette.accent),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });
}
