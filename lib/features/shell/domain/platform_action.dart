/// Verified internal routes reachable via `vynl://` deep links, app shortcuts,
/// and the Quick Settings tile.
enum VynlPlatformRoute {
  home,
  search,
  library,
  player,
  settings,
  stats,
  equalizer,
  backup,
  downloads,
  sources;

  /// Parses a raw `vynl://` URI string strictly, returning `null` on unknown
  /// schemes or unsupported destinations.
  static VynlPlatformRoute? parse(String? rawUri) {
    if (rawUri == null || rawUri.trim().isEmpty) {
      return null;
    }
    final uri = Uri.tryParse(rawUri.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'vynl') {
      return null;
    }
    final segment = uri.host.isNotEmpty
        ? uri.host.toLowerCase()
        : uri.pathSegments.isNotEmpty
            ? uri.pathSegments.first.toLowerCase()
            : '';
    return switch (segment) {
      'home' => VynlPlatformRoute.home,
      'search' => VynlPlatformRoute.search,
      'library' => VynlPlatformRoute.library,
      'player' || 'now-playing' || 'now_playing' => VynlPlatformRoute.player,
      'settings' => VynlPlatformRoute.settings,
      'stats' || 'profile' => VynlPlatformRoute.stats,
      'equalizer' || 'eq' || 'effects' => VynlPlatformRoute.equalizer,
      'backup' => VynlPlatformRoute.backup,
      'downloads' || 'offline' => VynlPlatformRoute.downloads,
      'sources' => VynlPlatformRoute.sources,
      _ => null,
    };
  }
}

/// Platform contract delivering cold-start and warm `vynl://` actions and
/// syncing the home-screen Now Playing widget.
abstract interface class PlatformActionsBridge {
  Future<String?> consumeInitialUri();

  Stream<String> get uriStream;

  Future<void> updateNowPlayingWidget({
    String? title,
    String? artist,
    String? artworkPath,
    required bool isPlaying,
  });
}
