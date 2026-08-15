import 'package:shared_preferences/shared_preferences.dart';

/// Persists the customer's JWT pair (access + refresh) so the API client
/// can attach `Authorization: Bearer <accessToken>` and silently refresh
/// when the access token expires.
///
/// Storage is `SharedPreferences` to match the rest of the app — the
/// platform plaintext-prefs trade-off is intentional for now. If we later
/// adopt `flutter_secure_storage`, only this class needs to change.
class AuthStorage {
  static const _accessTokenKey = 'auth_access_token';
  static const _accessExpiryKey = 'auth_access_expires_at';
  static const _refreshTokenKey = 'auth_refresh_token';
  static const _refreshExpiryKey = 'auth_refresh_expires_at';
  static const _customerIdKey = 'auth_customer_id';
  static const _customerEmailKey = 'auth_customer_email';
  static const _customerNameKey = 'auth_customer_name';
  static const _isAdminKey = 'auth_is_admin';

  AuthStorage._();
  static final AuthStorage instance = AuthStorage._();

  // Cached in memory so getAccessToken() doesn't pay an async hop on the
  // hot path (every authenticated request reads it).
  String? _accessToken;
  DateTime? _accessExpiresAt;
  String? _refreshToken;
  DateTime? _refreshExpiresAt;
  int? _customerId;
  bool _isAdmin = false;
  bool _loaded = false;

  Future<void> _loadOnce() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString(_accessTokenKey);
    _accessExpiresAt = _readDate(prefs, _accessExpiryKey);
    _refreshToken = prefs.getString(_refreshTokenKey);
    _refreshExpiresAt = _readDate(prefs, _refreshExpiryKey);
    _customerId = prefs.getInt(_customerIdKey);
    _isAdmin = prefs.getBool(_isAdminKey) ?? false;
    _loaded = true;
  }

  Future<String?> getAccessToken() async {
    await _loadOnce();
    return _accessToken;
  }

  Future<String?> getRefreshToken() async {
    await _loadOnce();
    return _refreshToken;
  }

  Future<DateTime?> getAccessExpiresAt() async {
    await _loadOnce();
    return _accessExpiresAt;
  }

  Future<DateTime?> getRefreshExpiresAt() async {
    await _loadOnce();
    return _refreshExpiresAt;
  }

  Future<int?> getCustomerId() async {
    await _loadOnce();
    return _customerId;
  }

  /// Whether the logged-in customer has a `customer_admins` row server-side
  /// (see AdminBaseController.IsAdmin()). Drives whether the Admin Panel
  /// entry point is shown in the Profile screen.
  Future<bool> getIsAdmin() async {
    await _loadOnce();
    return _isAdmin;
  }

  /// Refresh just the admin flag — called after a profile fetch so a role
  /// change server-side takes effect without requiring a re-login.
  Future<void> setIsAdmin(bool isAdmin) async {
    await _loadOnce();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isAdminKey, isAdmin);
    _isAdmin = isAdmin;
  }

  /// True when we have an access token AND it isn't already past its
  /// expiry. Treat tokens with no recorded expiry as valid (legacy login
  /// responses didn't include the field).
  Future<bool> hasValidAccessToken() async {
    await _loadOnce();
    if (_accessToken == null || _accessToken!.isEmpty) return false;
    if (_accessExpiresAt == null) return true;
    // 30s safety margin so we don't fire a request that the server will
    // immediately reject as expired due to clock skew.
    return DateTime.now().isBefore(
      _accessExpiresAt!.subtract(const Duration(seconds: 30)),
    );
  }

  Future<bool> hasRefreshToken() async {
    await _loadOnce();
    if (_refreshToken == null || _refreshToken!.isEmpty) return false;
    if (_refreshExpiresAt == null) return true;
    return DateTime.now().isBefore(_refreshExpiresAt!);
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? accessTokenExpiresAt,
    DateTime? refreshTokenExpiresAt,
    int? customerId,
    String? customerEmail,
    String? customerName,
    bool? isAdmin,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessTokenKey, accessToken);
    await prefs.setString(_refreshTokenKey, refreshToken);
    if (accessTokenExpiresAt != null) {
      await prefs.setString(
        _accessExpiryKey,
        accessTokenExpiresAt.toUtc().toIso8601String(),
      );
    } else {
      await prefs.remove(_accessExpiryKey);
    }
    if (refreshTokenExpiresAt != null) {
      await prefs.setString(
        _refreshExpiryKey,
        refreshTokenExpiresAt.toUtc().toIso8601String(),
      );
    } else {
      await prefs.remove(_refreshExpiryKey);
    }
    if (customerId != null) await prefs.setInt(_customerIdKey, customerId);
    if (customerEmail != null) {
      await prefs.setString(_customerEmailKey, customerEmail);
    }
    if (customerName != null) {
      await prefs.setString(_customerNameKey, customerName);
    }
    if (isAdmin != null) await prefs.setBool(_isAdminKey, isAdmin);

    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _accessExpiresAt = accessTokenExpiresAt;
    _refreshExpiresAt = refreshTokenExpiresAt;
    if (customerId != null) _customerId = customerId;
    if (isAdmin != null) _isAdmin = isAdmin;
    _loaded = true;
  }

  /// Replace just the access+refresh pair after a successful refresh.
  /// Customer profile bits stay as they were.
  Future<void> updateTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? accessTokenExpiresAt,
    DateTime? refreshTokenExpiresAt,
  }) async {
    await _loadOnce();
    await saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      accessTokenExpiresAt: accessTokenExpiresAt,
      refreshTokenExpiresAt: refreshTokenExpiresAt,
      customerId: _customerId,
    );
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accessTokenKey);
    await prefs.remove(_accessExpiryKey);
    await prefs.remove(_refreshTokenKey);
    await prefs.remove(_refreshExpiryKey);
    await prefs.remove(_customerIdKey);
    await prefs.remove(_customerEmailKey);
    await prefs.remove(_customerNameKey);
    await prefs.remove(_isAdminKey);
    // These flags live outside AuthStorage's own keys (splash/login/profile
    // screens read them directly), but they must go stale in lockstep with
    // the tokens — otherwise a session that dies via failed refresh leaves
    // the rest of the app still believing the user is logged in.
    await prefs.remove('is_logged_in');
    await prefs.remove('is_guest');
    _accessToken = null;
    _accessExpiresAt = null;
    _refreshToken = null;
    _refreshExpiresAt = null;
    _customerId = null;
    _isAdmin = false;
    _loaded = true;
  }

  static DateTime? _readDate(SharedPreferences prefs, String key) {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }
}
