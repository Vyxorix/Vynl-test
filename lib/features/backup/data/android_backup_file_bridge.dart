import 'package:flutter/services.dart';
import 'package:vynl/features/backup/domain/backup_models.dart';

/// Android SAF bridge reusing `com.vyxorix.vynl/local_audio`.
final class AndroidBackupFileBridge implements BackupFileBridge {
  const AndroidBackupFileBridge({
    MethodChannel channel = const MethodChannel('com.vyxorix.vynl/local_audio'),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<String?> saveBackupFile({
    required String fileName,
    required String content,
  }) {
    return _channel.invokeMethod<String>(
      'saveBackupFile',
      <String, Object?>{
        'fileName': fileName,
        'content': content,
      },
    );
  }

  @override
  Future<BackupFileResult?> pickBackupFile() async {
    final map = await _channel.invokeMapMethod<String, Object?>(
      'pickBackupFile',
    );
    if (map == null) {
      return null;
    }
    final content = map['content'];
    if (content is! String || content.isEmpty) {
      return null;
    }
    final name = (map['name'] as String?) ?? 'vynl_backup';
    return BackupFileResult(name: name, content: content);
  }
}
