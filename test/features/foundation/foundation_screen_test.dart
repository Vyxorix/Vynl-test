import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/app/vynl_app.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';

void main() {
  testWidgets('renders foundation details and switches themes cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(const VynlApp());

    expect(find.text(AppInfo.appName), findsOneWidget);
    expect(find.text(AppInfo.applicationId), findsOneWidget);
    expect(find.text(AppInfo.licenseId), findsOneWidget);
    expect(find.textContaining('Discover'), findsNothing);

    final initialScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(initialScaffold.backgroundColor, isNull);
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).scaffoldBackgroundColor,
      VynlColors.amoled.canvas,
    );

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(Scaffold))).scaffoldBackgroundColor,
      VynlColors.light.canvas,
    );

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(
      Theme.of(tester.element(find.byType(Scaffold))).scaffoldBackgroundColor,
      VynlColors.dark.canvas,
    );
  });

  testWidgets('theme buttons meet 48dp minimum touch target size', (
    tester,
  ) async {
    await tester.pumpWidget(const VynlApp());

    for (final label in const <String>['Light', 'Dark', 'AMOLED']) {
      final size = tester.getSize(find.text(label));
      final ancestorButton = find.ancestor(
        of: find.text(label),
        matching: find.byType(SegmentedButton<VynlThemeVariant>),
      );
      expect(size.height, greaterThan(0));
      expect(tester.getSize(ancestorButton).height, greaterThanOrEqualTo(48));
    }
  });
}
