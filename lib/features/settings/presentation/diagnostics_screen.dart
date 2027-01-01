import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';

/// Offline diagnostics viewer for manually copying local error events.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  @override
  Widget build(BuildContext context) {
    final entries = VynlLocalLog.entries;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnostics'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Copy log',
            onPressed: entries.isEmpty
                ? null
                : () {
                    unawaited(
                      Clipboard.setData(
                        ClipboardData(text: VynlLocalLog.formatAll()),
                      ),
                    );
                  },
            icon: const Icon(Icons.copy_rounded),
          ),
          IconButton(
            tooltip: 'Clear log',
            onPressed: entries.isEmpty
                ? null
                : () => setState(VynlLocalLog.clear),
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
