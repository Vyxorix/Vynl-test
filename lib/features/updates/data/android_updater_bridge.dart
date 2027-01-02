import 'package:flutter/services.dart';

/// Platform boundary for scoped APK installation and safe HTTPS release links.
abstract interface class AppUpdaterBridge {
  Future<String?> getUpdatesDir();

  Future<bool> canRequestPackageInstalls();

  Future<void> openInstallPermissionSettings();

  Future<bool> installApk(String path);

  Future<bool> openUrl(String url);

  Future<void> clearUpdatesDir();
}

final class AndroidAppUpdaterBridge implements AppUpdaterBridge {
  const AndroidAppUpdaterBridge([
    this._channel = const MethodChannel('com.vyxorix.vynl/app_updater'),
  ]);

  final MethodChannel _channel;

  @override
  Future<String?> getUpdatesDir() async {
    try {
      return await _channel.invokeMethod<String>('getUpdatesDir');
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    try {
      return (await _channel.invokeMethod<bool>('canRequestPackageInstalls')) ??
          false;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> openInstallPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openInstallPermissionSettings');
    } on Object {
      // Best-effort settings jump.
    }
  }

  @override
  Future<bool> installApk(String path) async {
    try {
      return (await _channel.invokeMethod<bool>(
            'installApk',
            <String, Object?>{'path': path},
          )) ??
          false;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> openUrl(String url) async {
    try {
      return (await _channel.invokeMethod<bool>(
            'openUrl',
            <String, Object?>{'url': url},
          )) ??
          false;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> clearUpdatesDir() async {
    try {
      await _channel.invokeMethod<void>('clearUpdatesDir');
    } on Object {
      // Best-effort cache cleanup.
    }
  }
}
