import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/localization/vynl_localizations.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/backup/data/android_backup_file_bridge.dart';
import 'package:vynl/features/backup/data/backup_repository.dart';
import 'package:vynl/features/backup/domain/backup_models.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/effects/application/audio_effects_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/lyrics/application/lyrics_controller.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';
import 'package:vynl/features/stats/application/stats_controller.dart';

final backupFileBridgeProvider = Provider<BackupFileBridge>((ref) {
  return const AndroidBackupFileBridge();
});

final backupCryptoProvider = Provider<BackupCryptoService>((ref) {
  return BackupCryptoService();
});

final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepository(
    database: ref.watch(libraryDatabaseProvider),
    store: ref.watch(localKeyValueStoreProvider),
  );
});

final backupControllerProvider =
    NotifierProvider<BackupController, BackupState>(BackupController.new);

/// Immutable view state for local backup/restore actions.
@immutable
class BackupState {
  const BackupState({
    this.isBusy = false,
    this.lastMessage,
    this.lastError,
    this.lastBackupAtMs,
    this.reminderDays = 0,
  });

  final bool isBusy;
  final String? lastMessage;
  final String? lastError;
  final int? lastBackupAtMs;
  final int reminderDays;

  bool get isBackupOverdue {
    if (reminderDays <= 0) {
      return false;
    }
    if (lastBackupAtMs == null || lastBackupAtMs! <= 0) {
      return true;
    }
    final ageMs = DateTime.now().millisecondsSinceEpoch - lastBackupAtMs!;
    return ageMs >= reminderDays * Duration.millisecondsPerDay;
  }

  static const Object _unset = Object();

  BackupState copyWith({
    bool? isBusy,
    Object? lastMessage = _unset,
    Object? lastError = _unset,
    Object? lastBackupAtMs = _unset,
    int? reminderDays,
  }) {
    return BackupState(
      isBusy: isBusy ?? this.isBusy,
      lastMessage: identical(lastMessage, _unset)
          ? this.lastMessage
          : lastMessage as String?,
      lastError:
          identical(lastError, _unset) ? this.lastError : lastError as String?,
      lastBackupAtMs: identical(lastBackupAtMs, _unset)
          ? this.lastBackupAtMs
          : lastBackupAtMs as int?,
      reminderDays: reminderDays ?? this.reminderDays,
    );
  }
}

/// Coordinates plain or AES-256-GCM encrypted local backup export & restore.
class BackupController extends Notifier<BackupState> {
  @override
  BackupState build() {
    final store = ref.watch(localKeyValueStoreProvider);
    return BackupState(
      lastBackupAtMs: store.getInt(StorageKeys.lastBackupAtMs),
      reminderDays: store.getInt(StorageKeys.backupReminderDays) ?? 0,
    );
  }

  Future<void> setReminderDays(int days) async {
    final safe = days.clamp(0, 365);
    await ref
        .read(localKeyValueStoreProvider)
        .setInt(StorageKeys.backupReminderDays, safe);
    if (ref.mounted) {
      state = state.copyWith(reminderDays: safe);
    }
  }

  Future<BackupSummary?> exportBackup({String? passphrase}) async {
    state = state.copyWith(isBusy: true, lastMessage: null, lastError: null);
    try {
      final repo = ref.read(backupRepositoryProvider);
      final payload = await repo.exportPayload();
      final plainJson = payload.encodePretty();
      final encrypted = passphrase != null && passphrase.isNotEmpty;
      final content = encrypted
          ? await ref.read(backupCryptoProvider).encrypt(
                plainJson: plainJson,
                passphrase: passphrase,
              )
          : plainJson;
      final stamp =
          DateTime.now().toIso8601String().split('T').first.replaceAll('-', '');
      final fileName = encrypted
          ? 'vynl-backup-$stamp.vynlbackup'
          : 'vynl-backup-$stamp.json';
      final savedName = await ref.read(backupFileBridgeProvider).saveBackupFile(
            fileName: fileName,
            content: content,
          );
      if (!ref.mounted) {
        return null;
      }
      if (savedName == null) {
        state = state.copyWith(isBusy: false, lastMessage: 'Export cancelled.');
        return null;
      }
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await ref
          .read(localKeyValueStoreProvider)
          .setInt(StorageKeys.lastBackupAtMs, nowMs);
      final summary = BackupSummary(
        encrypted: encrypted,
        playlistCount: payload.playlists.length,
        lyricsCount: payload.lyrics.length,
        eventCount: payload.listeningEvents.length,
        excludedFolderCount: payload.excludedFolders.length,
        preferenceCount: payload.preferences.length,
        annotationCount: payload.trackAnnotations.length,
        fileName: savedName,
      );
      state = state.copyWith(
        isBusy: false,
        lastBackupAtMs: nowMs,
        lastMessage:
            'Saved ${encrypted ? 'encrypted ' : ''}backup "$savedName" '
            '(${summary.playlistCount} playlists, '
            '${summary.eventCount} plays, ${summary.lyricsCount} lyrics).',
      );
      return summary;
    } on Object catch (error) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: error.toString());
      }
      return null;
    }
  }

  Future<BackupFileResult?> pickBackupFile() {
    return ref.read(backupFileBridgeProvider).pickBackupFile();
  }

  Future<VynlBackupPayload?> decodeBackupFile({
    required BackupFileResult file,
    String? passphrase,
  }) async {
    state = state.copyWith(isBusy: true, lastMessage: null, lastError: null);
    try {
      final isEncrypted = BackupCryptoService.isEncryptedEnvelope(file.content);
      final plainJson = isEncrypted
          ? await ref.read(backupCryptoProvider).decrypt(
                envelopeJson: file.content,
                passphrase: passphrase ?? '',
              )
          : file.content;
      final payload = VynlBackupPayload.decode(plainJson);
      if (ref.mounted) {
        state = state.copyWith(isBusy: false);
      }
      return payload;
    } on Object catch (error) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: error.toString());
      }
      return null;
    }
  }

  Future<BackupSummary?> restorePayload({
    required VynlBackupPayload payload,
    required bool encrypted,
    String? fileName,
    BackupRestoreSelection selection = const BackupRestoreSelection(),
  }) async {
    state = state.copyWith(isBusy: true, lastMessage: null, lastError: null);
    try {
      final summary = await ref.read(backupRepositoryProvider).restorePayload(
            payload,
            encrypted: encrypted,
            fileName: fileName,
            selection: selection,
          );
      if (!ref.mounted) {
        return null;
      }
      _invalidateRestoredProviders();
      await ref.read(playlistsControllerProvider.notifier).refresh();
      await ref.read(statsControllerProvider.notifier).refresh();
      if (!ref.mounted) {
        return null;
      }
      state = state.copyWith(
        isBusy: false,
        lastMessage: 'Restored ${summary.playlistCount} playlists, '
            '${summary.eventCount} plays, ${summary.lyricsCount} lyrics, '
            '${summary.annotationCount} ratings/notes, and '
            '${summary.preferenceCount} settings.',
      );
      return summary;
    } on Object catch (error) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: error.toString());
      }
      return null;
    }
  }

  Future<BackupSummary?> restoreFromContent({
    required BackupFileResult file,
    String? passphrase,
    BackupRestoreSelection selection = const BackupRestoreSelection(),
  }) async {
    final isEncrypted = BackupCryptoService.isEncryptedEnvelope(file.content);
    final payload = await decodeBackupFile(file: file, passphrase: passphrase);
    if (payload == null) {
      return null;
    }
    return restorePayload(
      payload: payload,
      encrypted: isEncrypted,
      fileName: file.name,
      selection: selection,
    );
  }

  void _invalidateRestoredProviders() {
    ref.invalidate(themeControllerProvider);
    ref.invalidate(localeControllerProvider);
    ref.invalidate(downloadsControllerProvider);
    ref.invalidate(sourceRegistryProvider);
    ref.invalidate(lyricsControllerProvider);
    ref.invalidate(audioEffectsControllerProvider);
    ref.invalidate(libraryControllerProvider);
  }
}
