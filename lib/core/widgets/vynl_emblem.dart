import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';

/// Geometric Analog Precision vinyl mark rendered cleanly at any size.
class VynlEmblem extends StatelessWidget {
  const VynlEmblem({
    this.size = 48,
    this.semanticLabel = 'Vynl emblem',
    super.key,
  });

  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final widget = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _VinylMarkPainter(
          surfaceColor: colors.surfaceMuted,
          grooveColor: colors.border,
          ringColor: colors.inkPrimary,
          accentColor: colors.accent,
        ),
      ),
    );

    if (semanticLabel == null) {
      return ExcludeSemantics(child: widget);
    }

    return Semantics(
      label: semanticLabel,
      image: true,
      child: widget,
    );
  }
}

class _VinylMarkPainter extends CustomPainter {
  const _VinylMarkPainter({
    required this.surfaceColor,
    required this.grooveColor,
    required this.ringColor,
    required this.accentColor,
  });

  final Color surfaceColor;
  final Color grooveColor;
  final Color ringColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outerRadius = size.shortestSide / 2;

    final discPaint = Paint()..color = surfaceColor;
    canvas.drawCircle(center, outerRadius, discPaint);

    final borderPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = (outerRadius * 0.075).clamp(1.25, 2.5);
    canvas.drawCircle(center, outerRadius - 1, borderPaint);

    final groovePaint = Paint()
      ..color = grooveColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = (outerRadius * 0.045).clamp(0.9, 1.6);
    canvas.drawCircle(center, outerRadius * 0.72, groovePaint);
    canvas.drawCircle(center, outerRadius * 0.52, groovePaint);

    final labelPaint = Paint()..color = accentColor;
    canvas.drawCircle(center, outerRadius * 0.28, labelPaint);

    final spindlePaint = Paint()..color = surfaceColor;
    canvas.drawCircle(center, outerRadius * 0.08, spindlePaint);
  }

  @override
  bool shouldRepaint(_VinylMarkPainter oldDelegate) {
    return oldDelegate.surfaceColor != surfaceColor ||
        oldDelegate.grooveColor != grooveColor ||
        oldDelegate.ringColor != ringColor ||
        oldDelegate.accentColor != accentColor;
  }
}
