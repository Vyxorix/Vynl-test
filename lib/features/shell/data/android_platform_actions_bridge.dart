import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/features/shell/domain/platform_action.dart';

final platformActionsBridgeProvider = Provider<PlatformActionsBridge>((ref) {
  return const AndroidPlatformActionsBridge();
});

/// MethodChannel / EventChannel bridge to `PlatformActionsBridge.kt`.
final class AndroidPlatformActionsBridge implements PlatformActionsBridge {
  const AndroidPlatformActionsBridge({
    MethodChannel methodChannel =
        const MethodChannel('com.vyxorix.vynl/platform_actions'),
    EventChannel eventChannel =
        const EventChannel('com.vyxorix.vynl/platform_actions_events'),
  })  : _methodChannel = methodChannel,
        _eventChannel = eventChannel;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  @override
  Future<String?> consumeInitialUri() async {
    try {
      return await _methodChannel.invokeMethod<String>('consumeInitialUri');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Stream<String> get uriStream {
    return _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is String && event.isNotEmpty)
        .cast<String>()
        .handleError((Object _) {});
  }

  @override
  Future<void> updateNowPlayingWidget({
    String? title,
    String? artist,
    required bool isPlaying,
  }) async {
    try {
      await _methodChannel.invokeMethod<void>(
        'updateNowPlayingWidget',
        <String, Object?>{
          'title': title,
          'artist': artist,
          'isPlaying': isPlaying,
        },
      );
    } on PlatformException {
      // Widget updates are strictly best-effort.
    } on MissingPluginException {
      // Ignore in widget tests and non-Android hosts.
    }
  }
}
