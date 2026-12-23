/// Centralized key constants for persisted local preferences and state.
abstract final class StorageKeys {
  static const String themePreference = 'vynl.theme_preference';
  static const String amoledForSystemDark = 'vynl.amoled_for_system_dark';
  static const String playbackSession = 'vynl.playback_session';

  static const Set<String> allowList = <String>{
    themePreference,
    amoledForSystemDark,
    playbackSession,
  };
}
