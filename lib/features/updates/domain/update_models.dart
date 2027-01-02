import 'package:flutter/foundation.dart';

/// Semantic version parser and comparator (`major.minor.patch[-pre]`).
@immutable
class SemVer implements Comparable<SemVer> {
  const SemVer(
    this.major,
    this.minor,
    this.patch, {
    this.preRelease = '',
  });

  final int major;
  final int minor;
  final int patch;
  final String preRelease;

  static SemVer? tryParse(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final withoutBuild = cleaned.split('+').first;
    final parts = withoutBuild.split('-');
    final core = parts.first.split('.');
    if (core.length < 2 || core.length > 3) {
      return null;
    }
    final major = int.tryParse(core[0]);
    final minor = int.tryParse(core[1]);
    final patch = core.length == 3 ? int.tryParse(core[2]) : 0;
    if (major == null || minor == null || patch == null) {
      return null;
    }
    final pre = parts.length > 1 ? parts.sublist(1).join('-') : '';
    return SemVer(major, minor, patch, preRelease: pre);
  }

  bool isNewerThan(SemVer other) => compareTo(other) > 0;

  @override
  int compareTo(SemVer other) {
    if (major != other.major) {
      return major.compareTo(other.major);
    }
    if (minor != other.minor) {
      return minor.compareTo(other.minor);
    }
    if (patch != other.patch) {
      return patch.compareTo(other.patch);
    }
    if (preRelease.isEmpty && other.preRelease.isNotEmpty) {
      return 1;
    }
    if (preRelease.isNotEmpty && other.preRelease.isEmpty) {
      return -1;
    }
    return preRelease.compareTo(other.preRelease);
  }

  @override
  String toString() => preRelease.isEmpty
      ? '$major.$minor.$patch'
      : '$major.$minor.$patch-$preRelease';
}

/// Verified GitHub Release metadata for an available Vynl update.
@immutable
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.tagName,
    required this.title,
    required this.releaseNotes,
    required this.htmlUrl,
    this.publishedAt,
    this.apkUrl,
    this.apkName,
    this.apkSizeBytes = 0,
    this.sha256AssetUrl,
    this.expectedSha256,
  });

  final String version;
  final String tagName;
  final String title;
  final String releaseNotes;
  final String htmlUrl;
  final DateTime? publishedAt;
  final String? apkUrl;
  final String? apkName;
  final int apkSizeBytes;
  final String? sha256AssetUrl;
  final String? expectedSha256;

  static AppUpdateInfo? fromGitHubReleaseJson(Map<Object?, Object?> json) {
    final tag = (json['tag_name'] as String?)?.trim() ?? '';
    if (tag.isEmpty) {
      return null;
    }
    final parsed = SemVer.tryParse(tag);
    final version =
        parsed?.toString() ?? tag.replaceFirst(RegExp(r'^[vV]'), '');
    final name = (json['name'] as String?)?.trim();
    final body = (json['body'] as String?)?.trim() ?? '';
    final htmlUrl = (json['html_url'] as String?)?.trim() ?? '';
    if (htmlUrl.isEmpty || !htmlUrl.startsWith('https://')) {
      return null;
    }
    final publishedRaw = json['published_at'] as String?;
    final publishedAt =
        publishedRaw != null ? DateTime.tryParse(publishedRaw) : null;

    String? apkUrl;
    String? apkName;
    int apkSize = 0;
    String? shaUrl;
    final rawAssets = json['assets'];
    if (rawAssets is List<Object?>) {
      for (final item in rawAssets) {
        if (item is! Map<Object?, Object?>) continue;
        final assetName = (item['name'] as String?)?.trim() ?? '';
        final downloadUrl =
            (item['browser_download_url'] as String?)?.trim() ?? '';
        if (!downloadUrl.startsWith('https://')) continue;
        if (assetName.toLowerCase().endsWith('.apk') && apkUrl == null) {
          apkUrl = downloadUrl;
          apkName = assetName;
          apkSize = (item['size'] as num?)?.toInt() ?? 0;
        } else if (assetName.toLowerCase().endsWith('.sha256') &&
            shaUrl == null) {
          shaUrl = downloadUrl;
        }
      }
    }

    final shaMatch = RegExp(r'\b([0-9a-fA-F]{64})\b').firstMatch(body);
    return AppUpdateInfo(
      version: version,
      tagName: tag,
      title: (name != null && name.isNotEmpty) ? name : 'Vynl $version',
      releaseNotes: body,
      htmlUrl: htmlUrl,
      publishedAt: publishedAt,
      apkUrl: apkUrl,
      apkName: apkName,
      apkSizeBytes: apkSize,
      sha256AssetUrl: shaUrl,
      expectedSha256: shaMatch?.group(1)?.toLowerCase(),
    );
  }
}

/// Severity level for an in-app announcement notice.
enum AnnouncementSeverity {
  info,
  notice,
  important;

  static AnnouncementSeverity fromString(String? raw) => switch (raw) {
        'important' || 'warning' => AnnouncementSeverity.important,
        'notice' => AnnouncementSeverity.notice,
        _ => AnnouncementSeverity.info,
      };
}

/// Dismissible announcement fetched from `announcements.json` on GitHub.
@immutable
class AppAnnouncement {
  const AppAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    this.severity = AnnouncementSeverity.info,
    this.actionLabel,
    this.actionUrl,
    this.minVersion,
    this.maxVersion,
    this.expiresAt,
  });

  final String id;
  final String title;
  final String body;
  final AnnouncementSeverity severity;
  final String? actionLabel;
  final String? actionUrl;
  final String? minVersion;
  final String? maxVersion;
  final DateTime? expiresAt;

  bool appliesToVersion(String currentVersion, DateTime now) {
    if (expiresAt != null && !now.isBefore(expiresAt!)) {
      return false;
    }
    final current = SemVer.tryParse(currentVersion);
    if (current == null) {
      return true;
    }
    if (minVersion != null && minVersion!.isNotEmpty) {
      final min = SemVer.tryParse(minVersion!);
      if (min != null && current.compareTo(min) < 0) {
        return false;
      }
    }
    if (maxVersion != null && maxVersion!.isNotEmpty) {
      final max = SemVer.tryParse(maxVersion!);
      if (max != null && current.compareTo(max) > 0) {
        return false;
      }
    }
    return true;
  }

  static AppAnnouncement? fromJson(Map<Object?, Object?> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final title = (json['title'] as String?)?.trim() ?? '';
    final body = (json['body'] as String?)?.trim() ?? '';
    if (id.isEmpty || title.isEmpty || body.isEmpty) {
      return null;
    }
    final rawUrl = (json['actionUrl'] as String?)?.trim();
    final safeUrl =
        (rawUrl != null && rawUrl.startsWith('https://')) ? rawUrl : null;
    final rawExpires = json['expiresAt'] as String?;
    return AppAnnouncement(
      id: id,
      title: title,
      body: body,
      severity: AnnouncementSeverity.fromString(json['severity'] as String?),
      actionLabel: (json['actionLabel'] as String?)?.trim(),
      actionUrl: safeUrl,
      minVersion: (json['minVersion'] as String?)?.trim(),
      maxVersion: (json['maxVersion'] as String?)?.trim(),
      expiresAt: rawExpires != null ? DateTime.tryParse(rawExpires) : null,
    );
  }
}

enum AppUpdateStatus {
  idle,
  checking,
  upToDate,
  updateAvailable,
  downloading,
  readyToInstall,
  error,
}

@immutable
class AppUpdateState {
  const AppUpdateState({
    this.status = AppUpdateStatus.idle,
    this.autoCheckEnabled = true,
    this.latestUpdate,
    this.activeAnnouncement,
    this.downloadProgress = 0.0,
    this.downloadedApkPath,
    this.verifiedSha256 = false,
    this.needsInstallPermission = false,
    this.lastCheckedAtMs = 0,
    this.errorMessage,
  });

  final AppUpdateStatus status;
  final bool autoCheckEnabled;
  final AppUpdateInfo? latestUpdate;
  final AppAnnouncement? activeAnnouncement;
  final double downloadProgress;
  final String? downloadedApkPath;
  final bool verifiedSha256;
  final bool needsInstallPermission;
  final int lastCheckedAtMs;
  final String? errorMessage;

  static const Object _unset = Object();

  AppUpdateState copyWith({
    AppUpdateStatus? status,
    bool? autoCheckEnabled,
    Object? latestUpdate = _unset,
    Object? activeAnnouncement = _unset,
    double? downloadProgress,
    Object? downloadedApkPath = _unset,
    bool? verifiedSha256,
    bool? needsInstallPermission,
    int? lastCheckedAtMs,
    Object? errorMessage = _unset,
  }) {
    return AppUpdateState(
      status: status ?? this.status,
      autoCheckEnabled: autoCheckEnabled ?? this.autoCheckEnabled,
      latestUpdate: identical(latestUpdate, _unset)
          ? this.latestUpdate
          : latestUpdate as AppUpdateInfo?,
      activeAnnouncement: identical(activeAnnouncement, _unset)
          ? this.activeAnnouncement
          : activeAnnouncement as AppAnnouncement?,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      downloadedApkPath: identical(downloadedApkPath, _unset)
          ? this.downloadedApkPath
          : downloadedApkPath as String?,
      verifiedSha256: verifiedSha256 ?? this.verifiedSha256,
      needsInstallPermission:
          needsInstallPermission ?? this.needsInstallPermission,
      lastCheckedAtMs: lastCheckedAtMs ?? this.lastCheckedAtMs,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}
