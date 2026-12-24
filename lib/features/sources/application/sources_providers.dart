import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/sources/data/local_music_source_provider.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

final localMusicSourceProvider = Provider<LocalMusicSourceProvider>((ref) {
  final repository = ref.watch(localLibraryRepositoryProvider);
  return LocalMusicSourceProvider(repository);
});

final enabledMusicSourcesProvider = Provider<List<MusicSourceProvider>>((ref) {
  return <MusicSourceProvider>[ref.watch(localMusicSourceProvider)];
});
