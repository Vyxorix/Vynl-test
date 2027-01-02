import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/features/backup/presentation/backup_screen.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/presentation/downloads_screen.dart';
import 'package:vynl/features/effects/application/audio_effects_controller.dart';
import 'package:vynl/features/effects/presentation/equalizer_screen.dart';
import 'package:vynl/features/home/presentation/home_screen.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/presentation/library_screen.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/full_player_screen.dart';
import 'package:vynl/features/playback/presentation/mini_player.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/search/presentation/search_screen.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';
import 'package:vynl/features/settings/presentation/settings_screen.dart';
import 'package:vynl/features/shell/data/android_platform_actions_bridge.dart';
import 'package:vynl/features/shell/domain/platform_action.dart';
import 'package:vynl/features/shell/domain/vynl_tab.dart';
import 'package:vynl/features/sources/presentation/sources_screen.dart';
import 'package:vynl/features/stats/presentation/stats_screen.dart';
import 'package:vynl/features/updates/application/update_controller.dart';

/// Adaptive three-destination obsidian shell with floating frosted pill dock.
class VynlShell extends ConsumerStatefulWidget {
  const VynlShell({super.key});

  @override
  ConsumerState<VynlShell> createState() => _VynlShellState();
}

class _VynlShellState extends ConsumerState<VynlShell>
    with WidgetsBindingObserver {
  VynlTab _selectedTab = VynlTab.home;
  final List<VynlTab> _tabHistory = <VynlTab>[];
  StreamSubscription<String>? _actionSub;
  Timer? _startupUpdateTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final actionsBridge = ref.read(platformActionsBridgeProvider);
    _actionSub = actionsBridge.uriStream.listen(_handlePlatformUri);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(libraryControllerProvider.notifier).initialize());
        unawaited(ref.read(playlistsControllerProvider.notifier).refresh());
        unawaited(
          ref.read(downloadsControllerProvider.notifier).refreshEnvironment(),
        );
        // Listen for Android audio session IDs so saved DSP settings attach.
        ref.read(audioEffectsControllerProvider);
        // Warm AudioService lazily after first frame for instant startup.
        unawaited(ref.read(audioEngineProvider).initialize());
        unawaited(_consumeInitialAction(actionsBridge));
        // Defer optional update & announcement check so startup stays instant.
        _startupUpdateTimer = Timer(const Duration(milliseconds: 1800), () {
          if (mounted) {
            unawaited(
              ref.read(updateControllerProvider.notifier).checkOnStartupIfDue(),
            );
          }
        });
      }
    });
  }

  Future<void> _consumeInitialAction(PlatformActionsBridge bridge) async {
    final uri = await bridge.consumeInitialUri();
    if (mounted && uri != null) {
      _handlePlatformUri(uri);
    }
  }

  void _handlePlatformUri(String rawUri) {
    final parsed = Uri.tryParse(rawUri.trim());
    if (parsed != null &&
        (parsed.scheme == 'content' || parsed.scheme == 'file') &&
        mounted) {
      final title = parsed.pathSegments.isNotEmpty
          ? parsed.pathSegments.last
          : 'Audio file';
      final summary = TrackSummary(
        id: 'external_${rawUri.hashCode}',
        title: title,
        artist: 'External file',
        duration: Duration.zero,
        contentUri: parsed.scheme == 'content' ? rawUri : null,
        filePath: parsed.scheme == 'file' ? parsed.toFilePath() : null,
      );
      unawaited(
        ref
            .read(playbackControllerProvider.notifier)
            .playQueue(<TrackSummary>[summary], initialIndex: 0),
      );
      _pushRoute(const FullPlayerScreen());
      return;
    }
    final route = VynlPlatformRoute.parse(rawUri);
    if (route == null || !mounted) {
      return;
    }
    switch (route) {
      case VynlPlatformRoute.home:
        _selectTab(VynlTab.home);
      case VynlPlatformRoute.search:
        _selectTab(VynlTab.search);
      case VynlPlatformRoute.library:
        _selectTab(VynlTab.library);
      case VynlPlatformRoute.player:
        _pushRoute(const FullPlayerScreen());
      case VynlPlatformRoute.settings:
        _pushRoute(const SettingsScreen());
      case VynlPlatformRoute.stats:
        _pushRoute(const StatsScreen());
      case VynlPlatformRoute.equalizer:
        _pushRoute(const EqualizerScreen());
      case VynlPlatformRoute.backup:
        _pushRoute(const BackupScreen());
      case VynlPlatformRoute.downloads:
        _pushRoute(const DownloadsScreen());
      case VynlPlatformRoute.sources:
        _pushRoute(const SourcesScreen());
    }
  }

  void _pushRoute(Widget screen) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => screen),
      ),
    );
  }

  @override
  void dispose() {
    _startupUpdateTimer?.cancel();
    _startupUpdateTimer = null;
    unawaited(_actionSub?.cancel());
    _actionSub = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        ref
            .read(libraryControllerProvider.notifier)
            .recheckPermissionAfterSettings(),
      );
      unawaited(
        ref.read(downloadsControllerProvider.notifier).refreshEnvironment(),
      );
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      ref.read(playbackControllerProvider.notifier).persistPositionNow();
    }
  }

  void _selectTab(VynlTab nextTab) {
    if (nextTab == _selectedTab) {
      return;
    }
    setState(() {
      if (nextTab == VynlTab.home) {
        _tabHistory.clear();
      } else {
        _tabHistory.remove(nextTab);
        _tabHistory.add(_selectedTab);
      }
      _selectedTab = nextTab;
    });
  }

  void _handleBackNavigation() {
    if (_selectedTab == VynlTab.home) {
      return;
    }
    setState(() {
      if (_tabHistory.isNotEmpty) {
        _selectedTab = _tabHistory.removeLast();
      } else {
        _selectedTab = VynlTab.home;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isWide = MediaQuery.sizeOf(context).width >= 600;
    final disableBlur = ref.watch(
      visualAndScanPrefsProvider.select((p) => p.disableBlur),
    );
    final showMiniPlayer = ref.watch(
      playbackControllerProvider.select((s) => s.shouldShowMiniPlayer),
    );

    final bodyStack = IndexedStack(
      index: _selectedTab.index,
      children: <Widget>[
        HomeScreen(onSelectTab: _selectTab),
        const SearchScreen(),
        const LibraryScreen(),
      ],
    );

    final pillBg = isDark
        ? const Color(0xFF121218).withValues(alpha: 0.84)
        : Colors.white.withValues(alpha: 0.90);
    final pillBorder =
        isDark ? Colors.white.withValues(alpha: 0.11) : colors.border;

    return PopScope(
      canPop: _selectedTab == VynlTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackNavigation();
        }
      },
      child: isWide
          ? Scaffold(
              body: Row(
                children: <Widget>[
                  NavigationRail(
                    selectedIndex: _selectedTab.index,
                    onDestinationSelected: (index) {
                      _selectTab(VynlTab.values[index]);
                    },
                    labelType: NavigationRailLabelType.all,
                    destinations: VynlTab.values
                        .map(
                          (tab) => NavigationRailDestination(
                            icon: Icon(tab.icon),
                            selectedIcon: Icon(tab.selectedIcon),
                            label: Text(tab.label),
                          ),
                        )
                        .toList(growable: false),
                  ),
                  VerticalDivider(width: 1, color: colors.border),
                  Expanded(
                    child: Stack(
                      children: <Widget>[
                        Positioned.fill(child: bodyStack),
                        Positioned(
                          left: VynlSpacing.md,
                          right: VynlSpacing.md,
                          bottom: VynlSpacing.sm,
                          child: SafeArea(
                            top: false,
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 620),
                                child: const MiniPlayerBar(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : Scaffold(
              body: Stack(
                children: <Widget>[
                  Positioned.fill(child: bodyStack),
                  Positioned(
                    left: VynlSpacing.sm + 2,
                    right: VynlSpacing.sm + 2,
                    bottom: 0,
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const MiniPlayerBar(),
                          if (showMiniPlayer)
                            const SizedBox(height: VynlSpacing.xs),
                          _FloatingPillNavBar(
                            selectedIndex: _selectedTab.index,
                            onSelected: (index) {
                              _selectTab(VynlTab.values[index]);
                            },
                            pillBg: disableBlur ? colors.surface : pillBg,
                            pillBorder: pillBorder,
                            isDark: isDark,
                            disableBlur: disableBlur,
                          ),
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

/// Sleek fixed-height floating capsule nav bar stripping Android system bar
/// insets and duplicate Material 3 indicator ripples for one crisp feedback.
class _FloatingPillNavBar extends StatefulWidget {
  const _FloatingPillNavBar({
    required this.selectedIndex,
    required this.onSelected,
    required this.pillBg,
    required this.pillBorder,
    required this.isDark,
    required this.disableBlur,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Color pillBg;
  final Color pillBorder;
  final bool isDark;
  final bool disableBlur;

  @override
  State<_FloatingPillNavBar> createState() => _FloatingPillNavBarState();
}

class _FloatingPillNavBarState extends State<_FloatingPillNavBar> {
  int? _pressedIndex;
  int _lastPressedIndex = 0;

  void _handlePointerDown(PointerDownEvent event, double totalWidth) {
    if (totalWidth <= 0) {
      return;
    }
    final count = VynlTab.values.length;
    final idx = (event.localPosition.dx / (totalWidth / count))
        .floor()
        .clamp(0, count - 1);
    if (_pressedIndex != idx || _lastPressedIndex != idx) {
      setState(() {
        _pressedIndex = idx;
        _lastPressedIndex = idx;
      });
    }
  }

  void _clearPressed() {
    if (_pressedIndex != null && mounted) {
      setState(() => _pressedIndex = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final selectedIndex = widget.selectedIndex;
    final alignmentX = switch (selectedIndex) {
      0 => -1.0,
      1 => 0.0,
      _ => 1.0,
    };
    final activePillFill = widget.isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);
    final pressPillFill = widget.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.05);
    final pressedAlignmentX = switch (_lastPressedIndex) {
      0 => -1.0,
      1 => 0.0,
      _ => 1.0,
    };

    final inner = Container(
      height: 60,
      decoration: BoxDecoration(
        color: widget.pillBg,
        borderRadius: BorderRadius.circular(VynlSpacing.pillRadius),
        border: Border.all(color: widget.pillBorder),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: widget.isDark ? 0.50 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        removeBottom: true,
        child: MediaQuery.removeViewPadding(
          context: context,
          removeTop: true,
          removeBottom: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (event) =>
                    _handlePointerDown(event, constraints.maxWidth),
                onPointerUp: (_) => _clearPressed(),
                onPointerCancel: (_) => _clearPressed(),
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    // Single capsule press highlight matching active pill.
                    IgnorePointer(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Align(
                          alignment: Alignment(pressedAlignmentX, 0),
                          child: FractionallySizedBox(
                            widthFactor: 1 / VynlTab.values.length,
                            heightFactor: 1,
                            child: AnimatedOpacity(
                              opacity: _pressedIndex != null ? 1.0 : 0.0,
                              duration: disableAnimations
                                  ? Duration.zero
                                  : Duration(
                                      milliseconds:
                                          _pressedIndex != null ? 80 : 180,
                                    ),
                              curve: Curves.easeOutCubic,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: pressPillFill,
                                  borderRadius: BorderRadius.circular(
                                    VynlSpacing.pillRadius,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: AnimatedAlign(
                        duration: disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment(alignmentX, 0),
                        child: FractionallySizedBox(
                          widthFactor: 1 / VynlTab.values.length,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: activePillFill,
                              borderRadius: BorderRadius.circular(
                                VynlSpacing.pillRadius,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 56,
                      child: Theme(
                        data: Theme.of(context).copyWith(
                          splashFactory: NoSplash.splashFactory,
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          hoverColor: Colors.transparent,
                          focusColor: Colors.transparent,
                        ),
                        child: NavigationBar(
                          height: 56,
                          selectedIndex: selectedIndex,
                          onDestinationSelected: widget.onSelected,
                          destinations: VynlTab.values
                              .map(
                                (tab) => NavigationDestination(
                                  icon: Icon(tab.icon),
                                  selectedIcon: Icon(tab.selectedIcon),
                                  label: tab.label,
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(VynlSpacing.pillRadius),
      child: widget.disableBlur
          ? inner
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: inner,
            ),
    );
  }
}
