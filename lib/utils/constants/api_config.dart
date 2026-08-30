/// Per-environment API configuration. The active environment is selected
/// at build time via the `--dart-define=APP_ENV=prod` (or `dev`) flag so
/// the same code path serves both QA builds and store releases without
/// any runtime branching.
///
/// Examples:
///   flutter run --dart-define=APP_ENV=dev
///   flutter build apk --release --dart-define=APP_ENV=prod
///
/// Override the URL on a per-machine basis without touching code:
///   flutter run --dart-define=APP_ENV=dev --dart-define=API_BASE_URL=http://10.0.2.2:8000
class ApiConfig {
  ApiConfig._();

  static const String _envName =
      String.fromEnvironment('APP_ENV', defaultValue: 'dev');

  /// Optional override that wins over the per-env defaults below.
  static const String _baseUrlOverride =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  // Keep both URLs in source so a checkout-and-run works without env flags.
  // Update these as the deployment topology evolves.
  static const String _devBaseUrl = 'http://192.168.0.124:8000';
  // LOCAL TESTING ONLY via `adb reverse tcp:5246 tcp:5246` — revert to the
  // real prod URL below before building any release/share APK.
  static const String _prodBaseUrl = 'http://127.0.0.1:5246';
  // static const String _prodBaseUrl = 'https://api.digitaldarsi.in';

  static const String _devStoreFrontUrl = 'http://192.168.0.118:3000';
  static const String _prodStoreFrontUrl = 'https://digitaldarsi.com';

  static String get baseUrl {
    if (_baseUrlOverride.isNotEmpty) return _baseUrlOverride;
    return isProd ? _prodBaseUrl : _devBaseUrl;
  }

  static String get storeFrontUrl =>
      isProd ? _prodStoreFrontUrl : _devStoreFrontUrl;

  static bool get isProd => _envName.toLowerCase() == 'prod';
  static bool get isDev => !isProd;

  static String get environmentName => isProd ? 'prod' : 'dev';

  /// Storefront key required by the GraphQL endpoint. Read from a
  /// dart-define so each deployment uses its own key without hard-coding
  /// secrets in source control.
  static const String storefrontKey = String.fromEnvironment(
    'STOREFRONT_KEY',
    defaultValue: 'pk_storefront_cjgFEwmK7mwFvcMqjHz2Rtebqj5TWm1H',
  );
}
