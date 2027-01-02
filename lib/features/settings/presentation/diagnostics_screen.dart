import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_motion.dart';

/// Offline diagnostics viewer for manually copying local error events.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = VynlLocalLog.entries;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnostics'),
        actions: <Widget>[
          IconButton(
            tooltip: _copied ? 'Copied' : 'Copy log',
            onPressed: entries.isEmpty
                ? null
                : () {
                    unawaited(
                      Clipboard.setData(
                        ClipboardData(text: VynlLocalLog.formatAll()),
                      ),
                    );
                    setState(() => _copied = true);
                    _copiedTimer?.cancel();
                    _copiedTimer = Timer(const Duration(seconds: 2), () {
                      if (mounted) {
                        setState(() => _copied = false);
                      }
                    });
                  },
            icon: VynlAnimatedIcon(
              icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Clear log',
            onPressed:
                entries.isEmpty ? null : () => setState(VynlLocalLog.clear),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: entries.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(VynlSpacing.lg),
                child: VynlEmptyState(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'No events recorded',
                  message: 'Recent local playback or scan errors appear here.',
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(VynlSpacing.md),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: VynlSpacing.xs),
                  child: SelectableText(
                    entries[entries.length - 1 - index],
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                );
              },
            ),
    );
  }
}
