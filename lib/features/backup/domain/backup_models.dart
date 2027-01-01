import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// Thrown when an encrypted backup cannot be unlocked with the supplied password.
final class BackupDecryptionException implements Exception {
  const BackupDecryptionException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when a backup file is malformed or uses an unsupported format version.
final class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// File picked from or saved through Android Storage Access Framework.
@immutable
class BackupFileResult {
  const BackupFileResult({
    required this.name,
    required this.content,
  });

  final String name;
  final String content;
}

/// Platform contract for saving and picking local backup files.
abstract interface class BackupFileBridge {
  Future<String?> saveBackupFile({
    required String fileName,
    required String content,
  });

  Future<BackupFileResult?> pickBackupFile();
}

/// Selective sections toggled by the user when restoring a backup file.
@immutable
class BackupRestoreSelection {
  const BackupRestoreSelection({
    this.playlists = true,
    this.lyrics = true,
    this.stats = true,
    this.excludedFolders = true,
    this.trackMeta = true,
    this.annotations = true,
    this.preferences = true,
  });

  final bool playlists;
  final bool lyrics;
  final bool stats;
  final bool excludedFolders;
  final bool trackMeta;
  final bool annotations;
  final bool preferences;

  bool get anySelected =>
      playlists ||
      lyrics ||
      stats ||
      excludedFolders ||
      trackMeta ||
      annotations ||
      preferences;

  BackupRestoreSelection copyWith({
    bool? playlists,
    bool? lyrics,
    bool? stats,
    bool? excludedFolders,
    bool? trackMeta,
    bool? annotations,
    bool? preferences,
  }) {
    return BackupRestoreSelection(
      playlists: playlists ?? this.playlists,
      lyrics: lyrics ?? this.lyrics,
      stats: stats ?? this.stats,
      excludedFolders: excludedFolders ?? this.excludedFolders,
      trackMeta: trackMeta ?? this.trackMeta,
      annotations: annotations ?? this.annotations,
      preferences: preferences ?? this.preferences,
    );
  }
}

/// Summary counts returned after exporting or restoring a backup.
@immutable
class BackupSummary {
  const BackupSummary({
    required this.encrypted,
    required this.playlistCount,
    required this.lyricsCount,
    required this.eventCount,
    required this.excludedFolderCount,
    required this.preferenceCount,
    this.annotationCount = 0,
    this.fileName,
  });

  final bool encrypted;
  final int playlistCount;
  final int lyricsCount;
  final int eventCount;
  final int excludedFolderCount;
  final int preferenceCount;
  final int annotationCount;
  final String? fileName;
}

/// Portable, secret-free snapshot of user-owned Vynl data.
@immutable
class VynlBackupPayload {
  const VynlBackupPayload({
    required this.createdAtIso,
    required this.preferences,
    required this.excludedFolders,
    required this.playlistFolders,
    required this.playlists,
    required this.playlistEntries,
    required this.lyrics,
    required this.listeningHistory,
    required this.listeningEvents,
    required this.trackUserMetadata,
    this.trackAnnotations = const <Map<String, Object?>>[],
    this.formatVersion = currentFormatVersion,
  });

  static const int currentFormatVersion = 1;

  final int formatVersion;
  final String createdAtIso;
  final Map<String, Object?> preferences;
  final List<Map<String, Object?>> excludedFolders;
  final List<Map<String, Object?>> playlistFolders;
  final List<Map<String, Object?>> playlists;
  final List<Map<String, Object?>> playlistEntries;
  final List<Map<String, Object?>> lyrics;
  final List<Map<String, Object?>> listeningHistory;
  final List<Map<String, Object?>> listeningEvents;
  final List<Map<String, Object?>> trackUserMetadata;
  final List<Map<String, Object?>> trackAnnotations;

  String encodePretty() {
    return jsonEncode(<String, Object?>{
      'vynlBackup': formatVersion,
      'encrypted': false,
      'createdAt': createdAtIso,
      'preferences': preferences,
      'excludedFolders': excludedFolders,
      'playlistFolders': playlistFolders,
      'playlists': playlists,
      'playlistEntries': playlistEntries,
      'lyrics': lyrics,
      'listeningHistory': listeningHistory,
      'listeningEvents': listeningEvents,
      'trackUserMetadata': trackUserMetadata,
      'trackAnnotations': trackAnnotations,
    });
  }

  static VynlBackupPayload decode(String rawJson) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const BackupFormatException('File is not valid JSON.');
    }
    if (decoded is! Map<Object?, Object?>) {
      throw const BackupFormatException('Backup payload must be an object.');
    }
    final version = decoded['vynlBackup'];
    if (version is! int || version < 1 || version > currentFormatVersion) {
      throw const BackupFormatException(
        'Unsupported or unrecognized Vynl backup format.',
      );
    }
    if (decoded['encrypted'] == true) {
      throw const BackupFormatException(
        'Backup is encrypted. Enter the passphrase to unlock it.',
      );
    }

    Map<String, Object?> toStringMap(Object? raw) {
      if (raw is! Map<Object?, Object?>) {
        return <String, Object?>{};
      }
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }

    List<Map<String, Object?>> toRowList(Object? raw) {
      if (raw is! List<Object?>) {
        return const <Map<String, Object?>>[];
      }
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(toStringMap)
          .toList(growable: false);
    }

    return VynlBackupPayload(
      formatVersion: version,
      createdAtIso: (decoded['createdAt'] as String?) ?? '',
      preferences: toStringMap(decoded['preferences']),
      excludedFolders: toRowList(decoded['excludedFolders']),
      playlistFolders: toRowList(decoded['playlistFolders']),
      playlists: toRowList(decoded['playlists']),
      playlistEntries: toRowList(decoded['playlistEntries']),
      lyrics: toRowList(decoded['lyrics']),
      listeningHistory: toRowList(decoded['listeningHistory']),
      listeningEvents: toRowList(decoded['listeningEvents']),
      trackUserMetadata: toRowList(decoded['trackUserMetadata']),
      trackAnnotations: toRowList(decoded['trackAnnotations']),
    );
  }
}

/// Real authenticated backup encryption using AES-256-GCM + PBKDF2-HMAC-SHA256.
final class BackupCryptoService {
  BackupCryptoService({
    this.iterations = defaultIterations,
    Random? random,
  }) : _random = random ?? Random.secure();

  static const int defaultIterations = 120000;
  static const int _saltBytes = 16;
  static const int _nonceBytes = 12;

  final int iterations;
  final Random _random;
  final AesGcm _aesGcm = AesGcm.with256bits();

  /// Returns `true` when [rawContent] is an encrypted Vynl backup envelope.
  static bool isEncryptedEnvelope(String rawContent) {
    try {
      final decoded = jsonDecode(rawContent);
      return decoded is Map<Object?, Object?> &&
          decoded['vynlBackup'] is int &&
          decoded['encrypted'] == true;
    } on FormatException {
      return false;
    }
  }

  Future<String> encrypt({
    required String plainJson,
    required String passphrase,
  }) async {
    if (passphrase.isEmpty) {
      throw const BackupDecryptionException('Passphrase cannot be empty.');
    }
    final salt = _randomBytes(_saltBytes);
    final nonce = _randomBytes(_nonceBytes);
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final secretKey = await kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plainJson),
      secretKey: secretKey,
      nonce: nonce,
    );
    return jsonEncode(<String, Object?>{
      'vynlBackup': VynlBackupPayload.currentFormatVersion,
      'encrypted': true,
      'cipher': 'AES-256-GCM',
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': iterations,
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'ciphertext': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    });
  }

  Future<String> decrypt({
    required String envelopeJson,
    required String passphrase,
  }) async {
    if (passphrase.isEmpty) {
      throw const BackupDecryptionException('Enter your backup passphrase.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(envelopeJson);
    } on FormatException {
      throw const BackupFormatException('Encrypted backup is corrupted.');
    }
    if (decoded is! Map<Object?, Object?> ||
        decoded['encrypted'] != true ||
        decoded['cipher'] != 'AES-256-GCM' ||
        decoded['kdf'] != 'PBKDF2-HMAC-SHA256') {
      throw const BackupFormatException('Unsupported encrypted backup format.');
    }
    final rawIterations = decoded['iterations'];
    final saltB64 = decoded['salt'];
    final nonceB64 = decoded['nonce'];
    final cipherB64 = decoded['ciphertext'];
    final macB64 = decoded['mac'];
    if (rawIterations is! int ||
        rawIterations < 1000 ||
        saltB64 is! String ||
        nonceB64 is! String ||
        cipherB64 is! String ||
        macB64 is! String) {
      throw const BackupFormatException('Encrypted backup metadata missing.');
    }

    final List<int> salt;
    final List<int> nonce;
    final List<int> cipherText;
    final List<int> macBytes;
    try {
      salt = base64Decode(saltB64);
      nonce = base64Decode(nonceB64);
      cipherText = base64Decode(cipherB64);
      macBytes = base64Decode(macB64);
    } on FormatException {
      throw const BackupFormatException('Encrypted backup encoding invalid.');
    }

    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: rawIterations,
      bits: 256,
    );
    final secretKey = await kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    try {
      final clearBytes = await _aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: secretKey,
      );
      return utf8.decode(clearBytes);
    } on SecretBoxAuthenticationError {
      throw const BackupDecryptionException(
        'Incorrect passphrase or tampered backup file.',
      );
    } on FormatException {
      throw const BackupDecryptionException('Decrypted backup is invalid.');
    }
  }

  List<int> _randomBytes(int length) {
    return List<int>.generate(length, (_) => _random.nextInt(256));
  }
}
