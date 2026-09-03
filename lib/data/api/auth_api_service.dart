import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'auth_storage.dart';

/// Authentication client for the BagistoApi backend. Owns the JWT
/// access+refresh lifecycle so the rest of the app never has to think
/// about it: callers either use [authenticatedRequest] (auto-attaches the
/// Bearer header and refreshes on 401) or one of the named flows below.
///
/// Backend contract (matches `Controllers/AuthController.cs`):
///   POST /api/v1/customer/login           -> tokens + customer
///   POST /api/v1/customer/register        -> tokens + customer
///   POST /api/v1/customer/refresh-token   -> tokens (rotated)
///   POST /api/v1/customer/logout          -> revokes the supplied refresh token
///   POST /api/v1/customer/logout-all      -> revokes every refresh token for the user
class AuthApiService {
  final String baseUrl;
  http.Client _client;
  final AuthStorage _storage;

  /// Single-flight refresh so concurrent 401s don't fan out into N
  /// refresh calls (which would also break rotation — only the first
  /// call would succeed).
  Future<bool>? _inflightRefresh;

  // Every request in this file must be bounded — a hung refresh call (e.g.
  // against a socket left dead by the OS suspending the app in the
  // background) previously had no timeout at all, so `authenticatedRequest`
  // (and every `ApiService._get/_post/...` built on top of it) could await
  // forever, which is what produced the "stuck on loading" bug after
  // resuming from the background.
  //
  // Matches ApiService._requestTimeout (60s), not a shorter value — against
  // the remote prod DB, ordinary requests have been measured taking 26s+
  // to legitimately succeed (see that constant's comment); a shorter
  // timeout here would just trade "hangs forever" for "fails widely on
  // slow-but-successful requests," which is the same false-negative this
  // app already got burned by once at 30s.
  static const Duration _timeout = Duration(seconds: 60);

  AuthApiService({
    required this.baseUrl,
    http.Client? client,
    AuthStorage? storage,
  })  : _client = client ?? http.Client(),
        _storage = storage ?? AuthStorage.instance;

  /// Closes and recreates the underlying HTTP client. Android/iOS silently
  /// drop idle keep-alive sockets while the app is backgrounded, so the
  /// first request on the old client after a long background stint can hang
  /// against a dead socket until it hits [_timeout] instead of failing (and
  /// recovering) fast. Call this from the app's resume handler.
  void resetClient() {
    _client.close();
    _client = http.Client();
  }

  Map<String, String> get _jsonHeaders => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  // ───── Public API ────────────────────────────────────────────────────

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/customer/login'),
          headers: _jsonHeaders,
          body: jsonEncode({'email': email, 'password': password}),
        )
        .timeout(_timeout);
    return _consumeAuthResponse(response, defaultError: 'Login failed.');
  }

  Future<AuthResult> register({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/customer/register'),
          headers: _jsonHeaders,
          body: jsonEncode({
            'firstName': firstName,
            'lastName': lastName,
            'email': email,
            'password': password,
          }),
        )
        .timeout(_timeout);
    return _consumeAuthResponse(response,
        defaultError: 'Registration failed.');
  }

  /// Phone-OTP login. Pass the Firebase ID token obtained after a
  /// successful Firebase Phone Auth verification — the backend verifies
  /// the signature, looks up or creates the customer by phone number,
  /// and returns our standard JWT pair.
  ///
  /// [firstName] / [lastName] are optional and only used when the customer
  /// is being created for the first time (or had no name on file).
  Future<AuthResult> firebaseLogin({
    required String idToken,
    String? firstName,
    String? lastName,
  }) async {
    final url = '$baseUrl/api/v1/customer/firebase-login';
    debugPrint('[AuthApi] --> POST $url');
    debugPrint('[AuthApi]     idToken length=${idToken.length}');
    final response = await _client
        .post(
          Uri.parse(url),
          headers: _jsonHeaders,
          body: jsonEncode({
            'idToken': idToken,
            if (firstName != null && firstName.isNotEmpty)
              'firstName': firstName,
            if (lastName != null && lastName.isNotEmpty) 'lastName': lastName,
          }),
        )
        .timeout(_timeout);
    debugPrint('[AuthApi] <-- ${response.statusCode} $url');
    debugPrint('[AuthApi]     body: ${response.body}');
    return _consumeAuthResponse(response,
        defaultError: 'Phone OTP login failed.');
  }

  /// Logout this session: revoke the stored refresh token server-side and
  /// drop both tokens locally. Best-effort — even if the server call fails
  /// the local tokens are cleared so the user isn't trapped.
  Future<void> logout() async {
    final refresh = await _storage.getRefreshToken();
    final access = await _storage.getAccessToken();
    if (access != null && refresh != null) {
      try {
        await _client
            .post(
              Uri.parse('$baseUrl/api/v1/customer/logout'),
              headers: {
                ..._jsonHeaders,
                'Authorization': 'Bearer $access',
              },
              body: jsonEncode({'refreshToken': refresh}),
            )
            .timeout(_timeout);
      } catch (e) {
        debugPrint('[AuthApi] logout best-effort failed: $e');
      }
    }
    await _storage.clear();
  }

  /// Revoke every refresh token for this customer (kicks them out of all
  /// devices — useful after "Suspicious activity, sign out everywhere").
  Future<void> logoutAll() async {
    final access = await _storage.getAccessToken();
    if (access != null) {
      try {
        await _client
            .post(
              Uri.parse('$baseUrl/api/v1/customer/logout-all'),
              headers: {
                ..._jsonHeaders,
                'Authorization': 'Bearer $access',
              },
            )
            .timeout(_timeout);
      } catch (e) {
        debugPrint('[AuthApi] logoutAll best-effort failed: $e');
      }
    }
    await _storage.clear();
  }

  /// Force-refresh the access token. Returns true on success. On
  /// failure, both tokens are cleared (the user must log in again).
  Future<bool> refreshTokens() async {
    return _inflightRefresh ??= _doRefresh().whenComplete(() {
      _inflightRefresh = null;
    });
  }

  /// Wrap [send] so the request goes out with the current Bearer header.
  /// On a 401 (or `Token-Expired: true` header) we refresh once and
  /// retry. The closure receives the auth headers; merge them with any
  /// per-call headers you need.
  ///
  /// Usage:
  ///   final res = await auth.authenticatedRequest((authHeaders) {
  ///     return http.get(Uri.parse('$base/api/v1/customer/get'), headers: {
  ///       ...authHeaders,
  ///       'Accept-Language': 'en',
  ///     });
  ///   });
  Future<http.Response> authenticatedRequest(
    Future<http.Response> Function(Map<String, String> authHeaders) send,
  ) async {
    final access = await _storage.getAccessToken();
    final headers = <String, String>{
      if (access != null && access.isNotEmpty) 'Authorization': 'Bearer $access',
    };

    var response = await send(headers);

    final tokenExpired =
        response.headers['token-expired']?.toLowerCase() == 'true';
    if (response.statusCode != 401 && !tokenExpired) {
      return response;
    }

    // Try to refresh and retry exactly once. If refresh fails the caller
    // gets the original 401 to act on (e.g. show login screen).
    final refreshed = await refreshTokens();
    if (!refreshed) return response;

    final newAccess = await _storage.getAccessToken();
    final retryHeaders = <String, String>{
      if (newAccess != null && newAccess.isNotEmpty)
        'Authorization': 'Bearer $newAccess',
    };
    response = await send(retryHeaders);
    return response;
  }

  // ───── Internals ─────────────────────────────────────────────────────

  Future<bool> _doRefresh() async {
    final refresh = await _storage.getRefreshToken();
    if (refresh == null || refresh.isEmpty) {
      debugPrint('[AuthApi] refresh skipped: no refresh token stored');
      return false;
    }

    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/api/v1/customer/refresh-token'),
            headers: _jsonHeaders,
            body: jsonEncode({'refreshToken': refresh}),
          )
          .timeout(_timeout);

      if (response.statusCode != 200 || response.body.isEmpty) {
        debugPrint(
            '[AuthApi] refresh failed: HTTP ${response.statusCode} body=${response.body}');
        // 401 means the refresh token was revoked/expired — clear local
        // state so the UI sends them back to login.
        if (response.statusCode == 401) await _storage.clear();
        return false;
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final tokens = _extractTokens(json);
      if (tokens == null) {
        debugPrint('[AuthApi] refresh response missing tokens: ${response.body}');
        return false;
      }

      await _storage.updateTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        accessTokenExpiresAt: tokens.accessTokenExpiresAt,
        refreshTokenExpiresAt: tokens.refreshTokenExpiresAt,
      );
      return true;
    } catch (e) {
      debugPrint('[AuthApi] refresh transport error: $e');
      return false;
    }
  }

  Future<AuthResult> _consumeAuthResponse(
    http.Response response, {
    required String defaultError,
  }) async {
    Map<String, dynamic>? json;
    if (response.body.isNotEmpty) {
      try {
        json = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final msg = (json?['message'] as String?) ?? defaultError;
      return AuthResult.failure(msg);
    }
    if (json == null) return AuthResult.failure(defaultError);

    final tokens = _extractTokens(json);
    if (tokens == null) {
      return AuthResult.failure(
          (json['message'] as String?) ?? defaultError);
    }

    final data = json['data'] as Map<String, dynamic>?;
    final customerId = (data?['id'] as num?)?.toInt();
    final email = data?['email'] as String?;
    final phone = data?['phone'] as String?;
    final firstName = data?['firstName'] as String? ?? '';
    final lastName = data?['lastName'] as String? ?? '';
    final fullName = [firstName, lastName]
        .where((s) => s.isNotEmpty)
        .join(' ');
    final isNewUser = json['isNewUser'] as bool? ?? false;

    await _storage.saveTokens(
      accessToken: tokens.accessToken,
      refreshToken: tokens.refreshToken,
      accessTokenExpiresAt: tokens.accessTokenExpiresAt,
      refreshTokenExpiresAt: tokens.refreshTokenExpiresAt,
      customerId: customerId,
      customerEmail: email,
      customerName: fullName.isEmpty ? null : fullName,
    );

    return AuthResult.success(
      message: (json['message'] as String?) ?? 'OK',
      tokens: tokens,
      customerId: customerId,
      email: email,
      phone: phone,
      name: fullName.isEmpty ? null : fullName,
      isNewUser: isNewUser,
    );
  }

  /// Pulls the token bundle out of an auth response. Tolerates both the
  /// new shape (`accessToken`, `refreshToken`) and the legacy shape
  /// (`token` only) so deployments mid-rollout don't break clients —
  /// when only `token` is present we treat it as access-only and skip
  /// silent refresh until next login.
  TokenBundle? _extractTokens(Map<String, dynamic> json) {
    final access = (json['accessToken'] as String?) ?? (json['token'] as String?);
    final refresh = json['refreshToken'] as String?;
    if (access == null || access.isEmpty) return null;

    return TokenBundle(
      accessToken: access,
      refreshToken: refresh ?? '',
      accessTokenExpiresAt: _parseDate(json['accessTokenExpiresAt']),
      refreshTokenExpiresAt: _parseDate(json['refreshTokenExpiresAt']),
    );
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    return null;
  }
}

class TokenBundle {
  final String accessToken;
  final String refreshToken;
  final DateTime? accessTokenExpiresAt;
  final DateTime? refreshTokenExpiresAt;

  const TokenBundle({
    required this.accessToken,
    required this.refreshToken,
    this.accessTokenExpiresAt,
    this.refreshTokenExpiresAt,
  });
}

class AuthResult {
  final bool success;
  final String message;
  final TokenBundle? tokens;
  final int? customerId;
  final String? email;
  final String? phone;
  final String? name;
  final bool isNewUser;

  const AuthResult._({
    required this.success,
    required this.message,
    this.tokens,
    this.customerId,
    this.email,
    this.phone,
    this.name,
    this.isNewUser = false,
  });

  factory AuthResult.success({
    required String message,
    required TokenBundle tokens,
    int? customerId,
    String? email,
    String? phone,
    String? name,
    bool isNewUser = false,
  }) =>
      AuthResult._(
        success: true,
        message: message,
        tokens: tokens,
        customerId: customerId,
        email: email,
        phone: phone,
        name: name,
        isNewUser: isNewUser,
      );

  factory AuthResult.failure(String message) =>
      AuthResult._(success: false, message: message);
}
