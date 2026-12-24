import 'package:flutter/services.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';

/// [LrcFilePicker] backed by Android `ACTION_OPEN_DOCUMENT` via `LocalAudioBridge`.
final class AndroidLrcFilePicker implements LrcFilePicker {
  const AndroidLrcFilePicker([
    this._channel = const MethodChannel('com.vyxorix.vynl/local_audio'),
  ]);

  final MethodChannel _channel;

  @override
  Future<PickedLrcFile?> pickLrcFile() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'pickLrcFile',
      );
      if (raw == null) {
        return null;
      }
      final content = raw['content'] as String?;
      if (content == null || content.trim().isEmpty) {
        return null;
      }
      final name = (raw['name'] as String?)?.trim();
      return PickedLrcFile(
        name: name != null && name.isNotEmpty ? name : 'imported.lrc',
        content: content,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
