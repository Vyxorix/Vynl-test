import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/updates/data/android_updater_bridge.dart';
import 'package:vynl/features/updates/data/update_client.dart';
import 'package:vynl/features/updates/domain/update_models.dart';

final appUpdaterBridgeProvider = Provider<AppUpdaterBridge>((ref) {
  return const AndroidAppUpdaterBridge();
});

final updateClientProvider = Provider<UpdateClient>((ref) {
  return UpdateClient();
});

final updateControllerProvider =
    NotifierProvider<UpdateController, AppUpdateState>(
  UpdateController.new,
);

/// Manages opt-out GitHub Release update checks, SHA-256 verified APK
/// downloads, and dismissible `announcements.json` notices.
class UpdateController extends Notifier<AppUpdateState> {
  static const Duration _autoCheckInterval = Duration(hours: 12);
  bool _checkInFlight = false;

  @override
  AppUpdateState build() {
    final store = ref.watch(localKeyValueStoreProvider);
    final autoCheck = store.getBool(StorageKeys.autoUpdateEnabled) ?? true;
    final lastChecked = store.getInt(StorageKeys.lastUpdateCheckAtMs) ?? 0;
    return AppUpdateState(
      autoCheckEnabled: autoCheck,
      lastCheckedAtMs: lastChecked,
    );
  }

  /// Silent once-per-12h check deferred after first frame; respects Offline
  /// mode, network state, and the user's auto-check toggle.
  Future<void> checkOnStartupIfDue() async {
    if (!state.autoCheckEnabled) {
      return;
    }
    final downloads = ref.read(downloadsControllerProvider);
    if (downloads.offlineMode || !downloads.hasNetwork) {
      return;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (state.lastCheckedAtMs > 0 &&
        (nowMs - state.lastCheckedAtMs) < _autoCheckInterval.inMilliseconds) {
      return;
    }
    await checkNow(manual: false);
  }

  Future<void> setAutoCheckEnabled(bool enabled) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setBool(StorageKeys.autoUpdateEnabled, enabled);
    if (ref.mounted) {
      state = state.copyWith(autoCheckEnabled: enabled);
    }
  }

  Future<void> checkNow({bool manual = true}) async {
    if (_checkInFlight) {
      return;
    }
    final downloads = ref.read(downloadsControllerProvider);
    if (downloads.offlineMode) {
      if (manual && ref.mounted) {
        state = state.copyWith(
          status: AppUpdateStatus.error,
          errorMessage: 'Turn off Offline mode to check for updates.',
        );
      }
      return;
    }
    _checkInFlight = true;
    if (manual && ref.mounted) {
      state = state.copyWith(
        status: AppUpdateStatus.checking,
        errorMessage: null,
      );
    }
    try {
      final client = ref.read(updateClientProvider);
      final store = ref.read(localKeyValueStoreProvider);
      final now = DateTime.now();

      AppUpdateInfo? release;
      Object? releaseError;
      final releaseTask = client
          .fetchLatestRelease(bypassCache: manual)
          .then<AppUpdateInfo?>((value) => value)
          .catchError((Object err) {
        releaseError = err;
        VynlLocalLog.record('updates', 'Release check failed: $err');
        return null;
      });

      var announcementsSucceeded = false;
      var announcements = const <AppAnnouncement>[];
      final announcementsTask = client
          .fetchAnnouncements(bypassCache: manual)
          .then<List<AppAnnouncement>>((value) {
        announcementsSucceeded = true;
        return value;
      }).catchError((Object err) {
        VynlLocalLog.record('updates', 'Notice check failed: $err');
        return const <AppAnnouncement>[];
      });

      release = await releaseTask;
      announcements = await announcementsTask;
      await store.setInt(
        StorageKeys.lastUpdateCheckAtMs,
        now.millisecondsSinceEpoch,
      );

      if (!ref.mounted) {
        return;
      }

      AppAnnouncement? activeNotice = state.activeAnnouncement;
      if (announcementsSucceeded) {
        final dismissed = _readDismissedIds();
        activeNotice = null;
        for (final item in announcements) {
          if (!dismissed.contains(item.id) &&
              item.appliesToVersion(AppInfo.version, now)) {
            activeNotice = item;
            break;
          }
        }
      }

      if (releaseError != null) {
        if (manual) {
          state = state.copyWith(
            status: AppUpdateStatus.error,
            activeAnnouncement: activeNotice,
            lastCheckedAtMs: now.millisecondsSinceEpoch,
            errorMessage: 'Could not reach GitHub right now. Try again later.',
          );
        } else {
          state = state.copyWith(
            activeAnnouncement: activeNotice,
            lastCheckedAtMs: now.millisecondsSinceEpoch,
          );
        }
        return;
      }

      final currentSemVer =
          SemVer.tryParse(AppInfo.version) ?? const SemVer(1, 0, 0);
      final remoteSemVer =
          release != null ? SemVer.tryParse(release.version) : null;
      final skipped = store.getString(StorageKeys.skippedUpdateVersion);
      final hasUpdate = release != null &&
          remoteSemVer != null &&
          remoteSemVer.isNewerThan(currentSemVer) &&
          (manual || skipped != release.version);

      state = state.copyWith(
        status: hasUpdate
            ? AppUpdateStatus.updateAvailable
            : (manual ? AppUpdateStatus.upToDate : AppUpdateStatus.idle),
        latestUpdate: hasUpdate ? release : (manual ? null : release),
        activeAnnouncement: activeNotice,
        lastCheckedAtMs: now.millisecondsSinceEpoch,
        errorMessage: null,
      );
    } finally {
      _checkInFlight = false;
    }
  }

  Future<void> dismissAnnouncement(String id) async {
    final ids = _readDismissedIds()..add(id);
    await ref.read(localKeyValueStoreProvider).setString(
          StorageKeys.dismissedAnnouncementIds,
          jsonEncode(ids.toList()),
        );
    if (ref.mounted && state.activeAnnouncement?.id == id) {
      state = state.copyWith(activeAnnouncement: null);
    }
  }

  Future<void> skipLatestVersion() async {
    final version = state.latestUpdate?.version;
    if (version == null || version.isEmpty) {
      return;
    }
    await ref
        .read(localKeyValueStoreProvider)
        .setString(StorageKeys.skippedUpdateVersion, version);
    if (ref.mounted) {
      state = state.copyWith(status: AppUpdateStatus.idle);
    }
  }

  Future<void> downloadAndInstallUpdate() async {
    final update = state.latestUpdate;
    if (update == null || state.status == AppUpdateStatus.downloading) {
      return;
    }
    final bridge = ref.read(appUpdaterBridgeProvider);
    final apkUrl = update.apkUrl;
    if (apkUrl == null || apkUrl.isEmpty) {
      await bridge.openUrl(update.htmlUrl);
      return;
    }
    state = state.copyWith(
      status: AppUpdateStatus.downloading,
      downloadProgress: 0.0,
      errorMessage: null,
      needsInstallPermission: false,
    );
    try {
      final client = ref.read(updateClientProvider);
      var expectedSha = update.expectedSha256;
      if ((expectedSha == null || expectedSha.isEmpty) &&
          update.sha256AssetUrl != null) {
        expectedSha = await client.fetchExpectedSha256(update.sha256AssetUrl!);
      }
      final updatesDir = await bridge.getUpdatesDir();
      if (updatesDir == null || updatesDir.isEmpty) {
        throw StateError('Unable to access temporary update storage.');
      }
      final fileName = (update.apkName != null &&
              update.apkName!.toLowerCase().endsWith('.apk'))
          ? p.basename(update.apkName!)
          : 'vynl-v${update.version}.apk';
      final destPath = p.join(updatesDir, fileName);
      final downloaded = await client.downloadAndHashApk(
        apkUrl: apkUrl,
        destinationPath: destPath,
        expectedSha256: expectedSha,
        expectedBytes: update.apkSizeBytes,
        onProgress: (progress) {
          if (ref.mounted && state.status == AppUpdateStatus.downloading) {
            state = state.copyWith(downloadProgress: progress);
          }
        },
      );
      if (!ref.mounted) {
        return;
      }
      final canInstall = await bridge.canRequestPackageInstalls();
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        status: AppUpdateStatus.readyToInstall,
        downloadProgress: 1.0,
        downloadedApkPath: downloaded.path,
        verifiedSha256: expectedSha != null && expectedSha.isNotEmpty,
        needsInstallPermission: !canInstall,
      );
      if (canInstall) {
        final launched = await bridge.installApk(downloaded.path);
        if (!launched && ref.mounted) {
          state = state.copyWith(
            status: AppUpdateStatus.error,
            errorMessage: 'Could not open Android installer.',
          );
        }
      }
    } on Object catch (error) {
      VynlLocalLog.record('updates', 'Update download failed: $error');
      if (ref.mounted) {
        state = state.copyWith(
          status: AppUpdateStatus.error,
          errorMessage: error is FormatException
              ? error.message
              : 'Could not download this update right now.',
        );
      }
    }
  }

  Future<void> triggerPendingInstall() async {
    final path = state.downloadedApkPath;
    if (path == null || path.isEmpty) {
      return;
    }
    final bridge = ref.read(appUpdaterBridgeProvider);
    final allowed = await bridge.canRequestPackageInstalls();
    if (!allowed) {
      await bridge.openInstallPermissionSettings();
      if (ref.mounted) {
        state = state.copyWith(needsInstallPermission: true);
      }
      return;
    }
    if (ref.mounted) {
      state = state.copyWith(needsInstallPermission: false);
    }
    await bridge.installApk(path);
  }

  Future<void> openReleasePage() async {
    final url = state.latestUpdate?.htmlUrl ?? AppInfo.repositoryUrl;
    await ref.read(appUpdaterBridgeProvider).openUrl(url);
  }

  Future<void> openAnnouncementLink(String url) async {
    await ref.read(appUpdaterBridgeProvider).openUrl(url);
  }

  Set<String> _readDismissedIds() {
    final raw = ref
        .read(localKeyValueStoreProvider)
        .getString(StorageKeys.dismissedAnnouncementIds);
    if (raw == null || raw.isEmpty) {
      return <String>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toSet();
      }
    } on FormatException {
      return <String>{};
    }
    return <String>{};
  }
}
