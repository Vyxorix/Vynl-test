import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/localization/vynl_localizations.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_wordmark.dart';
import 'package:vynl/features/security/application/app_lock_controller.dart';

/// Wraps the root shell and blocks access when optional app lock is engaged.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  final TextEditingController _pinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(appLockControllerProvider.notifier);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      controller.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      controller.onAppResumed();
    }
  }

  Future<void> _submitPin() async {
    final pin = _pinController.text;
    if (pin.isEmpty) {
      return;
    }
    final ok =
        await ref.read(appLockControllerProvider.notifier).unlockWithPin(pin);
    if (ok && mounted) {
      _pinController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockControllerProvider);
    if (!lock.isLocked) {
      return widget.child;
    }

    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final l10n = VynlLocalizations.of(context);

    return Scaffold(
      backgroundColor: colors.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(VynlSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Center(child: VynlWordmark(height: 36)),
                  const SizedBox(height: VynlSpacing.md),
                  Text(
                    l10n.text('unlock_vynl'),
                    textAlign: TextAlign.center,
                    style: textTheme.headlineSmall,
                  ),
                  const SizedBox(height: VynlSpacing.md),
                  TextField(
                    controller: _pinController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 8,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => unawaited(_submitPin()),
                    decoration: InputDecoration(
                      labelText: l10n.text('enter_pin'),
                      counterText: '',
                      errorText: lock.errorMessage,
                    ),
                  ),
                  const SizedBox(height: VynlSpacing.sm),
                  FilledButton(
                    onPressed: () => unawaited(_submitPin()),
                    child: const Text('Unlock'),
                  ),
                  if (lock.useBiometric && lock.biometricAvailable) ...<Widget>[
                    const SizedBox(height: VynlSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: () {
                        unawaited(
                          ref
                              .read(appLockControllerProvider.notifier)
                              .unlockWithBiometric(),
                        );
                      },
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: const Text('Use biometrics'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
