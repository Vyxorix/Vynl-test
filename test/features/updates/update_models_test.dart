import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/core/widgets/vynl_motion.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';
import 'package:vynl/features/updates/domain/update_models.dart';

void main() {
  group('Default mono accent', () {
    test('defaults to mono and preserves high contrast across themes', () {
      expect(const VisualAndScanPrefs().accentPreset, VynlAccentPreset.mono);
      expect(VynlAccentPreset.fromId(null), VynlAccentPreset.mono);
      expect(VynlAccentPreset.fromId('unknown'), VynlAccentPreset.mono);

      final light =
          VynlTheme.light(accentOverride: VynlAccentPreset.mono.color);
      final dark = VynlTheme.dark(accentOverride: VynlAccentPreset.mono.color);
      final amoled =
          VynlTheme.amoled(accentOverride: VynlAccentPreset.mono.color);

      expect(light.colorScheme.primary.computeLuminance(), lessThan(0.15));
      expect(dark.colorScheme.primary.computeLuminance(), greaterThan(0.70));
      expect(amoled.colorScheme.primary.computeLuminance(), greaterThan(0.70));
    });
  });

  group('SemVer & release parsing', () {
    test('parses tags and compares versions correctly', () {
      final v100 = SemVer.tryParse('v1.0.0')!;
      final v101 = SemVer.tryParse('1.0.1')!;
      final v110 = SemVer.tryParse('v1.1.0')!;
      final v100Rc = SemVer.tryParse('1.0.0-rc1')!;

      expect(v101.isNewerThan(v100), isTrue);
      expect(v110.isNewerThan(v101), isTrue);
      expect(v100.isNewerThan(v100Rc), isTrue);
      expect(v100.isNewerThan(v101), isFalse);
      expect(SemVer.tryParse('invalid'), isNull);
    });

    test('parses GitHub release JSON assets and SHA-256 checksum', () {
      const hash =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      final info = AppUpdateInfo.fromGitHubReleaseJson(<Object?, Object?>{
        'tag_name': 'v1.2.0',
        'name': 'Vynl 1.2.0',
        'body': '## Changes\n- Faster playback\nSHA-256: $hash',
        'html_url': 'https://github.com/Vyxorix/Vynl/releases/tag/v1.2.0',
        'assets': <Object?>[
          <Object?, Object?>{
            'name': 'vynl-v1.2.0.apk',
            'size': 31457280,
            'browser_download_url':
                'https://github.com/Vyxorix/Vynl/releases/download/v1.2.0/vynl-v1.2.0.apk',
          },
          <Object?, Object?>{
            'name': 'vynl-v1.2.0.apk.sha256',
            'size': 82,
            'browser_download_url':
                'https://github.com/Vyxorix/Vynl/releases/download/v1.2.0/vynl-v1.2.0.apk.sha256',
          },
        ],
      });

      expect(info, isNotNull);
      expect(info!.version, '1.2.0');
      expect(info.apkName, 'vynl-v1.2.0.apk');
      expect(info.apkSizeBytes, 31457280);
      expect(info.sha256AssetUrl, isNotNull);
      expect(info.expectedSha256, hash);
    });

    test('filters announcements by version range, expiry, and HTTPS URL', () {
      final now = DateTime.utc(2027, 1, 2);
      final active = AppAnnouncement.fromJson(<Object?, Object?>{
        'id': 'notice-1',
        'title': 'Welcome',
        'body': 'Fresh release ready.',
        'severity': 'important',
        'minVersion': '1.0.0',
        'maxVersion': '1.5.0',
        'expiresAt': '2027-02-01T00:00:00Z',
        'actionUrl': 'https://github.com/Vyxorix/Vynl',
      })!;
      expect(active.appliesToVersion('1.0.0', now), isTrue);
      expect(active.appliesToVersion('2.0.0', now), isFalse);
      expect(
        active.appliesToVersion('1.0.0', DateTime.utc(2027, 3, 1)),
        isFalse,
      );
      expect(active.actionUrl, 'https://github.com/Vyxorix/Vynl');

      final unsafe = AppAnnouncement.fromJson(<Object?, Object?>{
        'id': 'notice-2',
        'title': 'Bad link',
        'body': 'Dropped unsafe scheme.',
        'actionUrl': 'http://example.com',
      })!;
      expect(unsafe.actionUrl, isNull);
    });
  });

  testWidgets('VynlSwitch toggles smoothly and meets 48dp touch target',
      (tester) async {
    var toggled = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: VynlTheme.dark(accentOverride: VynlAccentPreset.mono.color),
        home: StatefulBuilder(
          builder: (context, setState) {
            return Scaffold(
              body: Center(
                child: VynlSwitch(
                  value: toggled,
                  semanticLabel: 'Auto-check updates',
                  onChanged: (next) => setState(() => toggled = next),
                ),
              ),
            );
          },
        ),
      ),
    );

    final size = tester.getSize(find.byType(VynlSwitch));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));

    await tester.tap(find.byType(VynlSwitch));
    await tester.pumpAndSettle();
    expect(toggled, isTrue);
  });
}
