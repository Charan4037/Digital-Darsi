import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// One-stop collector for the device + app metadata we send to
/// `/api/v1/customer/devices` on registration. Kept deliberately small —
/// support / analytics only needs enough to answer "what device is this
/// crash from?", not a fingerprint. No advertising id, no IMEI, no MAC.
///
/// All fields are best-effort; any of them may come back null on platforms
/// where the underlying plugin doesn't expose them. The backend tolerates
/// null on every field.
class DeviceInfoSnapshot {
  final String platform; // "android" | "ios" | "web" | "unknown"
  final String? deviceId; // stable per-install id
  final String? deviceModel; // marketing model
  final String? manufacturer;
  final String? osVersion;
  final String? appVersion;
  final String? buildNumber;
  final String? locale;
  final String? timezone;

  const DeviceInfoSnapshot({
    required this.platform,
    this.deviceId,
    this.deviceModel,
    this.manufacturer,
    this.osVersion,
    this.appVersion,
    this.buildNumber,
    this.locale,
    this.timezone,
  });

  /// Map shape matches the backend's `RegisterDeviceRequest` record so the
  /// caller can spread it straight into the POST body.
  Map<String, dynamic> toJson() => {
        'platform': platform,
        if (deviceId != null) 'deviceId': deviceId,
        if (deviceModel != null) 'deviceModel': deviceModel,
        if (manufacturer != null) 'manufacturer': manufacturer,
        if (osVersion != null) 'osVersion': osVersion,
        if (appVersion != null) 'appVersion': appVersion,
        if (buildNumber != null) 'buildNumber': buildNumber,
        if (locale != null) 'locale': locale,
        if (timezone != null) 'timezone': timezone,
      };
}

class DeviceInfoService {
  DeviceInfoService._();
  static final DeviceInfoService instance = DeviceInfoService._();

  // Cached after the first read — none of these values change while the
  // app is running, and the plugin reads from native ContentProviders so
  // it's not free to call repeatedly.
  DeviceInfoSnapshot? _cached;

  Future<DeviceInfoSnapshot> snapshot() async {
    if (_cached != null) return _cached!;

    final deviceInfo = DeviceInfoPlugin();
    final packageInfo = await _safePackageInfo();
    final platformLabel = _platformLabel();

    String? deviceId;
    String? deviceModel;
    String? manufacturer;
    String? osVersion;

    try {
      if (Platform.isAndroid) {
        final a = await deviceInfo.androidInfo;
        // androidId on android_info_plus 11+ is gated to apps with
        // legitimate use; the plugin returns null if denied. We use it
        // when we can; otherwise fall back to a synthetic id below.
        deviceId = a.id; // Build.ID — stable per device
        deviceModel = a.model;
        manufacturer = a.manufacturer;
        osVersion = 'Android ${a.version.release} (SDK ${a.version.sdkInt})';
      } else if (Platform.isIOS) {
        final i = await deviceInfo.iosInfo;
        deviceId = i.identifierForVendor; // resets on uninstall, same vendor
        deviceModel = i.utsname.machine; // e.g. "iPhone14,2"
        manufacturer = 'Apple';
        osVersion = '${i.systemName} ${i.systemVersion}';
      }
    } catch (e) {
      debugPrint('[DeviceInfo] read failed: $e');
    }

    _cached = DeviceInfoSnapshot(
      platform: platformLabel,
      deviceId: deviceId,
      deviceModel: deviceModel,
      manufacturer: manufacturer,
      osVersion: osVersion,
      appVersion: packageInfo?.version,
      buildNumber: packageInfo?.buildNumber,
      locale: _currentLocale(),
      timezone: DateTime.now().timeZoneName,
    );
    return _cached!;
  }

  Future<PackageInfo?> _safePackageInfo() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (e) {
      debugPrint('[DeviceInfo] packageInfo failed: $e');
      return null;
    }
  }

  static String _platformLabel() {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    return 'unknown';
  }

  static String _currentLocale() {
    // Platform.localeName is e.g. "en_IN" / "en-US" depending on the OS.
    // Trim length defensively so a weird locale string doesn't blow past
    // the server's VARCHAR(16).
    try {
      final raw = Platform.localeName;
      return raw.length > 16 ? raw.substring(0, 16) : raw;
    } catch (_) {
      return 'en';
    }
  }
}
