package com.digitaldarsi.digital_darsi_app

import android.content.ContentValues
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // Files written via raw dart:io File APIs land on disk fine but stay
    // invisible to MediaStore-backed apps (system Downloads, Files) until
    // the next full media scan — which can be hours away or need a reboot.
    // This channel lets Dart trigger an immediate scan right after writing.
    private val mediaScannerChannel = "com.digitaldarsi.digital_darsi_app/media_scanner"

    // Play Console "edge-to-edge may not display for all users" — apps
    // targeting SDK 35+ render edge-to-edge by default on Android 15+, so
    // this is now a no-op almost everywhere; the explicit call keeps the
    // window flags consistent on the handful of OEM builds still expecting
    // it opt-in. WindowCompat (androidx.core, already on the classpath —
    // see IconCompat usage elsewhere in this APK) rather than
    // androidx.activity's enableEdgeToEdge(), which pulls in a second,
    // conflicting copy of ComponentActivity alongside Flutter's own
    // embedding and fails to compile ("receiver type mismatch").
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaScannerChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scanFile" -> {
                        val path = call.argument<String>("path")
                        if (path != null) {
                            MediaScannerConnection.scanFile(applicationContext, arrayOf(path), null, null)
                            result.success(true)
                        } else {
                            result.error("INVALID_ARGUMENT", "path is required", null)
                        }
                    }
                    "saveToDownloads" -> {
                        val fileName = call.argument<String>("fileName")
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        val bytes = call.argument<ByteArray>("bytes")
                        if (fileName == null || bytes == null) {
                            result.error("INVALID_ARGUMENT", "fileName and bytes are required", null)
                            return@setMethodCallHandler
                        }
                        // MediaStore's Downloads collection needs no storage permission from
                        // API 29 (Android 10) on — that's the scoped-storage-compliant way to
                        // write into the public Downloads folder. Below API 29 there is no
                        // Downloads collection, so the caller falls back to app-private
                        // storage + a share sheet instead (also needs no permission).
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            try {
                                val resolver = applicationContext.contentResolver
                                val values = ContentValues().apply {
                                    put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                                    put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                                    put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                                }
                                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                                if (uri != null) {
                                    resolver.openOutputStream(uri)?.use { it.write(bytes) }
                                    result.success(uri.toString())
                                } else {
                                    result.success(null)
                                }
                            } catch (e: Exception) {
                                result.error("SAVE_FAILED", e.message, null)
                            }
                        } else {
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
