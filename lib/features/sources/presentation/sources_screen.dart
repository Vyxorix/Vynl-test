import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// Consumer settings screen showing registered music sources, availability,
/// capabilities, enable/disable toggles, and removal for external sources.
class SourcesScreen extends ConsumerWidget {
  const SourcesScreen({super.key});

  Future<void> _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    MusicSourceDescriptor descriptor,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${descriptor.displayName}?'),
        content: const Text(
          'Removes this source from Search and Sources. '
          'Music stored on your device stays untouched.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(sourceRegistryProvider.notifier)
          .unregisterProvider(descriptor.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(sourceRegistryProvider);
    final controller = ref.read(sourceRegistryProvider.notifier);
    final offlineMode = ref.watch(
      downloadsControllerProvider.select((s) => s.offlineMode),
    );
    final networkType = ref.watch(
      downloadsControllerProvider.select((s) => s.networkType),
    );
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Music sources')),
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
                const VynlSectionHeader(title: 'Active sources'),
                const SizedBox(height: VynlSpacing.sm),
                for (var i = 0; i < registry.providers.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: VynlSpacing.sm),
                  _SourceCard(
                    provider: registry.providers[i],
                    isEnabled: registry.isSourceEnabled(
                      registry.providers[i].descriptor,
                    ),
                    availability: registry.availabilityFor(
                      registry.providers[i],
                      offlineMode: offlineMode,
                      networkType: networkType,
                    ),
                    errorMessage: registry.errorMessagesBySource[
                        registry.providers[i].descriptor.id],
                    onToggleEnabled:
                        registry.providers[i].descriptor.isRemovable
                            ? (enabled) {
                                unawaited(
                                  controller.setProviderEnabled(
                                    registry.providers[i].descriptor.id,
                                    enabled: enabled,
                                  ),
                                );
                              }
                            : null,
                    onRemove: registry.providers[i].descriptor.isRemovable
                        ? () {
                            unawaited(
                              _confirmRemove(
                                context,
                                ref,
                                registry.providers[i].descriptor,
                              ),
                            );
                          }
                        : null,
                  ),
                ],
                const SizedBox(height: VynlSpacing.md),
                Text(
                  'YouTube Music connects directly from your device with zero '
                  'Vynl servers. Residential Wi-Fi or mobile data works more '
                  'reliably than VPNs or datacenter IPs.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.provider,
    required this.isEnabled,
    required this.availability,
    this.errorMessage,
    this.onToggleEnabled,
    this.onRemove,
  });

  final MusicSourceProvider provider;
  final bool isEnabled;
  final MusicSourceAvailability availability;
  final String? errorMessage;
  final ValueChanged<bool>? onToggleEnabled;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final descriptor = provider.descriptor;
    final isLocal = descriptor.kind == MusicSourceKind.local;
    final statusColor = switch (availability) {
      MusicSourceAvailability.available => colors.accent,
      MusicSourceAvailability.error => colors.error,
      _ => colors.inkSecondary,
    };

    return VynlSurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isLocal ? Icons.phone_android_rounded : Icons.cloud_outlined,
                color: colors.inkPrimary,
                size: 22,
              ),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      descriptor.displayName,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (descriptor.description.isNotEmpty)
                      Text(
                        descriptor.description,
                        style: textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (onToggleEnabled != null)
                Switch(
                  value: isEnabled,
                  onChanged: onToggleEnabled,
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.xs,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceMuted,
                    borderRadius: BorderRadius.circular(
                      VynlSpacing.artworkRadius,
                    ),
                  ),
                  child: Text(
                    availability.displayLabel,
                    style: textTheme.labelSmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: VynlSpacing.sm),
          Row(
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: VynlSpacing.xs),
              Expanded(
                child: Text(
                  errorMessage != null &&
                          availability == MusicSourceAvailability.error
                      ? '${availability.displayLabel} · $errorMessage'
                      : availability.displayLabel,
                  style: textTheme.labelSmall?.copyWith(color: statusColor),
                ),
              ),
              if (onRemove != null)
                TextButton(
                  onPressed: onRemove,
                  child: Text(
                    'Remove',
                    style: textTheme.labelMedium?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: VynlSpacing.xs),
          Wrap(
            spacing: VynlSpacing.xs,
            runSpacing: VynlSpacing.xxs,
            children: <Widget>[
              for (final cap in descriptor.capabilities.activeLabels)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.xs,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceMuted,
                    borderRadius: BorderRadius.circular(
                      VynlSpacing.artworkRadius,
                    ),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(cap, style: textTheme.labelSmall),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
