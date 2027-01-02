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
  static const String localeCode = 'vynl.locale_code';
  static const String appLockEnabled = 'vynl.app_lock_enabled';
  static const String appLockPinHash = 'vynl.app_lock_pin_hash';
  static const String appLockPinSalt = 'vynl.app_lock_pin_salt';
  static const String appLockUseBiometric = 'vynl.app_lock_use_biometric';
  static const String appLockTimeoutSeconds = 'vynl.app_lock_timeout_seconds';
  static const String showContinueListening = 'vynl.show_continue_listening';
  static const String recentSearchQueries = 'vynl.recent_search_queries';
  static const String skipSilenceEnabled = 'vynl.skip_silence_enabled';
  static const String crossfadeSeconds = 'vynl.crossfade_seconds';
  static const String replayGainMode = 'vynl.replay_gain_mode';
  static const String minTrackDurationMs = 'vynl.min_track_duration_ms';
  static const String disableBlur = 'vynl.disable_blur';
  static const String customAccentId = 'vynl.custom_accent_id';
  static const String longAudioPositions = 'vynl.long_audio_positions';
  static const String savedQueues = 'vynl.saved_queues';
  static const String customSmartPlaylists = 'vynl.custom_smart_playlists';
  static const String homeHiddenSections = 'vynl.home_hidden_sections';
  static const String lastBackupAtMs = 'vynl.last_backup_at_ms';
  static const String backupReminderDays = 'vynl.backup_reminder_days';
  static const String libraryShowOnline = 'vynl.library_show_online';
  static const String dataSaverEnabled = 'vynl.data_saver_enabled';
  static const String autoUpdateEnabled = 'vynl.auto_update_enabled';
  static const String lastUpdateCheckAtMs = 'vynl.last_update_check_at_ms';
  static const String dismissedAnnouncementIds =
      'vynl.dismissed_announcement_ids';
  static const String skippedUpdateVersion = 'vynl.skipped_update_version';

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
    localeCode,
    appLockEnabled,
    appLockPinHash,
    appLockPinSalt,
    appLockUseBiometric,
    appLockTimeoutSeconds,
    showContinueListening,
    recentSearchQueries,
    skipSilenceEnabled,
    crossfadeSeconds,
    replayGainMode,
    minTrackDurationMs,
    disableBlur,
    customAccentId,
    longAudioPositions,
    savedQueues,
    customSmartPlaylists,
    homeHiddenSections,
    lastBackupAtMs,
    backupReminderDays,
    libraryShowOnline,
    dataSaverEnabled,
    autoUpdateEnabled,
    lastUpdateCheckAtMs,
    dismissedAnnouncementIds,
    skippedUpdateVersion,
  };
}
