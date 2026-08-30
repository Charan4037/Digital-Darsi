/// Admin-configured app update policy for one platform. A blank field means
/// "not configured" — the checker must treat that as "no check possible",
/// never as a reason to block anyone.
///
/// Backend contract (REST):
///   GET /api/shop/app-update
///   200 → { "data": {
///     "android": { "latestVersion": "1.2.0", "minVersion": "1.0.0", "storeUrl": "...", "message": "..." },
///     "ios":     { "latestVersion": "1.2.0", "minVersion": "1.0.0", "storeUrl": "...", "message": "..." }
///   } }
class AppUpdatePlatformConfig {
  final String latestVersion;
  final String minVersion;
  final String storeUrl;
  final String message;

  const AppUpdatePlatformConfig({
    this.latestVersion = '',
    this.minVersion = '',
    this.storeUrl = '',
    this.message = '',
  });

  factory AppUpdatePlatformConfig.fromJson(Map<String, dynamic> json) {
    return AppUpdatePlatformConfig(
      latestVersion: (json['latestVersion'] as String?)?.trim() ?? '',
      minVersion: (json['minVersion'] as String?)?.trim() ?? '',
      storeUrl: (json['storeUrl'] as String?)?.trim() ?? '',
      message: (json['message'] as String?)?.trim() ?? '',
    );
  }

  static const empty = AppUpdatePlatformConfig();
}

class AppUpdateConfig {
  final AppUpdatePlatformConfig android;
  final AppUpdatePlatformConfig ios;

  const AppUpdateConfig({
    this.android = AppUpdatePlatformConfig.empty,
    this.ios = AppUpdatePlatformConfig.empty,
  });

  factory AppUpdateConfig.fromJson(Map<String, dynamic> json) {
    final android = json['android'];
    final ios = json['ios'];
    return AppUpdateConfig(
      android: android is Map<String, dynamic>
          ? AppUpdatePlatformConfig.fromJson(android)
          : AppUpdatePlatformConfig.empty,
      ios: ios is Map<String, dynamic>
          ? AppUpdatePlatformConfig.fromJson(ios)
          : AppUpdatePlatformConfig.empty,
    );
  }

  static const empty = AppUpdateConfig();
}
