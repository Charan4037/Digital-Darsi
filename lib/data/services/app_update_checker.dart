import 'dart:io';
import 'package:package_info_plus/package_info_plus.dart';
import '../../utils/core/version_utils.dart';
import '../api/api_service.dart';

enum AppUpdateType {
  /// Installed version is current — nothing to show.
  none,

  /// Installed version is behind [AppUpdateDecision.storeUrl]'s latest, but
  /// still at or above the admin's minimum — dismissible nudge.
  optional,

  /// Installed version is below the admin's configured minimum — blocking,
  /// no dismiss.
  force,
}

class AppUpdateDecision {
  final AppUpdateType type;
  final String storeUrl;
  final String message;

  const AppUpdateDecision({
    required this.type,
    this.storeUrl = '',
    this.message = '',
  });

  static const none = AppUpdateDecision(type: AppUpdateType.none);
}

/// Decides whether the installed app build should be force- or
/// optional-updated, per the admin-configured policy for the current
/// platform. See [compareVersions] for the comparison itself and
/// AppUpdateSettingsService (API) for how force/optional is derived from
/// the two version thresholds.
class AppUpdateChecker {
  AppUpdateChecker._();

  static Future<AppUpdateDecision> check() async {
    // Unsupported platform (web/desktop/unknown) — nothing configured for
    // it, never block.
    if (!Platform.isAndroid && !Platform.isIOS) return AppUpdateDecision.none;

    final config = await ApiService().getAppUpdateConfig();
    final platformConfig = Platform.isAndroid ? config.android : config.ios;

    // Blank latestVersion means "not configured yet" — nothing to compare
    // against, so there's nothing to do. minVersion may legitimately be
    // blank (no floor set) while latestVersion is still set, in which case
    // only the optional nudge applies.
    if (platformConfig.latestVersion.isEmpty) return AppUpdateDecision.none;

    final installedVersion = await _installedVersion();
    if (installedVersion == null) return AppUpdateDecision.none;

    if (platformConfig.minVersion.isNotEmpty &&
        isVersionOlderThan(installedVersion, platformConfig.minVersion)) {
      return AppUpdateDecision(
        type: AppUpdateType.force,
        storeUrl: platformConfig.storeUrl,
        message: platformConfig.message.isNotEmpty
            ? platformConfig.message
            : 'This version of the app is no longer supported. Please update to continue.',
      );
    }

    if (isVersionOlderThan(installedVersion, platformConfig.latestVersion)) {
      return AppUpdateDecision(
        type: AppUpdateType.optional,
        storeUrl: platformConfig.storeUrl,
        message: platformConfig.message.isNotEmpty
            ? platformConfig.message
            : 'A new version of the app is available.',
      );
    }

    return AppUpdateDecision.none;
  }

  static Future<String?> _installedVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return null;
    }
  }
}
