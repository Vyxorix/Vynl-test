import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/security/application/app_lock_controller.dart';
import 'package:vynl/features/security/domain/app_lock_models.dart';

/// Settings screen for optional local PIN & biometric app lock.
class AppLockScreen extends ConsumerStatefulWidget {
  const AppLockScreen({super.key});

  @override
  ConsumerState<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<AppLockScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          ref
              .read(appLockControllerProvider.notifier)
              .refreshBiometricAvailability(),
        );
      }
    });
  }

  Future<void> _setPin({required String title}) async {
    final first = TextEditingController();
    final confirm = TextEditingController();
    String? errorText;
    final pin = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: first,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: '4–8 digit PIN',
                  counterText: '',
                ),
              ),
              const SizedBox(height: VynlSpacing.sm),
              TextField(
                controller: confirm,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 8,
                decoration: InputDecoration(
                  labelText: 'Confirm PIN',
                  counterText: '',
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final raw = first.text.trim();
                final validDigits = RegExp(r'^\d{4,8}$').hasMatch(raw);
                if (!validDigits) {
                  setDialogState(() {
                    errorText = 'Enter 4 to 8 digits.';
                  });
                  return;
                }
                if (raw != confirm.text.trim()) {
                  setDialogState(() {
                    errorText = 'PINs do not match.';
                  });
                  return;
                }
                Navigator.of(dialogContext).pop(raw);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    first.dispose();
    confirm.dispose();
    if (pin != null && mounted) {
      await ref.read(appLockControllerProvider.notifier).enableWithPin(pin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockControllerProvider);
    final controller = ref.read(appLockControllerProvider.notifier);
    final colors = context.vynlColors;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('App lock')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: VynlSpacing.maxContentWidth,
            ),
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: VynlSpacing.md,
              ),
              children: <Widget>[
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      SwitchListTile(
                        value: lock.enabled,
                        onChanged: (enable) {
                          if (enable) {
                            unawaited(_setPin(title: 'Set app lock PIN'));
                          } else {
                            unawaited(controller.disable());
                          }
                        },
                        title: const Text('Require PIN to open Vynl'),
                        subtitle: const Text(
                          'Audio continues playing while locked',
                        ),
                      ),
                      if (lock.enabled) ...<Widget>[
                        const Divider(),
                        ListTile(
                          leading: Icon(
                            Icons.pin_outlined,
                            color: colors.inkPrimary,
                          ),
                          title: const Text('Change PIN'),
                          onTap: () =>
                              unawaited(_setPin(title: 'Change app lock PIN')),
                        ),
                        const Divider(),
                        SwitchListTile(
                          value: lock.useBiometric && lock.biometricAvailable,
                          onChanged: lock.biometricAvailable
                              ? (enabled) {
                                  unawaited(
                                    controller.setUseBiometric(enabled),
                                  );
                                }
                              : null,
                          title: const Text('Biometric unlock'),
                          subtitle: Text(
                            lock.biometricAvailable
                                ? 'Use device fingerprint or face unlock'
                                : 'No enrolled biometric sensor available',
                          ),
                        ),
                        const Divider(),
                        ListTile(
                          leading: Icon(
                            Icons.lock_outline_rounded,
                            color: colors.inkPrimary,
                          ),
                          title: const Text('Lock now'),
                          onTap: controller.lockNow,
                        ),
                      ],
                    ],
                  ),
                ),
                if (lock.enabled) ...<Widget>[
                  const SizedBox(height: VynlSpacing.lg),
                  const VynlSectionHeader(title: 'Auto-lock delay'),
                  const SizedBox(height: VynlSpacing.sm),
                  Wrap(
                    spacing: VynlSpacing.xs,
                    runSpacing: VynlSpacing.xs,
                    children: <Widget>[
                      for (final option in AppLockTimeout.values)
                        ChoiceChip(
                          label: Text(option.label),
                          selected: lock.timeout == option,
                          onSelected: (_) =>
                              unawaited(controller.setTimeout(option)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
