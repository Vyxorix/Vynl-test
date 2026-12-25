import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/features/backup/presentation/backup_screen.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/presentation/downloads_screen.dart';
import 'package:vynl/features/effects/application/audio_effects_controller.dart';
import 'package:vynl/features/effects/presentation/equalizer_screen.dart';
import 'package:vynl/features/home/presentation/home_screen.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/presentation/library_screen.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/presentation/full_player_screen.dart';
import 'package:vynl/features/playback/presentation/mini_player.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/search/presentation/search_screen.dart';
import 'package:vynl/features/settings/presentation/settings_screen.dart';
import 'package:vynl/features/shell/data/android_platform_actions_bridge.dart';
import 'package:vynl/features/shell/domain/platform_action.dart';
import 'package:vynl/features/shell/domain/vynl_tab.dart';
import 'package:vynl/features/sources/presentation/sources_screen.dart';
import 'package:vynl/features/stats/presentation/stats_screen.dart';

/// Adaptive three-destination application shell with persistent mini-player.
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
        // Listen for Android audio session IDs so saved DSP settings attach automatically.
        ref.read(audioEffectsControllerProvider);
        // Warm AudioService lazily after first frame for instant startup.
        unawaited(ref.read(audioEngineProvider).initialize());
        unawaited(_consumeInitialAction(actionsBridge));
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
    final isWide = MediaQuery.sizeOf(context).width >= 600;

    final bodyStack = IndexedStack(
      index: _selectedTab.index,
      children: <Widget>[
        HomeScreen(onSelectTab: _selectTab),
        const SearchScreen(),
        const LibraryScreen(),
      ],
    );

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
                    child: Column(
                      children: <Widget>[
                        Expanded(child: bodyStack),
                        const MiniPlayerBar(),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : Scaffold(
              body: Column(
                children: <Widget>[
                  Expanded(child: bodyStack),
                  const MiniPlayerBar(),
                ],
              ),
              bottomNavigationBar: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: SafeArea(
                  top: false,
                  child: NavigationBar(
                    height: 56,
                    selectedIndex: _selectedTab.index,
                    onDestinationSelected: (index) {
                      _selectTab(VynlTab.values[index]);
                    },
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
            ),
    );
  }
}
