import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';

/// Search screen scoped strictly to local library and user-enabled sources.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _clearQuery() {
    _queryController.clear();
    setState(() {
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final trimmed = _query.trim();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Search'),
        actions: const <Widget>[
          ProfileSettingsButton(),
          SizedBox(width: VynlSpacing.xs),
        ],
      ),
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
                TextField(
                  controller: _queryController,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) {
                    setState(() {
                      _query = value;
                    });
                  },
                  decoration: InputDecoration(
                    hintText: 'Search local library or enabled sources',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: colors.inkSecondary,
                    ),
                    suffixIcon: trimmed.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search query',
                            onPressed: _clearQuery,
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: VynlSpacing.sm),
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: VynlSpacing.sm,
                        vertical: VynlSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceMuted,
                        borderRadius: BorderRadius.circular(
                          VynlSpacing.artworkRadius,
                        ),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        'Scope: Local library',
                        style: textTheme.labelSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: VynlSpacing.lg),
                if (trimmed.isEmpty)
                  const VynlEmptyState(
                    icon: Icons.manage_search_rounded,
                    title: 'Search your music',
                    message:
                        'Search covers only your local library and sources '
                        'you explicitly enable. Local audio indexing arrives '
                        'in Phase 2.',
                  )
                else
                  VynlEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No matches for "$trimmed"',
                    message:
                        'No indexed local tracks or enabled external sources '
                        'are available yet.',
                    action: OutlinedButton.icon(
                      onPressed: _clearQuery,
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('Clear search'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
