import 'dart:io';

import 'package:path/path.dart' as p;

/// Result of verifying and promoting a partial `.part` download file.
final class IntegrityVerificationResult {
  const IntegrityVerificationResult({
    required this.ok,
    this.actualSha256,
    this.actualBytes = 0,
    this.errorMessage,
  });

  final bool ok;
  final String? actualSha256;
  final int actualBytes;
  final String? errorMessage;
}

/// Validates file paths, byte sizes, and SHA-256 digests for managed downloads.
final class DownloadIntegrityService {
  const DownloadIntegrityService();

  /// Returns `true` only when [filePath] resolves strictly inside one of
  /// [allowedRoots], preventing accidental deletion of user-owned music.
  bool isStrictlyWithinRoots(
    String filePath,
    Iterable<String> allowedRoots,
  ) {
    if (filePath.trim().isEmpty) {
      return false;
    }
    final normalizedTarget = p.normalize(p.absolute(filePath));
    for (final rawRoot in allowedRoots) {
      if (rawRoot.trim().isEmpty) {
        continue;
      }
      final normalizedRoot = p.normalize(p.absolute(rawRoot));
      if (normalizedTarget != normalizedRoot &&
          p.isWithin(normalizedRoot, normalizedTarget)) {
        return true;
      }
    }
    return false;
  }

  /// Sanitizes a track/source identifier into a safe single file name segment.
  String buildSafeFileName({
    required String sourceId,
    required String trackId,
    required String extension,
  }) {
    final safeSource = sourceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final safeTrack = trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final cleanedExt =
        extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
    final ext = cleanedExt.isEmpty ? 'audio' : cleanedExt;
    final stem = '${safeSource}_$safeTrack';
    final capped = stem.length > 96 ? stem.substring(0, 96) : stem;
    return '$capped.$ext';
  }

  /// Verifies [tempPath] exists, is non-empty, matches optional byte count and
  /// SHA-256 digest, then atomically promotes it to [destinationPath].
  /// Removes corrupt `.part` files on verification failure.
  Future<IntegrityVerificationResult> verifyAndPromote({
    required String tempPath,
    required String destinationPath,
    required Iterable<String> allowedRoots,
    required Future<String?> Function(String path) computeSha256,
    int? expectedBytes,
    String? expectedSha256,
  }) async {
    if (!isStrictlyWithinRoots(tempPath, allowedRoots) ||
        !isStrictlyWithinRoots(destinationPath, allowedRoots)) {
      return const IntegrityVerificationResult(
        ok: false,
        errorMessage: 'Download path is outside app-managed storage.',
      );
    }

    final tempFile = File(tempPath);
    if (!await tempFile.exists()) {
      return const IntegrityVerificationResult(
        ok: false,
        errorMessage: 'Downloaded file is missing.',
      );
    }

    final actualBytes = await tempFile.length();
    if (actualBytes <= 0) {
      await _deleteSafely(tempFile);
      return const IntegrityVerificationResult(
        ok: false,
        errorMessage: 'Downloaded file is empty.',
      );
    }

    if (expectedBytes != null &&
        expectedBytes > 0 &&
        actualBytes != expectedBytes) {
      await _deleteSafely(tempFile);
      return IntegrityVerificationResult(
        ok: false,
        actualBytes: actualBytes,
        errorMessage: 'Downloaded file size did not match expected size.',
      );
    }

    final normalizedExpectedHash = expectedSha256?.trim().toLowerCase();
    String? actualHash;
    if (normalizedExpectedHash != null && normalizedExpectedHash.isNotEmpty) {
      actualHash = (await computeSha256(tempPath))?.trim().toLowerCase();
      if (actualHash == null || actualHash != normalizedExpectedHash) {
        await _deleteSafely(tempFile);
        return IntegrityVerificationResult(
          ok: false,
          actualBytes: actualBytes,
          actualSha256: actualHash,
          errorMessage: 'File integrity check failed.',
        );
      }
    }

    final destFile = File(destinationPath);
    await destFile.parent.create(recursive: true);
    if (await destFile.exists()) {
      await destFile.delete();
    }
    try {
      await tempFile.rename(destinationPath);
    } on FileSystemException {
      await tempFile.copy(destinationPath);
      await _deleteSafely(tempFile);
    }

    return IntegrityVerificationResult(
      ok: true,
      actualBytes: actualBytes,
      actualSha256: actualHash,
    );
  }

  Future<void> _deleteSafely(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      // Ignore cleanup errors for already-removed temporary files.
    }
  }
}
