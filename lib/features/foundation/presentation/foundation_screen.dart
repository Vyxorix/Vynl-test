import 'package:flutter/material.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';

/// Milestone 0 foundation screen showcasing Vynl's identity and theme tokens.
class FoundationScreen extends StatelessWidget {
  const FoundationScreen({
    required this.selectedVariant,
    required this.onVariantChanged,
    super.key,
  });

  final VynlThemeVariant selectedVariant;
  final ValueChanged<VynlThemeVariant> onVariantChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final horizontalPadding = MediaQuery.sizeOf(context).width >= 600
        ? 24.0
        : 16.0;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _BrandHeader(colors: colors, textTheme: textTheme),
                  const SizedBox(height: 24),
                  _SectionPanel(
                    title: 'Theme Surface',
                    colors: colors,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Preview Vynl across daylight paper, dark charcoal, '
                          'and true #000000 AMOLED.',
                          style: textTheme.bodySmall,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<VynlThemeVariant>(
                            showSelectedIcon: false,
                            segments: const <ButtonSegment<VynlThemeVariant>>[
                              ButtonSegment<VynlThemeVariant>(
                                value: VynlThemeVariant.light,
                                label: Text('Light'),
                              ),
                              ButtonSegment<VynlThemeVariant>(
                                value: VynlThemeVariant.dark,
                                label: Text('Dark'),
                              ),
                              ButtonSegment<VynlThemeVariant>(
                                value: VynlThemeVariant.amoled,
                                label: Text('AMOLED'),
                              ),
                            ],
                            selected: <VynlThemeVariant>{selectedVariant},
                            onSelectionChanged: (selection) {
                              if (selection.isNotEmpty) {
                                onVariantChanged(selection.first);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionPanel(
                    title: 'Foundation Specification',
                    colors: colors,
                    child: const Column(
                      children: <Widget>[
                        _SpecRow(
                          label: 'Package ID',
                          value: AppInfo.applicationId,
                        ),
                        Divider(),
                        _SpecRow(
                          label: 'License',
                          value: AppInfo.licenseId,
                        ),
                        Divider(),
                        _SpecRow(
                          label: 'Privacy',
                          value: 'No accounts, analytics, or telemetry',
                        ),
                        Divider(),
                        _SpecRow(
                          label: 'Product Scope',
                          value: 'Personal library & opt-in search only',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({
    required this.colors,
    required this.textTheme,
  });

  final VynlColors colors;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Semantics(
          label: 'Vynl emblem',
          child: SizedBox.square(
            dimension: 56,
            child: CustomPaint(
              painter: _VinylMarkPainter(
                surfaceColor: colors.surfaceMuted,
                grooveColor: colors.border,
                ringColor: colors.inkPrimary,
                accentColor: colors.accent,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(AppInfo.appName, style: textTheme.displaySmall),
              const SizedBox(height: 4),
              Text(
                '${AppInfo.milestone} · ${AppInfo.developer}',
                style: textTheme.labelMedium?.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionPanel extends StatelessWidget {
  const _SectionPanel({
    required this.title,
    required this.colors,
    required this.child,
  });

  final String title;
  final VynlColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 112,
              child: Text(label, style: textTheme.labelMedium),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: textTheme.bodyMedium?.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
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
      ..strokeWidth = 2;
    canvas.drawCircle(center, outerRadius - 1, borderPaint);

    final groovePaint = Paint()
      ..color = grooveColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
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
