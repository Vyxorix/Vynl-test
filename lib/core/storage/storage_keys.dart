/// Centralized key constants for persisted local preferences and state.
abstract final class StorageKeys {
  static const String themePreference = 'vynl.theme_preference';
  static const String amoledForSystemDark = 'vynl.amoled_for_system_dark';
  static const String playbackSession = 'vynl.playback_session';
  static const String offlineMode = 'vynl.offline_mode';
  static const String wifiOnlyDownloads = 'vynl.wifi_only_downloads';
  static const String downloadLocationPath = 'vynl.download_location_path';
  static const String disabledSourceIds = 'vynl.disabled_source_ids';
  static const String selectedSearchSourceIds =
      'vynl.selected_search_source_ids';
  static const String onlineLyricsEnabled = 'vynl.online_lyrics_enabled';
  static const String audioEffectsConfig = 'vynl.audio_effects_config';
  static const String localProfile = 'vynl.local_profile';
  static const String privateSessionEnabled = 'vynl.private_session_enabled';

  static const Set<String> allowList = <String>{
    themePreference,
    amoledForSystemDark,
    playbackSession,
    offlineMode,
    wifiOnlyDownloads,
    downloadLocationPath,
    disabledSourceIds,
    selectedSearchSourceIds,
    onlineLyricsEnabled,
    audioEffectsConfig,
    localProfile,
    privateSessionEnabled,
  };
}
