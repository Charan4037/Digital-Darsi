import 'package:flutter/services.dart';

/// A file written to the public Downloads folder via raw `dart:io` APIs
/// lands on disk correctly, but Android's MediaStore index doesn't know it
/// exists until the next full media scan — which is why it stays invisible
/// in the system Downloads app / Files app despite being right there on
/// disk. Call [scanFile] right after writing to index it immediately.
class MediaScanner {
  static const _channel = MethodChannel(
    'com.digitaldarsi.digital_darsi_app/media_scanner',
  );

  static Future<void> scanFile(String path) async {
    try {
      await _channel.invokeMethod('scanFile', {'path': path});
    } catch (_) {
      // Best-effort — the file itself is already saved either way.
    }
  }

  /// Writes [bytes] directly into the public Downloads folder via
  /// MediaStore — the scoped-storage-compliant way to do this, needing no
  /// storage permission (unlike MANAGE_EXTERNAL_STORAGE, which is what this
  /// replaced). Only works on Android 10+ (API 29+); returns null below
  /// that or on any failure, so the caller can fall back to app-private
  /// storage + a share sheet.
  static Future<String?> saveToDownloads({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/pdf',
  }) async {
    try {
      return await _channel.invokeMethod<String>('saveToDownloads', {
        'fileName': fileName,
        'mimeType': mimeType,
        'bytes': bytes,
      });
    } catch (_) {
      return null;
    }
  }
}
