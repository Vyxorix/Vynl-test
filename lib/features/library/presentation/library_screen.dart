import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';

/// Filterable personal music collection categories.
enum LibrarySection {
  all(
    label: 'All',
    icon: Icons.library_music_outlined,
    emptyTitle: 'Your library is empty',
    emptyMessage:
        'Local audio scanning and metadata indexing arrive in Phase 2.',
  ),
  albums(
    label: 'Albums',
    icon: Icons.album_outlined,
    emptyTitle: 'No albums indexed',
    emptyMessage: 'Albums from your local collection will appear here.',
  ),
  artists(
    label: 'Artists',
    icon: Icons.person_outline_rounded,
    emptyTitle: 'No artists indexed',
    emptyMessage: 'Artists from your local collection will appear here.',
  ),
  playlists(
    label: 'Playlists',
    icon: Icons.queue_music_rounded,
    emptyTitle: 'No playlists yet',
    emptyMessage: 'Local playlists you create or import will appear here.',
  ),
  liked(
    label: 'Liked',
    icon: Icons.favorite_border_rounded,
    emptyTitle: 'No liked songs yet',
    emptyMessage: 'Tracks you favorite remain stored strictly on this device.',
  ),
  folders(
    label: 'Folders',
    icon: Icons.folder_outlined,
    emptyTitle: 'No folders selected',
    emptyMessage: 'Audio folder filtering arrives alongside local indexing.',
  );

  const LibrarySection({
    required this.label,
    required this.icon,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  final String label;
  final IconData icon;
  final String emptyTitle;
  final String emptyMessage;
}

/// Central personal music library destination.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibrarySection _selectedSection = LibrarySection.all;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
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
                SizedBox(
                  height: VynlSpacing.minTouchTarget,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: LibrarySection.values.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: VynlSpacing.xs),
                    itemBuilder: (context, index) {
                      final section = LibrarySection.values[index];
                      final isSelected = section == _selectedSection;

                      return Semantics(
                        selected: isSelected,
                        button: true,
                        label: '${section.label} library category',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            VynlSpacing.controlRadius,
                          ),
                          onTap: () {
                            setState(() {
                              _selectedSection = section;
                            });
                          },
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: VynlSpacing.minTouchTarget,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: VynlSpacing.md,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? colors.accent
                                  : colors.surface,
                              borderRadius: BorderRadius.circular(
                                VynlSpacing.controlRadius,
                              ),
                              border: Border.all(
                                color: isSelected
                                    ? colors.accent
                                    : colors.border,
                              ),
                            ),
                            child: Text(
                              section.label,
                              style: textTheme.labelMedium?.copyWith(
                                color: isSelected
                                    ? colors.onAccent
                                    : colors.inkPrimary,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                VynlEmptyState(
                  icon: _selectedSection.icon,
                  title: _selectedSection.emptyTitle,
                  message: _selectedSection.emptyMessage,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
