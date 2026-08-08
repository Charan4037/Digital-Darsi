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
}
