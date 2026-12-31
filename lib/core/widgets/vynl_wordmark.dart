import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';

/// Infinite-DPI geometric lowercase `vynl.` brand wordmark matched to the
/// project owner's mark (ivory/obsidian letterforms + signature coral dot).
class VynlWordmark extends StatelessWidget {
  const VynlWordmark({
    this.height = 24,
    this.semanticLabel = 'Vynl',
    super.key,
  });

  final double height;
  final String? semanticLabel;

  /// Aspect ratio of the tight `vynl.` lockup (width / height).
  static const double _aspectRatio = 3.22;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final letterColor = isDark ? const Color(0xFFF2EDE6) : colors.inkPrimary;
    final dotColor = isDark ? const Color(0xFFEA6F44) : const Color(0xFFDA5E34);

    final art = SizedBox(
      width: height * _aspectRatio,
      height: height,
      child: CustomPaint(
        painter: _VynlWordmarkPainter(
          letterColor: letterColor,
          dotColor: dotColor,
        ),
      ),
    );

    if (semanticLabel == null) {
      return ExcludeSemantics(child: art);
    }
    return Semantics(
      label: semanticLabel,
      header: true,
      child: art,
    );
  }
}

class _VynlWordmarkPainter extends CustomPainter {
  const _VynlWordmarkPainter({
    required this.letterColor,
    required this.dotColor,
  });

  final Color letterColor;
  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    // Design coordinate space: width = 322, height = 100.
    // Baseline at y = 74, cap/ascender top at y = 10, x-height top at y = 29,
    // descender bottom of 'y' at y = 93.
    final scale = size.height / 100.0;
    canvas.save();
    canvas.scale(scale, scale);

    final letterPaint = Paint()
      ..color = letterColor
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;

    // 1. Lowercase 'v' (geometric flat-cut strokes)
    final vPath = Path()
      ..moveTo(4, 29)
      ..lineTo(19, 29)
      ..lineTo(35.5, 60.5)
      ..lineTo(52, 29)
      ..lineTo(67, 29)
      ..lineTo(42.5, 74)
      ..lineTo(28.5, 74)
      ..close();
    canvas.drawPath(vPath, letterPaint);

    // 2. Lowercase 'y' (diagonal stem with crisp horizontal foot hook)
    final yPath = Path()
      ..moveTo(74, 29)
      ..lineTo(89, 29)
      ..lineTo(106.5, 60.5)
      ..lineTo(123.5, 29)
      ..lineTo(138.5, 29)
      ..lineTo(109.5, 83)
      ..quadraticBezierTo(105.5, 91, 96, 91)
      ..lineTo(79.5, 91)
      ..lineTo(79.5, 79)
      ..lineTo(93.5, 79)
      ..quadraticBezierTo(97.5, 79, 99.5, 74.5)
      ..lineTo(100, 73.5)
      ..close();
    canvas.drawPath(yPath, letterPaint);

    // 3. Lowercase 'n' (clean stem + geometric rounded shoulder)
    final nPath = Path()
      ..moveTo(150, 29)
      ..lineTo(163.5, 29)
      ..lineTo(163.5, 36.5)
      ..cubicTo(168, 30.2, 175.5, 27, 185, 27)
      ..cubicTo(201, 27, 210, 37, 210, 52.5)
      ..lineTo(210, 74)
      ..lineTo(195.5, 74)
      ..lineTo(195.5, 53.5)
      ..cubicTo(195.5, 44.5, 190.5, 39.5, 181.5, 39.5)
      ..cubicTo(171.5, 39.5, 164.5, 45.8, 164.5, 56)
      ..lineTo(164.5, 74)
      ..lineTo(150, 74)
      ..close();
    canvas.drawPath(nPath, letterPaint);

    // 4. Lowercase 'l' (straight crisp vertical ascender)
    canvas.drawRect(const Rect.fromLTWH(228, 10, 14.5, 64), letterPaint);

    // 5. Signature coral accent dot '.'
    final dotPaint = Paint()
      ..color = dotColor
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(267, 65.5), 11, dotPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_VynlWordmarkPainter oldDelegate) {
    return oldDelegate.letterColor != letterColor ||
        oldDelegate.dotColor != dotColor;
  }
}
