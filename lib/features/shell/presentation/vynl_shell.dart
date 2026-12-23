import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/features/home/presentation/home_screen.dart';
import 'package:vynl/features/library/presentation/library_screen.dart';
import 'package:vynl/features/playback/presentation/mini_player.dart';
import 'package:vynl/features/search/presentation/search_screen.dart';
import 'package:vynl/features/shell/domain/vynl_tab.dart';

/// Adaptive three-destination application shell with persistent mini-player.
class VynlShell extends StatefulWidget {
  const VynlShell({super.key});

  @override
  State<VynlShell> createState() => _VynlShellState();
}

class _VynlShellState extends State<VynlShell> {
  VynlTab _selectedTab = VynlTab.home;
  final List<VynlTab> _tabHistory = <VynlTab>[];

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
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: NavigationBar(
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
    );
  }
}
