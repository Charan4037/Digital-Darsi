import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../utils/constants/api_config.dart';
import '../../utils/core/currency_formatter.dart';
import '../../utils/locale/locale_service.dart';
import '../models/app_update_config_model.dart';
import '../models/area_model.dart';
import '../models/banner_model.dart';
import '../models/roadblock_model.dart';
import '../models/category_model.dart';
import '../models/customer_profile_model.dart';
import '../models/product_model.dart';
import '../models/product_details_model.dart';
import '../models/cart_model.dart';
import '../models/checkout_models.dart';
import '../models/saved_address_model.dart';
import '../models/wishlist_model.dart';
import '../models/order_history_model.dart';
import '../models/notification_model.dart';
import '../models/vendor_store_model.dart';
import '../../modules/auth/screens/area_selection_screen.dart';
import '../../utils/navigation/app_navigator_key.dart';
import 'auth_api_service.dart';
import 'auth_storage.dart';

class ApiService {
  /// API root, sourced from build-time env (`APP_ENV=dev|prod` +
  /// optional `API_BASE_URL=...`). See [ApiConfig].
  static String get baseUrl => ApiConfig.baseUrl;
  static const String _cartTokenKey = 'x_cart_token';
  static const String _cartTokenHeader = 'X-Cart-Token';
  static const String _areaIdKey = 'selected_area_id';

  /// Resolves an image path to a full URL.
  /// If already a full URL (http/https), returns as-is.
  /// If a relative path, prepends the API base + /storage/.
  static String? resolveImageUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    return '$baseUrl/storage/$path';
  }

  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal()
    : auth = AuthApiService(
        baseUrl: ApiConfig.baseUrl,
        storage: AuthStorage.instance,
      );

  /// Auth client for login/register/refresh/logout. Exposed so the UI
  /// layer can call it directly without going through `ApiService`.
  final AuthApiService auth;

  http.Client _client = http.Client();
  String? _cartToken;
  int? _areaId;
  bool _areaIdLoaded = false;

  /// Closes and recreates both HTTP clients (this one + [auth]'s). The OS
  /// silently drops idle keep-alive sockets while the app is backgrounded;
  /// without this, the first request after a long background stint reuses
  /// a dead socket and hangs until it hits [_requestTimeout] instead of
  /// failing fast and retrying on a fresh connection. Call this from the
  /// app's resume handler after a sufficiently long background stint.
  void resetHttpClients() {
    _client.close();
    _client = http.Client();
    auth.resetClient();
  }

  // Against the remote DB, ordinary cart mutations (not just order
  // placement) chain many sequential round trips — a plain add-to-cart call
  // alone issues 15-20+ queries (cart reload, product reload, save, extra
  // charges, preorder resolution), and each round trip has been measured
  // taking ~0.8-1.3s on this connection, not the ~0.28s seen for a single
  // simple query — so the previous 30s ceiling was measured timing out on
  // requests (add-to-cart at ~26s+) that had, in fact, already succeeded
  // server-side. 60s gives real headroom without the false-negative.
  static const _requestTimeout = Duration(seconds: 60);

  // Deduplicates concurrent getMainCategories calls. Both _HomePage and
  // _CategoriesPage are alive simultaneously in IndexedStack and call this
  // on initState — without deduplication they fire two identical requests.
  Future<List<CategoryModel>>? _mainCategoriesFuture;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'Accept-Language': LocaleService.current,
  };

  Future<Map<String, String>> _cartHeaders() async {
    final headers = Map<String, String>.from(_headers);
    final token = await _getCartToken();
    if (token != null && token.isNotEmpty) {
      // Server contract is unknown — send the token under every common
      // header name so whichever one the backend reads will be honored.
      headers[_cartTokenHeader] = token;
      headers['cart-token'] = token;
      headers['Cart-Token'] = token;
      headers['cartId'] = token;
      headers['Cart-Id'] = token;
    }
    return headers;
  }

  /// Merges the current cart id into a request body so the server can
  /// associate the mutation with an existing cart.
  Future<Map<String, dynamic>> _withCartId(Map<String, dynamic> body) async {
    final token = await _getCartToken();
    if (token == null || token.isEmpty) return body;
    final id = int.tryParse(token);
    return {...body, 'cartId': id ?? token, 'cart_id': id ?? token};
  }

  Future<String?> _getCartToken() async {
    if (_cartToken != null) return _cartToken;
    final prefs = await SharedPreferences.getInstance();
    _cartToken = prefs.getString(_cartTokenKey);
    return _cartToken;
  }

  Future<void> _saveCartToken(String token) async {
    _cartToken = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cartTokenKey, token);
  }

  Future<void> clearCartToken() async {
    _cartToken = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cartTokenKey);
  }

  /// The customer's selected delivery Area — picked at signup/login (see
  /// AreaSelectionScreen) before any catalog data can be shown, and
  /// resettable later via "change my area". Read by [_get] to automatically
  /// attach `?areaId=` to every GET request (see below), so individual
  /// catalog/banner call sites don't each need to pass it explicitly.
  Future<int?> getSelectedAreaId() async {
    if (_areaIdLoaded) return _areaId;
    final prefs = await SharedPreferences.getInstance();
    _areaId = prefs.getInt(_areaIdKey);
    _areaIdLoaded = true;
    return _areaId;
  }

  Future<void> setSelectedAreaId(int areaId) async {
    _areaId = areaId;
    _areaIdLoaded = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_areaIdKey, areaId);
  }

  Future<void> clearSelectedAreaId() async {
    _areaId = null;
    _areaIdLoaded = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_areaIdKey);
  }

  Future<void> _captureTokenFromResponse(http.Response response) async {
    final headerToken = response.headers[_cartTokenHeader.toLowerCase()];
    if (headerToken != null && headerToken.isNotEmpty) {
      await _saveCartToken(headerToken);
    }
  }

  void _logHeaders(Map<String, String> headers) {
    if (!kDebugMode) return;
    final filtered = Map<String, String>.from(headers)
      ..remove('Content-Type')
      ..remove('Accept');
    if (filtered.isNotEmpty) {
      debugPrint('[API] Headers: $filtered');
    }
  }

  // Cap how much of a response body we ever dump to logcat. Printing tens
  // of thousands of characters per request through `debugPrint` blocks the
  // Flutter main isolate (we measured 1.2s+ stalls on the category endpoint
  // which carries the full catalogue tree). Cap keeps logs useful for
  // small payloads while preventing UI-thread starvation on big ones.
  static const int _kMaxBodyLogChars = 2000;

  void _logResponse(http.Response response) {
    if (!kDebugMode) return;
    debugPrint('[API] <-- ${response.statusCode} ${response.request?.url}');
    if (response.headers.isNotEmpty) {
      debugPrint('[API] <-- Headers: ${response.headers}');
    }
    final body = response.body;
    if (body.isEmpty) {
      debugPrint('[API] <-- Body: <empty>');
    } else if (body.length <= _kMaxBodyLogChars) {
      debugPrint('[API] <-- Body (${body.length}B):');
      _logChunked(body);
    } else {
      // Just the head — enough to confirm the shape and the first row of
      // data without freezing the UI. Full payload is still on the wire
      // if you need it in a network inspector.
      debugPrint(
        '[API] <-- Body (${body.length}B, preview only — truncated to prevent main-thread stall):',
      );
      _logChunked('${body.substring(0, _kMaxBodyLogChars)}…');
    }
  }

  /// Android's logcat / Flutter's debugPrint drops characters past ~1000 per
  /// line, so we split long strings ourselves to see the whole payload.
  void _logChunked(String s, {int chunk = 900}) {
    if (!kDebugMode) return;
    for (var i = 0; i < s.length; i += chunk) {
      final end = (i + chunk < s.length) ? i + chunk : s.length;
      debugPrint('[API]   ${s.substring(i, end)}');
    }
  }

  String _truncate(String s, [int max = 4000]) =>
      s.length <= max ? s : '${s.substring(0, max)}... (+${s.length - max})';

  /// Shows a generic "Something went wrong" toast for unexpected HTTP errors.
  /// Skips 2xx/3xx (success), 401 (handled by auth retry), and 404 (used as
  /// a silent "not found" sentinel by optional endpoints like banners).
  ///
  /// Also skips any response that already carries a `message` field — those
  /// are expected, described errors (e.g. cart min/max-qty validation) that
  /// the caller surfaces itself via its own exception/state flow. Firing this
  /// generic toast on top of that specific message just doubles up on the
  /// same failure with a less useful one.
  void _maybeShowErrorToast(http.Response response) {
    final code = response.statusCode;
    if (code < 400 || code == 401 || code == 404) return;
    if (response.body.isNotEmpty) {
      try {
        final json = jsonDecode(response.body);
        if (json is Map &&
            json['message'] is String &&
            (json['message'] as String).isNotEmpty) {
          return;
        }
      } catch (_) {}
    }
    Fluttertoast.showToast(
      msg: 'Something went wrong, please try again later.!',
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      backgroundColor: const Color(0xFFD32F2F),
      textColor: const Color(0xFFFFFFFF),
      fontSize: 14.0,
    );
  }

  /// Authenticated GET. Attaches `Authorization: Bearer <accessToken>`
  /// when a token is stored, and silently retries once after refreshing
  /// if the server replies 401 (or sets `Token-Expired: true`).
  ///
  /// Endpoints that don't require auth still go through this path —
  /// the Bearer header is harmless on anonymous routes.
  ///
  /// Also merges in `?areaId=` from [getSelectedAreaId] on every request —
  /// the single injection point for the area-based marketplace feature, so
  /// individual GET call sites (category browse, product list/search/detail,
  /// banners, roadblock) don't each need to pass it. Harmless on endpoints
  /// that don't read it (unknown query params are ignored server-side).
  Future<http.Response> _get(String url, {Map<String, String>? headers}) async {
    final base = headers ?? _headers;
    final resolvedUrl = await _withAreaId(url);
    if (kDebugMode) {
      debugPrint('[API] --> GET $resolvedUrl');
      _logHeaders(base);
    }
    try {
      final response = await auth.authenticatedRequest((authHeaders) async {
        final merged = {...base, ...authHeaders};
        final r = await _client
            .get(Uri.parse(resolvedUrl), headers: merged)
            .timeout(_requestTimeout);
        _logResponse(r);
        return r;
      });
      _maybeShowErrorToast(response);
      await _maybeHandleAreaRequired(response);
      return response;
    } catch (e) {
      debugPrint('[API] !! ERROR GET $resolvedUrl -> $e');
      rethrow;
    }
  }

  bool _redirectingToAreaSelection = false;

  /// Defensive net for the rare case the Splash-level hard gate can't
  /// prevent (e.g. an admin deletes the customer's stored area between
  /// sessions): if the backend rejects a request with `code: "area_required"`,
  /// the locally-stored area is stale — clear it and send the customer back
  /// through area selection rather than leaving them looking at a confusing
  /// error on whatever screen they were on.
  Future<void> _maybeHandleAreaRequired(http.Response response) async {
    if (response.statusCode != 400 || response.body.isEmpty) return;
    if (_redirectingToAreaSelection) return;
    try {
      final json = jsonDecode(response.body);
      if (json is! Map || json['code'] != 'area_required') return;
    } catch (_) {
      return;
    }

    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;
    _redirectingToAreaSelection = true;
    await clearSelectedAreaId();
    navigator.push(
      MaterialPageRoute(
        builder: (_) => AreaSelectionScreen(
          onDone: (ctx) {
            _redirectingToAreaSelection = false;
            Navigator.of(ctx).pop();
          },
        ),
      ),
    );
  }

  /// Merges the stored area id into [url]'s query string, preserving
  /// whatever query params are already present.
  Future<String> _withAreaId(String url) async {
    final areaId = await getSelectedAreaId();
    if (areaId == null) return url;
    final uri = Uri.parse(url);
    return uri
        .replace(queryParameters: {...uri.queryParameters, 'areaId': '$areaId'})
        .toString();
  }

  /// Authenticated POST. Same auto-refresh-on-401 contract as [_get].
  Future<http.Response> _post(
    String url, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    final base = headers ?? _headers;
    final encoded = body == null ? null : jsonEncode(body);
    if (kDebugMode) {
      debugPrint('[API] --> POST $url');
      _logHeaders(base);
      if (encoded != null) debugPrint('[API] --> Body: ${_truncate(encoded)}');
    }
    try {
      final response = await auth.authenticatedRequest((authHeaders) async {
        final merged = {...base, ...authHeaders};
        final r = await _client
            .post(Uri.parse(url), headers: merged, body: encoded)
            .timeout(_requestTimeout);
        _logResponse(r);
        return r;
      });
      _maybeShowErrorToast(response);
      return response;
    } catch (e) {
      debugPrint('[API] !! ERROR POST $url -> $e');
      rethrow;
    }
  }

  /// Authenticated PUT. Used by mutation endpoints that follow REST update
  /// semantics (saved-address edits, etc.).
  ///
  /// Sent over the wire as POST + `X-Http-Method-Override: PUT`, not a
  /// native HTTP PUT — the shared IIS host runs the WebDAV Publishing
  /// module, which claims PUT/DELETE at the server level before they ever
  /// reach the ASP.NET Core app (comes back as a generic IIS 405, no auth
  /// middleware runs). POST is untouched by WebDAV; the backend's
  /// UseHttpMethodOverride() middleware rewrites it back to PUT before
  /// routing. Requires that middleware server-side for this to work.
  Future<http.Response> _put(
    String url, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    final base = {...(headers ?? _headers), 'X-Http-Method-Override': 'PUT'};
    final encoded = body == null ? null : jsonEncode(body);
    if (kDebugMode) {
      debugPrint('[API] --> PUT $url');
      _logHeaders(base);
      if (encoded != null) debugPrint('[API] --> Body: ${_truncate(encoded)}');
    }
    try {
      final response = await auth.authenticatedRequest((authHeaders) async {
        final merged = {...base, ...authHeaders};
        final r = await _client
            .post(Uri.parse(url), headers: merged, body: encoded)
            .timeout(_requestTimeout);
        _logResponse(r);
        return r;
      });
      _maybeShowErrorToast(response);
      return response;
    } catch (e) {
      debugPrint('[API] !! ERROR PUT $url -> $e');
      rethrow;
    }
  }

  /// Authenticated DELETE. See [_put] — same POST + method-override
  /// workaround for the shared host's WebDAV module.
  Future<http.Response> _delete(
    String url, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    final base = {...(headers ?? _headers), 'X-Http-Method-Override': 'DELETE'};
    final encoded = body == null ? null : jsonEncode(body);
    if (kDebugMode) {
      debugPrint('[API] --> DELETE $url');
      _logHeaders(base);
      if (encoded != null) debugPrint('[API] --> Body: ${_truncate(encoded)}');
    }
    try {
      final response = await auth.authenticatedRequest((authHeaders) async {
        final merged = {...base, ...authHeaders};
        final r = await _client
            .post(Uri.parse(url), headers: merged, body: encoded)
            .timeout(_requestTimeout);
        _logResponse(r);
        return r;
      });
      _maybeShowErrorToast(response);
      return response;
    } catch (e) {
      debugPrint('[API] !! ERROR DELETE $url -> $e');
      rethrow;
    }
  }

  /// Authenticated PATCH.
  Future<http.Response> _patch(
    String url, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    final base = headers ?? _headers;
    final encoded = body == null ? null : jsonEncode(body);
    try {
      final response = await auth.authenticatedRequest((authHeaders) async {
        final merged = {...base, ...authHeaders};
        final r = await _client
            .patch(Uri.parse(url), headers: merged, body: encoded)
            .timeout(_requestTimeout);
        _logResponse(r);
        return r;
      });
      _maybeShowErrorToast(response);
      return response;
    } catch (e) {
      debugPrint('[API] !! ERROR PATCH $url -> $e');
      rethrow;
    }
  }

  /// Get the 4 main store categories (Build Store, Food Store, etc.).
  /// Concurrent callers share the same in-flight request — call
  /// [invalidateMainCategories] before this to force a fresh fetch.
  Future<List<CategoryModel>> getMainCategories() {
    _mainCategoriesFuture ??= _fetchMainCategories();
    return _mainCategoriesFuture!;
  }

  /// Clears the cached main-categories future so the next call re-fetches.
  /// Call this before pull-to-refresh or locale changes.
  void invalidateMainCategories() => _mainCategoriesFuture = null;

  Future<List<CategoryModel>> _fetchMainCategories() async {
    try {
      final response = await _get('$baseUrl/api/v1/categories/main');
      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final data = json['data'] as List<dynamic>;
        final categories = data
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
        if (kDebugMode)
          debugPrint('[API] Loaded ${categories.length} main categories');
        return categories;
      }
      throw Exception('Failed to load main categories: ${response.statusCode}');
    } catch (e) {
      _mainCategoriesFuture = null; // allow retry on error
      rethrow;
    }
  }

  /// Get subcategories of a given category
  /// Active delivery Areas the customer can pick from — see
  /// AreaSelectionScreen. Public/unauthenticated; a fresh install can call
  /// this before any login has happened.
  ///
  /// Backend contract: GET /api/v1/areas -> { data: [{ id, name, nameTe }] }
  Future<List<AreaModel>> getAreas() async {
    final response = await _get('$baseUrl/api/v1/areas');
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>? ?? [];
      return data
          .map((e) => AreaModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Failed to load areas: ${response.statusCode}');
  }

  /// Whether to show [AreaSelectionScreen] right now, per the admin's
  /// configured policy (AdminSettingsController's area-selection
  /// endpoints), and what area to silently apply instead when it
  /// shouldn't be shown. Public/unauthenticated route, but if a session
  /// exists the auth token is sent anyway (via [_get]'s normal flow) so the
  /// backend can tell a known existing customer apart from a new signup or
  /// guest — an existing customer's own area always wins over the admin's
  /// default when skipped, never the other way around.
  ///
  /// Every gating call site should call this instead of only checking
  /// [getSelectedAreaId] — that local cache is still checked FIRST, as a
  /// fast path, so a device that already has an area cached never needs
  /// this network round trip.
  Future<AreaGateResult> getAreaGate() async {
    try {
      final response = await _get('$baseUrl/api/v1/areas/gate');
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final data = (json['data'] ?? json) as Map<String, dynamic>;
        return AreaGateResult(
          shouldShow: data['shouldShow'] as bool? ?? true,
          areaId: (data['areaId'] as num?)?.toInt(),
          areaName: data['areaName'] as String?,
        );
      }
    } catch (e) {
      debugPrint('[API] getAreaGate error: $e');
    }
    // Fail open to showing the picker — same "don't silently guess an area"
    // reasoning as every other area-gated endpoint in this app.
    return const AreaGateResult(shouldShow: true, areaId: null, areaName: null);
  }

  Future<List<CategoryModel>> getSubCategories(int parentId) async {
    final response = await _get(
      '$baseUrl/api/v1/categories?parentId=$parentId',
    );

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>;
      return data
          .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Failed to load subcategories: ${response.statusCode}');
  }

  /// Browse one screen of the nested catalogue: the category, its ancestor
  /// breadcrumb, its direct sub-categories, and the products that sit directly
  /// at this level (paginated). This is what powers the Flipkart-style
  /// drill-down — store → category → sub-category → … → leaf.
  ///
  /// Backend contract:
  ///   GET /api/v1/categories/{id}/browse?page=<n>&limit=<n>
  ///   200 → { category, breadcrumb, subcategories, hasSubcategories,
  ///           products: { data, meta } }
  Future<CategoryBrowseModel> getCategoryBrowse(
    int categoryId, {
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _get(
      '$baseUrl/api/v1/categories/$categoryId/browse?page=$page&limit=$limit',
    );

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final result = CategoryBrowseModel.fromJson(json);
      debugPrint(
        '[API] Browsed category $categoryId — ${result.subcategories.length} subcategories, '
        '${result.products.products.length} products (page ${result.products.currentPage}/${result.products.lastPage})',
      );
      return result;
    }
    if (response.statusCode == 404) {
      throw Exception('Category not found');
    }
    throw Exception('Failed to browse category: ${response.statusCode}');
  }

  /// Get products for a category (includes all descendant categories)
  Future<ProductListResponse> getCategoryProducts(
    int categoryId, {
    int page = 1,
    int limit = 10,
  }) async {
    final response = await _get(
      '$baseUrl/api/v1/categories/$categoryId/products?page=$page&limit=$limit',
    );

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final result = ProductListResponse.fromJson(json);
      debugPrint(
        '[API] Loaded ${result.products.length} products for category $categoryId (page ${result.currentPage}/${result.lastPage})',
      );
      return result;
    }
    throw Exception('Failed to load products: ${response.statusCode}');
  }

  /// Search products by free-text query against the storefront catalog.
  ///
  /// Backend contract (see ProductController.GetProducts):
  ///   GET /api/v1/products?query=<text>&page=<n>&limit=<n>
  ///   200 → { data: [...], meta: { total, currentPage, perPage, lastPage } }
  ///
  /// Returns the same [ProductListResponse] shape as [getCategoryProducts]
  /// so search results can reuse the existing ProductCard grid.
  Future<ProductListResponse> searchProducts(
    String query, {
    int page = 1,
    int limit = 20,
  }) async {
    final encoded = Uri.encodeQueryComponent(query);
    final response = await _get(
      '$baseUrl/api/v1/products?query=$encoded&page=$page&limit=$limit',
    );

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return ProductListResponse.fromJson(json);
    }
    throw Exception('Failed to search products: ${response.statusCode}');
  }

  /// Public vendor profile (name + product count) for the consumer-facing
  /// vendor store page opened from a product's "Sold by …" line.
  ///
  /// Backend contract (see ShopVendorController.GetVendor):
  ///   GET /api/shop/vendors/{id}
  ///   200 → { data: { id, name, nameTe, productCount } }
  Future<VendorProfile> getVendorProfile(int vendorId) async {
    final response = await _get('$baseUrl/api/shop/vendors/$vendorId');
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return VendorProfile.fromJson(json);
    }
    if (response.statusCode == 404) {
      throw Exception('Vendor not found');
    }
    throw Exception('Failed to load vendor: ${response.statusCode}');
  }

  /// This vendor's products, optionally narrowed to one category — same
  /// [ProductListResponse] shape as [getCategoryProducts], so the vendor
  /// store page reuses the existing ProductCard grid unmodified.
  ///
  /// Backend contract (see ShopVendorController.GetVendorProducts):
  ///   GET /api/shop/vendors/{id}/products?page=&limit=&categoryId=
  Future<ProductListResponse> getVendorProducts(
    int vendorId, {
    int page = 1,
    int limit = 20,
    int? categoryId,
  }) async {
    final categoryParam = categoryId != null ? '&categoryId=$categoryId' : '';
    final response = await _get(
      '$baseUrl/api/shop/vendors/$vendorId/products?page=$page&limit=$limit$categoryParam',
    );
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return ProductListResponse.fromJson(json);
    }
    throw Exception('Failed to load vendor products: ${response.statusCode}');
  }

  /// Distinct categories this vendor's products fall under — powers the
  /// vendor store page's "Categories" tab.
  ///
  /// Backend contract (see ShopVendorController.GetVendorCategories):
  ///   GET /api/shop/vendors/{id}/categories
  ///   200 → { data: [{ id, name }, ...] }
  Future<List<VendorCategoryTag>> getVendorCategories(int vendorId) async {
    final response = await _get(
      '$baseUrl/api/shop/vendors/$vendorId/categories',
    );
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return (json['data'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(VendorCategoryTag.fromJson)
          .toList();
    }
    throw Exception('Failed to load vendor categories: ${response.statusCode}');
  }

  /// Fetch a single product's full detail payload (description, image gallery,
  /// reviews, related products, etc.) by its URL key.
  ///
  /// Backend contract:
  ///   GET /api/v1/products/{urlKey}
  ///   200 → { data: { id, name, description, images: [...], reviews: [...], ... } }
  Future<ProductDetailsModel> getProductDetails(String urlKey) async {
    final encoded = Uri.encodeComponent(urlKey);
    final response = await _get('$baseUrl/api/v1/products/$encoded');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final details = ProductDetailsModel.fromJson(json);
      debugPrint(
        '[API] Loaded product detail for "$urlKey" (id=${details.id}, images=${details.images.length})',
      );
      return details;
    }
    if (response.statusCode == 404) {
      throw Exception('Product not found');
    }
    throw Exception('Failed to load product: ${response.statusCode}');
  }

  // ===========================================================================
  // BANNERS
  // ===========================================================================

  /// Fetch banners for a given placement slot (default: `home`). Banners are
  /// authored server-side so marketing can swap them without an app release.
  ///
  /// Backend contract:
  ///   GET /api/v1/banners?placement=home
  ///   200 → { "data": [ BannerModel, ... ] }
  ///
  /// If the endpoint isn't deployed yet we return an empty list so the UI
  /// falls back to its static placeholder banner.
  Future<List<BannerModel>> getBanners({
    String placement = 'home',
    String? storeSlug,
  }) async {
    try {
      var url = '$baseUrl/api/v1/banners?placement=$placement';
      if (storeSlug != null && storeSlug.isNotEmpty) {
        url += '&store=${Uri.encodeQueryComponent(storeSlug)}';
      }
      final response = await _get(url);
      if (response.statusCode == 404 || response.statusCode == 405) {
        debugPrint(
          '[API] Banners endpoint not found — falling back to static banner.',
        );
        return const [];
      }
      if (response.statusCode != 200 || response.body.isEmpty) {
        return const [];
      }
      final decoded = jsonDecode(response.body);
      // Accept `{ data: [...] }`, `{ banners: [...] }`, or a bare array.
      final List<dynamic> list;
      if (decoded is List) {
        list = decoded;
      } else if (decoded is Map<String, dynamic>) {
        final d = decoded['data'] ?? decoded['banners'] ?? const [];
        list = d is List ? d : const [];
      } else {
        list = const [];
      }
      final banners =
          list
              .whereType<Map<String, dynamic>>()
              .map(BannerModel.fromJson)
              .where((b) => b.isRenderable)
              .toList()
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      debugPrint('[API] Loaded ${banners.length} banners for "$placement"');
      return banners;
    } catch (e) {
      debugPrint('[API] getBanners error: $e');
      return const [];
    }
  }

  /// All active home-screen roadblock popups, in the order they should be
  /// shown (one after another, each dismissed before the next appears) —
  /// global, regardless of which store section is selected. Fails soft to
  /// `[]` so a network hiccup just skips the popups rather than blocking
  /// the home screen.
  Future<List<RoadblockModel>> getRoadblocks() async {
    try {
      final response = await _get('$baseUrl/api/v1/roadblock');
      if (response.statusCode != 200 || response.body.isEmpty) return const [];
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return const [];
      final data = decoded['data'];
      if (data is! List) return const [];
      return data
          .whereType<Map<String, dynamic>>()
          .map(RoadblockModel.fromJson)
          .where((r) => r.isRenderable)
          .toList();
    } catch (e) {
      debugPrint('[API] getRoadblocks error: $e');
      return const [];
    }
  }

  /// Fetch checkout configuration — currently just the minimum order value.
  /// Returns [CheckoutSettings.zero] on any failure so the UI stays permissive
  /// when the network is unavailable.
  ///
  /// [scopeType] must match whichever bucket the caller is about to check
  /// against — "regular" (default) or "preorder". A mixed cart's two
  /// buckets can have independent minimums, so the cart screen calls this
  /// once per bucket rather than sharing one result between them.
  Future<CheckoutSettings> getCheckoutSettings({
    String scopeType = 'regular',
  }) async {
    try {
      final response = await _get(
        '$baseUrl/api/shop/checkout-settings?scopeType=$scopeType',
      );
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final data = (json['data'] ?? json) as Map<String, dynamic>;
        final min = (data['minimum_order_value'] as num?)?.toDouble() ?? 0.0;
        return CheckoutSettings(minimumOrderValue: min);
      }
    } catch (e) {
      debugPrint('[API] getCheckoutSettings error: $e');
    }
    return CheckoutSettings.zero;
  }

  /// The admin-configured app update policy for both platforms. Returns
  /// [AppUpdateConfig.empty] (blank fields, "not configured") on any
  /// failure — the checker treats that as "no check possible", never as a
  /// reason to block anyone. This must never throw.
  Future<AppUpdateConfig> getAppUpdateConfig() async {
    try {
      final response = await _get('$baseUrl/api/shop/app-update');
      if (response.statusCode != 200 || response.body.isEmpty) {
        return AppUpdateConfig.empty;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return AppUpdateConfig.empty;
      final data = decoded['data'];
      if (data is! Map<String, dynamic>) return AppUpdateConfig.empty;
      return AppUpdateConfig.fromJson(data);
    } catch (e) {
      debugPrint('[API] getAppUpdateConfig error: $e');
      return AppUpdateConfig.empty;
    }
  }

  // ===========================================================================
  // LEGAL / CMS PAGES
  // ===========================================================================

  /// Fetch the URLs + titles for the Terms and Privacy pages so ops can point
  /// them at a different CMS slug without shipping a new app build.
  ///
  /// Backend contract (served by `ShopLegalPagesController`, reads overrides
  /// from `core_config` — keys `app.legal.terms.url`, `app.legal.terms.title`,
  /// `app.legal.privacy.url`, `app.legal.privacy.title` — and falls back to
  /// defaults if rows are missing):
  ///
  ///   GET /api/shop/legal-pages
  ///   200 -> {
  ///     "data": {
  ///       "terms":   { "url": "...", "title": "Terms & Conditions" },
  ///       "privacy": { "url": "...", "title": "Privacy Policy" }
  ///     }
  ///   }
  ///
  /// Returns null on 404/405/transport error so the caller keeps using its
  /// cached or baked-in values.
  Future<Map<String, dynamic>?> getLegalPages() async {
    try {
      final response = await _get('$baseUrl/api/shop/legal-pages');
      if (response.statusCode == 404 || response.statusCode == 405) {
        debugPrint('[API] legal-pages endpoint not deployed — using defaults.');
        return null;
      }
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
      return null;
    } catch (e) {
      debugPrint('[API] getLegalPages failed: $e');
      return null;
    }
  }

  // ===========================================================================
  // CUSTOMER PROFILE APIs
  // ===========================================================================

  /// Fetch the authenticated customer's profile.
  /// Returns null on 401 or when not logged in.
  Future<CustomerProfile?> getCustomerProfile() async {
    try {
      final response = await _get('$baseUrl/api/shop/customer-profiles');
      if (response.statusCode == 401 || response.statusCode == 403) return null;
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        if (decoded is List && decoded.isNotEmpty) {
          return CustomerProfile.fromJson(
            decoded.first as Map<String, dynamic>,
          );
        }
        if (decoded is Map<String, dynamic>) {
          return CustomerProfile.fromJson(decoded);
        }
      }
      return null;
    } catch (e) {
      debugPrint('[API] getCustomerProfile error: $e');
      return null;
    }
  }

  /// Update the authenticated customer's profile fields. Pass only the fields
  /// to change; omit (null) any field that should stay unchanged.
  /// Throws on non-2xx so the caller can surface the error to the user.
  Future<CustomerProfile> updateCustomerProfile({
    required int customerId,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? gender,
    String? dateOfBirth,
  }) async {
    final body = <String, dynamic>{
      if (firstName != null) 'FirstName': firstName,
      if (lastName != null) 'LastName': lastName,
      if (email != null) 'Email': email,
      if (phone != null) 'Phone': phone,
      if (gender != null) 'Gender': gender,
      if (dateOfBirth != null) 'DateOfBirth': dateOfBirth,
    };
    final response = await _put(
      '$baseUrl/api/shop/customer-profile-updates/$customerId',
      body: body,
    );
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        response.body.isNotEmpty) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final data = decoded['data'] is Map<String, dynamic>
          ? decoded['data'] as Map<String, dynamic>
          : decoded;
      return CustomerProfile.fromJson(data);
    }
    throw Exception(_extractMessage(response) ?? 'Failed to update profile');
  }

  /// Sets/changes just the customer's delivery Area — the lighter-weight
  /// endpoint behind "change my area" (and the post-login sync in
  /// OtpScreen), so switching areas doesn't require resending the whole
  /// profile. Does NOT update local storage itself — callers should also
  /// call [setSelectedAreaId] so the app's own query-param injection (see
  /// [_get]) and UI stay in sync even if this call fails or the customer is
  /// offline.
  ///
  /// Backend contract: PUT /api/shop/customer-area/{customerId}
  Future<void> updateCustomerArea(int customerId, int areaId) async {
    final response = await _put(
      '$baseUrl/api/shop/customer-area/$customerId',
      body: {'AreaId': areaId},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractMessage(response) ?? 'Failed to update area');
    }
  }

  /// Permanently (soft-)delete the authenticated customer's account. The
  /// backend sets IsDeleted on the row, revokes every refresh token for this
  /// customer, and any future login attempt (any device) is rejected with a
  /// "your account has been deleted" message — see AccountService
  /// .DeleteAccountAsync and AuthService on the API side. Throws on non-2xx
  /// so the caller can surface the error instead of logging the user out of
  /// an account that was never actually deleted.
  ///
  /// Backend contract:
  ///   DELETE /api/v1/customer/profile
  ///   200 -> { success: true, message }
  Future<void> deleteAccount() async {
    final response = await _delete(
      '$baseUrl/api/v1/customer/profile',
      body: const <String, dynamic>{},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractMessage(response) ?? 'Failed to delete account');
    }
  }

  // ===========================================================================
  // CART APIs
  // ===========================================================================

  /// Get the current cart. The server identifies the cart via the
  /// X-Cart-Token header (HMAC-signed token for guests, or JWT for auth
  /// users). Returns null when we have no known cart yet.
  Future<CartModel?> getCart() async {
    final token = await _getCartToken();
    // Guests with no cart token have nothing to fetch.
    // Authenticated users can skip the token check — the backend finds
    // their cart via the JWT customer ID attached by authenticatedRequest.
    if (token == null || token.isEmpty) {
      final isLoggedIn = await AuthStorage.instance.hasValidAccessToken();
      if (!isLoggedIn) return null;
    }

    // Use the header-based endpoint so the server's TryReadGuestCartToken
    // can validate the HMAC token. Putting the token in the URL path only
    // works for integer IDs ({id:int} route), which breaks HMAC tokens.
    final response = await _get(
      '$baseUrl/api/shop/cart-tokens',
      headers: await _cartHeaders(),
    );

    if (response.statusCode == 204 || response.statusCode == 404) {
      return null;
    }
    if (response.statusCode == 200) {
      await _captureTokenFromResponse(response);
      if (response.body.isEmpty || response.body == 'null') return null;
      final decoded = jsonDecode(response.body);
      if (decoded == null) return null;
      if (decoded is Map<String, dynamic>) {
        return _extractCart(decoded);
      }
      return null;
    }
    throw Exception('Failed to load cart: ${response.statusCode}');
  }

  /// Get all carts (list) for the current user.
  Future<List<CartModel>> getCarts() async {
    final response = await _get(
      '$baseUrl/api/shop/get-cart-tokens',
      headers: await _cartHeaders(),
    );

    if (response.statusCode == 204) {
      await _captureTokenFromResponse(response);
      return const [];
    }
    if (response.statusCode == 200) {
      await _captureTokenFromResponse(response);
      if (response.body.isEmpty) return const [];
      final decoded = jsonDecode(response.body);
      if (decoded is List) {
        return decoded
            .map((e) => CartModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      return const [];
    }
    throw Exception('Failed to load carts: ${response.statusCode}');
  }

  /// Add a product to the cart.
  Future<CartMutationResult> addToCart({
    required int productId,
    int quantity = 1,
    String? specialNote,
  }) async {
    final body = await _withCartId(<String, dynamic>{
      'productId': productId,
      'quantity': quantity,
      // ignore: use_null_aware_elements
      if (specialNote != null) 'specialNote': specialNote,
    });
    final response = await _post(
      '$baseUrl/api/shop/add-product-in-cart',
      headers: await _cartHeaders(),
      body: body,
    );
    return _parseCartMutation(response, 'Failed to add product to cart');
  }

  /// Update a cart item's quantity.
  Future<CartMutationResult> updateCartItem({
    required int cartItemId,
    required int quantity,
  }) async {
    final response = await _post(
      '$baseUrl/api/shop/update-cart-item',
      headers: await _cartHeaders(),
      body: await _withCartId({'cartItemId': cartItemId, 'quantity': quantity}),
    );
    return _parseCartMutation(response, 'Failed to update cart item');
  }

  /// Remove a single item from the cart.
  Future<CartMutationResult> removeCartItem(int cartItemId) async {
    final response = await _post(
      '$baseUrl/api/shop/remove-cart-item',
      headers: await _cartHeaders(),
      body: await _withCartId({'cartItemId': cartItemId}),
    );
    return _parseCartMutation(response, 'Failed to remove cart item');
  }

  /// Remove multiple items from the cart. Pass null/empty to clear the cart.
  Future<CartMutationResult> removeCartItems({List<int>? itemIds}) async {
    final response = await _post(
      '$baseUrl/api/shop/remove-cart-items',
      headers: await _cartHeaders(),
      body: await _withCartId({'itemIds': itemIds ?? const []}),
    );
    return _parseCartMutation(response, 'Failed to remove cart items');
  }

  /// Clear the entire cart (all items).
  Future<CartMutationResult> clearCart() => removeCartItems();

  /// Merge a guest cart into the authenticated customer's cart.
  /// Requires a valid auth token; backend endpoint is [Authorize].
  Future<CartMutationResult> mergeCart(int cartId) async {
    final response = await _post(
      '$baseUrl/api/shop/merge-carts/$cartId',
      headers: await _cartHeaders(),
    );
    return _parseCartMutation(response, 'Failed to merge cart');
  }

  /// Save the chosen delivery date + time slot for one distinct preorder
  /// group (rule) within a cart — see
  /// CheckoutService.SavePreorderSelectionAsync on the API side. [ruleId]
  /// must match one of the cart's own `preorderGroups`, and [slotId] one of
  /// that group's own slots.
  Future<CartMutationResult> savePreorderSelection({
    required int ruleId,
    required DateTime deliveryDate,
    required int slotId,
  }) async {
    final response = await _post(
      '$baseUrl/api/shop/preorder/save-selection',
      headers: await _cartHeaders(),
      body: await _withCartId({
        'ruleId': ruleId,
        'deliveryDate': deliveryDate.toIso8601String(),
        'slotId': slotId,
      }),
    );
    return _parseCartMutation(response, 'Failed to save delivery slot');
  }

  /// The authoritative preorder charge (tax + coupon discount included) for
  /// the current cart — exactly what createRazorpayOrder(preorderOnly: true)
  /// will actually charge. A naive client-side sum of item prices can
  /// silently diverge from this once tax or a coupon is involved, so the
  /// preorder Review step must show THIS figure, not its own sum. Returns
  /// null if the request fails — callers should treat that as "can't confirm
  /// the amount yet", not silently fall back to a possibly-wrong estimate.
  Future<PreorderTotal?> getPreorderTotal() async {
    try {
      final response = await _get(
        '$baseUrl/api/shop/preorder/total',
        headers: await _cartHeaders(),
      );
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          response.body.isNotEmpty) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return PreorderTotal.fromJson(json);
      }
      return null;
    } catch (e) {
      debugPrint('[API] getPreorderTotal error: $e');
      return null;
    }
  }

  /// The authoritative charge for just the cart's regular items — see
  /// [RegularItemsTotal]. The Review step's non-preorder branch must use
  /// this instead of the cart's own combined totals once a mixed cart can
  /// check out either bucket first.
  Future<RegularItemsTotal?> getRegularItemsTotal() async {
    try {
      final response = await _get(
        '$baseUrl/api/shop/regular-items/total',
        headers: await _cartHeaders(),
      );
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          response.body.isNotEmpty) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return RegularItemsTotal.fromJson(json);
      }
      return null;
    } catch (e) {
      debugPrint('[API] getRegularItemsTotal error: $e');
      return null;
    }
  }

  // ===========================================================================
  // PUSH NOTIFICATION DEVICE TOKENS
  // ===========================================================================
  //
  // Register the FCM token with the backend so order events / promotions can
  // target this device. The endpoints require auth — `_post` will attach the
  // Bearer header automatically.

  /// Register or refresh the FCM device token along with the device's
  /// metadata. Idempotent on the server. Returns true on 2xx, false
  /// otherwise (silent — push is non-critical, callers should not crash
  /// on failure).
  ///
  /// [extra] is the JSON-shaped device snapshot from
  /// `DeviceInfoService.instance.snapshot().toJson()` — already keyed to
  /// match the backend's `RegisterDeviceRequest` record.
  Future<bool> registerDeviceToken({
    required String token,
    Map<String, dynamic>? extra,
  }) async {
    try {
      final response = await _post(
        '$baseUrl/api/v1/customer/devices',
        body: <String, dynamic>{'token': token, if (extra != null) ...extra},
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[API] registerDeviceToken error: $e');
      return false;
    }
  }

  /// Register an FCM token for a guest (unauthenticated) session.
  /// The backend stores the token keyed by [sessionToken] (the same
  /// X-Session-Token / cart token sent on every checkout request) so it can
  /// target this device when the guest places an order.
  ///
  /// No auth required — the endpoint is public (`[AllowAnonymous]`).
  Future<bool> registerGuestDeviceToken({
    required String token,
    required String sessionToken,
    String? platform,
    String? deviceId,
    String? appVersion,
    String? deviceModel,
  }) async {
    try {
      final headers = Map<String, String>.from(_headers);
      headers['X-Session-Token'] = sessionToken;
      final response = await _client
          .post(
            Uri.parse('$baseUrl/api/v1/guest/devices'),
            headers: headers,
            body: jsonEncode(<String, dynamic>{
              'token': token,
              if (platform != null) 'platform': platform,
              if (deviceId != null) 'deviceId': deviceId,
              if (appVersion != null) 'appVersion': appVersion,
              if (deviceModel != null) 'deviceModel': deviceModel,
            }),
          )
          .timeout(const Duration(seconds: 10));
      _logResponse(response);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[API] registerGuestDeviceToken error: $e');
      return false;
    }
  }

  /// Diagnostic: ask the server to send a test push to all of the
  /// currently-authenticated customer's registered devices. Returns the
  /// server's JSON envelope so the caller can show the result. Use this
  /// to verify the FCM path end-to-end without placing an order.
  Future<Map<String, dynamic>?> sendTestPush() async {
    try {
      final response = await _post('$baseUrl/api/v1/customer/devices/test');
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          response.body.isNotEmpty) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      debugPrint(
        '[API] sendTestPush non-2xx: ${response.statusCode} ${response.body}',
      );
      return null;
    } catch (e) {
      debugPrint('[API] sendTestPush error: $e');
      return null;
    }
  }

  /// Drop the FCM token server-side (called on logout).
  Future<bool> unregisterDeviceToken({required String token}) async {
    try {
      // http.Client doesn't expose `delete` with a body in a 1st-class way,
      // so we build the request manually. The server contract takes a JSON
      // body so we can target a specific token rather than wiping all of
      // this customer's tokens.
      final access = await auth.authenticatedRequest((authHeaders) async {
        final request = http.Request(
          'DELETE',
          Uri.parse('$baseUrl/api/v1/customer/devices'),
        );
        request.headers.addAll({..._headers, ...authHeaders});
        request.body = jsonEncode({'token': token});
        final streamed = await _client
            .send(request)
            .timeout(const Duration(seconds: 10));
        return await http.Response.fromStream(streamed);
      });
      return access.statusCode >= 200 && access.statusCode < 300;
    } catch (e) {
      debugPrint('[API] unregisterDeviceToken error: $e');
      return false;
    }
  }

  /// Backend shapes we've seen:
  ///   { data: { id, items, ... } }
  ///   { data: { cart: { ... } } }
  ///   { cart: { ... } }
  ///   { id, items, ... }         (flat)
  /// Looks for any plausible session/cart-token field in the response.
  String? _pickToken(Map<String, dynamic>? json) {
    if (json == null) return null;
    const keys = [
      'cart_token',
      'cartToken',
      'token',
      'session_id',
      'sessionId',
      'sessionToken',
      'cart_id',
      'cartId',
    ];
    Map<String, dynamic>? data;
    final d = json['data'];
    if (d is Map<String, dynamic>) data = d;
    for (final k in keys) {
      final v = json[k] ?? data?[k];
      if (v is String && v.isNotEmpty) return v;
      if (v is num) return v.toString();
    }
    return null;
  }

  CartModel? _extractCart(Map<String, dynamic>? json) {
    if (json == null) return null;
    final candidates = <dynamic>[
      json['cart'],
      json['data'],
      (json['data'] is Map<String, dynamic>)
          ? (json['data'] as Map<String, dynamic>)['cart']
          : null,
      json,
    ];
    for (final c in candidates) {
      if (c is Map<String, dynamic> && c['id'] != null && c['items'] is List) {
        try {
          return CartModel.fromJson(c);
        } catch (e, st) {
          debugPrint('[API] !! CartModel.fromJson failed: $e\n$st');
        }
      }
    }
    return null;
  }

  // ===========================================================================
  // CUSTOMER ADDRESS BOOK APIs
  // ===========================================================================
  //
  // The address book is decoupled from the per-cart billing/shipping addresses
  // — it's the authenticated user's reusable list, persisted server-side in
  // the `addresses` table with `address_type = "customer_address"`.
  //
  // Backend contracts:
  //   GET    /api/shop/customer-addresses
  //   GET    /api/shop/customer-addresses/{id}
  //   POST   /api/shop/customer-address-add-updates
  //   PUT    /api/shop/customer-address-add-updates/{id}
  //   POST   /api/shop/customer-addresses/{id}/set-default
  //   DELETE /api/shop/customer-address-deletes/{id}
  //
  // All endpoints require auth — `_get`/`_post`/`_put`/`_delete` attach the
  // Bearer token automatically. Guests calling these will hit 401.

  /// Fetch the current customer's saved addresses, default first. Returns an
  /// empty list for guests or when the network is unreachable so the calling
  /// UI can fall back to the form gracefully.
  Future<List<SavedAddress>> getSavedAddresses() async {
    try {
      final response = await _get('$baseUrl/api/shop/customer-addresses');
      if (response.statusCode == 401 || response.statusCode == 403) {
        return const [];
      }
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        final List<dynamic> list;
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map<String, dynamic>) {
          // Some controllers wrap in { data: [...] }; tolerate both.
          final d = decoded['data'];
          list = d is List ? d : const [];
        } else {
          list = const [];
        }
        return list
            .whereType<Map<String, dynamic>>()
            .map(SavedAddress.fromJson)
            .where((a) => a.id > 0)
            .toList();
      }
      return const [];
    } catch (e) {
      debugPrint('[API] getSavedAddresses error: $e');
      return const [];
    }
  }

  /// Create a new saved address. Throws on non-2xx so callers can surface
  /// the error to the user (we don't want to silently fail a "Save" tap).
  Future<SavedAddress> createSavedAddress(SavedAddressInput input) async {
    final response = await _post(
      '$baseUrl/api/shop/customer-address-add-updates',
      body: input.toJson(),
    );
    return _parseSavedAddressResponse(response, 'Failed to save address');
  }

  /// Update an existing saved address. The backend expects all fields (it
  /// replaces the row), so the input payload mirrors the create body.
  Future<SavedAddress> updateSavedAddress(
    int id,
    SavedAddressInput input,
  ) async {
    final response = await _put(
      '$baseUrl/api/shop/customer-address-add-updates/$id',
      body: input.toJson(),
    );
    return _parseSavedAddressResponse(response, 'Failed to update address');
  }

  /// Mark a saved address as the customer's default. Demotes any previous
  /// default in the same call (server-side). Returns the updated row.
  Future<SavedAddress> setDefaultAddress(int id) async {
    final response = await _post(
      '$baseUrl/api/shop/customer-addresses/$id/set-default',
    );
    return _parseSavedAddressResponse(
      response,
      'Failed to set default address',
    );
  }

  /// Delete a saved address. Throws on non-2xx so the list screen can show
  /// the error rather than silently keep the row visible.
  Future<void> deleteSavedAddress(int id) async {
    final response = await _delete(
      '$baseUrl/api/shop/customer-address-deletes/$id',
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractMessage(response) ?? 'Failed to delete address');
    }
  }

  /// The create/update/set-default endpoints all return either `{message, data}`
  /// or the raw address object — handle both shapes so a future cleanup of
  /// the C# responses doesn't break the client.
  SavedAddress _parseSavedAddressResponse(
    http.Response response,
    String fallbackError,
  ) {
    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        response.body.isNotEmpty) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final raw = decoded['data'] is Map<String, dynamic>
            ? decoded['data'] as Map<String, dynamic>
            : decoded;
        return SavedAddress.fromJson(raw);
      }
    }
    throw Exception(_extractMessage(response) ?? fallbackError);
  }

  String? _extractMessage(http.Response response) {
    if (response.body.isEmpty) return null;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final m = decoded['message'] ?? decoded['error'];
        if (m is String && m.isNotEmpty) return m;
      }
    } catch (_) {}
    return null;
  }

  // ===========================================================================
  // CHECKOUT APIs
  // ===========================================================================
  //
  // The .NET BagistoApi exposes checkout under `/api/shop/checkout-*` as REST
  // controllers. The one exception is payment methods — those only exist on
  // the GraphQL surface, so we POST raw GraphQL-over-HTTP for those two calls
  // to avoid adding a graphql_flutter dependency.

  /// Storefront key required by the GraphQL endpoint (matches the value in
  /// BagistoApi `appsettings.json` → `App:StorefrontKey`). Read from
  /// `--dart-define=STOREFRONT_KEY=...` so each deployment uses its own.
  static String get _storefrontKey => ApiConfig.storefrontKey;

  /// Save billing (and optionally shipping) address for the current cart.
  ///
  /// Uses the GraphQL `createCheckoutAddress` mutation — same as the
  /// reference app — because BagistoApi's service layer looks up the cart by
  /// `X-Session-Token` (not the REST `X-Cart-Token`), and sending the whole
  /// flow through GraphQL keeps session identification consistent across all
  /// four steps.
  Future<void> saveCheckoutAddress(CheckoutAddressData data) async {
    // BagistoApi .NET schema (from GraphQL/Mutations/AllMutations.cs):
    //   checkoutAddress(input: CheckoutAddressInput!): CheckoutAddressResponse
    //   CheckoutAddressResponse { success, message, id, cartToken }
    // Note: flat result — no nested `checkoutAddress { ... }` wrapper. Input
    // field names come from the C# record: firstName, lastName, address1,
    // city, state, country, postcode, phone, email, useForShipping,
    // defaultAddress.
    final response = await _graphql(
      query: r'''
        mutation CheckoutAddress($input: CheckoutAddressInput!) {
          checkoutAddress(input: $input) {
            success
            message
            id
            cartToken
          }
        }
      ''',
      variables: {
        'input': {
          'firstName': data.firstName,
          'lastName': data.lastName,
          'address1': data.address,
          'city': data.city,
          'state': data.state,
          'country': data.country,
          'postcode': data.postcode,
          'phone': data.phone,
          'email': data.email,
          'useForShipping': data.useForShipping,
          'defaultAddress': false,
        },
      },
    );
    final payload =
        response['data']?['checkoutAddress'] as Map<String, dynamic>?;
    final ok = payload?['success'] as bool? ?? false;
    if (!ok) {
      throw Exception(
        (payload?['message'] as String?) ?? 'Failed to save address',
      );
    }
    // Backend returns the cart id as `cartToken` — persist it so the session
    // header on the next call identifies the same cart.
    final cartToken = payload?['cartToken'];
    if (cartToken is String && cartToken.isNotEmpty) {
      await _saveCartToken(cartToken);
    }
  }

  /// Fetch available shipping rates via the GraphQL `collectionShippingRates`
  /// query — rates only become available AFTER `saveCheckoutAddress` has
  /// persisted a destination on the cart.
  Future<List<ShippingMethod>> getShippingMethods() async {
    final response = await _graphql(
      query: r'''
        query CheckoutShippingRates {
          collectionShippingRates {
            id
            code
            label
            description
            method
            methodTitle
            price
            formattedPrice
            carrier
            carrierTitle
            deliveryHours
          }
        }
      ''',
    );
    final list =
        response['data']?['collectionShippingRates'] as List<dynamic>? ??
        const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ShippingMethod.fromJson)
        .where((m) => m.code.isNotEmpty)
        .toList();
  }

  /// Save the user's chosen shipping method. Schema:
  ///   checkoutShippingMethod(input: ShippingMethodInput!): SimpleIdResult
  ///   ShippingMethodInput { shipping_method: String }
  ///   SimpleIdResult { success, message, id }
  Future<void> saveShippingMethod(String code) async {
    final response = await _graphql(
      query: r'''
        mutation CheckoutShippingMethod($input: ShippingMethodInput!) {
          checkoutShippingMethod(input: $input) {
            success
            message
            id
          }
        }
      ''',
      variables: {
        'input': {'shipping_method': code},
      },
    );
    final payload =
        response['data']?['checkoutShippingMethod'] as Map<String, dynamic>?;
    final ok = payload?['success'] as bool? ?? false;
    if (!ok) {
      throw Exception(
        (payload?['message'] as String?) ?? 'Failed to save shipping method',
      );
    }
  }

  /// Fetch payment methods. No REST endpoint exists on BagistoApi for this,
  /// so we talk to the GraphQL endpoint directly.
  Future<List<PaymentMethod>> getPaymentMethods() async {
    final response = await _graphql(
      query: r'''
        query CheckoutPaymentMethods {
          collectionPaymentMethods {
            id
            method
            title
            description
            icon
            isAllowed
          }
        }
      ''',
    );
    final list =
        response['data']?['collectionPaymentMethods'] as List<dynamic>? ??
        const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(PaymentMethod.fromJson)
        .where((p) => p.isAllowed)
        .toList();
  }

  /// Save the user's chosen payment method. Schema:
  ///   checkoutPaymentMethod(input: PaymentMethodInput!): CheckoutPaymentResponse
  ///   PaymentMethodInput { payment_method: String }
  ///   CheckoutPaymentResponse { success, message, paymentGatewayUrl, paymentData }
  Future<void> savePaymentMethod(String method) async {
    final response = await _graphql(
      query: r'''
        mutation CheckoutPaymentMethod($input: PaymentMethodInput!) {
          checkoutPaymentMethod(input: $input) {
            success
            message
            paymentGatewayUrl
            paymentData
          }
        }
      ''',
      variables: {
        'input': {'payment_method': method},
      },
    );
    final payload =
        response['data']?['checkoutPaymentMethod'] as Map<String, dynamic>?;
    final ok = payload?['success'] as bool? ?? false;
    if (!ok) {
      final msg =
          (payload?['message'] as String?) ?? 'Failed to save payment method';
      throw Exception(msg);
    }
  }

  /// Fetch payment-gateway configuration (public keys, enabled flags) from
  /// the backend. Lets us swap Razorpay test↔live credentials in the DB
  /// without shipping a new app build.
  ///
  /// Backend contract:
  ///   GET /api/shop/payment-gateway-config
  ///   200 → { "razorpay": { "enabled": true, "keyId": "rzp_...", "currency": "INR" } }
  ///
  /// If the endpoint isn't deployed yet we return null (caller treats this
  /// as "online payment disabled" rather than throwing).
  Future<PaymentGatewayConfig?> getPaymentGatewayConfig() async {
    try {
      final response = await _get(
        '$baseUrl/api/shop/payment-gateway-config',
        headers: await _cartHeaders(),
      );
      if (response.statusCode == 404 || response.statusCode == 405) {
        debugPrint(
          '[API] Payment gateway config endpoint not found — falling back.',
        );
        return null;
      }
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return PaymentGatewayConfig.fromJson(json);
      }
      return null;
    } catch (e) {
      debugPrint('[API] getPaymentGatewayConfig failed: $e');
      return null;
    }
  }

  /// Ask the backend to create a server-side Razorpay Order for the current
  /// cart. The `orderId` it returns is what we pass into the Razorpay SDK so
  /// the signature verification step works.
  ///
  /// Backend contract:
  ///   POST /api/shop/payment/razorpay/create-order
  ///   Body: `{ "cartId": 123, "amount": 1500 }`
  ///   200 → { "orderId": "order_xyz", "amount": 10000, "currency": "INR", "keyId": "rzp_..." }
  ///
  /// Returns null if the endpoint isn't deployed so the caller can decide
  /// whether to fall back to an SDK-only flow (no signature verification).
  /// [preorderOnly] charges just the cart's pending preorder groups (phase 1
  /// of a two-phase checkout — preorder items are always paid online) rather
  /// than the whole cart.
  Future<RazorpayOrder?> createRazorpayOrder({
    required double amount,
    int? cartId,
    String currency = 'INR',
    bool preorderOnly = false,
  }) async {
    try {
      final body = await _withCartId(<String, dynamic>{
        'amount': amount,
        'currency': currency,
        if (cartId != null) 'cartId': cartId,
        'preorderOnly': preorderOnly,
      });
      final response = await _post(
        '$baseUrl/api/shop/payment/razorpay/create-order',
        headers: await _cartHeaders(),
        body: body,
      );
      if (response.statusCode == 404 || response.statusCode == 405) {
        debugPrint(
          '[API] Razorpay create-order endpoint not found — falling back.',
        );
        return null;
      }
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          response.body.isNotEmpty) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final order = RazorpayOrder.fromJson(json);
        if (order.orderId.isEmpty) return null;
        return order;
      }
      throw Exception(
        'Create Razorpay order failed: HTTP ${response.statusCode}',
      );
    } catch (e) {
      debugPrint('[API] createRazorpayOrder error: $e');
      rethrow;
    }
  }

  /// Verify a completed Razorpay payment on the server. Backend recomputes
  /// the HMAC-SHA256 signature over `{orderId}|{paymentId}` using the secret
  /// key and returns whether it matches. Do NOT place the order unless this
  /// returns true.
  ///
  /// Backend contract:
  ///   POST /api/shop/payment/razorpay/verify
  ///   Body: { "razorpayOrderId": "...", "razorpayPaymentId": "...", "razorpaySignature": "..." }
  ///   200 → { "verified": true }
  ///
  /// Returns null if the endpoint isn't deployed so the caller can decide
  /// whether to trust the SDK's success callback alone (dev-only mode).
  /// Returns true/false only when the server actually answered with a verdict.
  /// Returns null when the outcome is unknown (transport failure, timeout, or
  /// a non-2xx response after retries) — callers must NOT treat that as a
  /// failed payment, because PlaceOrderAsync re-verifies the signature
  /// server-side anyway. Each attempt uses its own HTTP client: a pooled
  /// keep-alive socket that went stale while the Razorpay sheet was open is
  /// exactly what makes a POST fail with "Connection closed before full header".
  Future<bool?> verifyRazorpayPayment(RazorpayPaymentDetails details) async {
    const url = '/api/shop/payment/razorpay/verify';
    final encoded = jsonEncode(details.toJson());
    final base = await _cartHeaders();
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final response = await auth.authenticatedRequest((authHeaders) async {
          final client = http.Client();
          try {
            return await client
                .post(Uri.parse('$baseUrl$url'),
                    headers: {...base, ...authHeaders}, body: encoded)
                .timeout(_requestTimeout);
          } finally {
            client.close();
          }
        });
        if (response.statusCode == 404 || response.statusCode == 405) {
          debugPrint('[API] Razorpay verify endpoint not found — falling back.');
          return null;
        }
        if (response.statusCode >= 200 && response.statusCode < 300 && response.body.isNotEmpty) {
          final json = jsonDecode(response.body) as Map<String, dynamic>;
          final data = json['data'] is Map<String, dynamic>
              ? json['data'] as Map<String, dynamic>
              : json;
          return (data['verified'] ?? data['success']) as bool? ?? false;
        }
        debugPrint('[API] verifyRazorpayPayment attempt $attempt got HTTP ${response.statusCode}');
      } catch (e) {
        debugPrint('[API] verifyRazorpayPayment attempt $attempt error: $e');
      }
      if (attempt < 3) await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
    }
    return null;
  }

  /// Places the regular-items order — phase 2 (or the only phase, for a
  /// cart that never had preorder items) of checkout. Schema:
  ///   checkoutOrder(input: PlaceOrderInput!): CheckoutOrderResponse
  ///   PlaceOrderInput { dummy: String, razorpayPaymentId, razorpayOrderId, razorpaySignature }
  ///   CheckoutOrderResponse { success, message, orders { id orderId orderIncrementId isPreorder grandTotal } }
  /// On success BagistoApi deactivates the cart, so we clear the cached cart
  /// token too.
  ///
  /// The backend rejects this call outright if the cart still contains any
  /// preorder items — those must go through [placePreorderOrders] first
  /// (preorder is online-only, so it can't share a COD payment with the
  /// regular portion). Always returns exactly one order.
  ///
  /// When [razorpayPayment] is provided the IDs are forwarded so the backend
  /// can link the payment transaction to the order row. Unknown fields on
  /// [PlaceOrderInput] are silently ignored by the GraphQL server.
  Future<List<PlacedOrder>> placeOrder({
    RazorpayPaymentDetails? razorpayPayment,
  }) async {
    final input = <String, dynamic>{
      if (razorpayPayment != null) ...razorpayPayment.toJson(),
    };
    final response = await _graphql(
      query: r'''
        mutation CheckoutOrder($input: PlaceOrderInput!) {
          checkoutOrder(input: $input) {
            success
            message
            orders {
              id
              orderId
              orderIncrementId
              isPreorder
              grandTotal
            }
          }
        }
      ''',
      variables: {'input': input},
    );
    final payload = response['data']?['checkoutOrder'] as Map<String, dynamic>?;
    if (payload == null) {
      throw Exception('Failed to place order');
    }
    final ok = payload['success'] as bool? ?? false;
    if (!ok) {
      throw Exception(
        (payload['message'] as String?) ?? 'Failed to place order',
      );
    }
    final message = payload['message'] as String?;
    final rawOrders = payload['orders'] as List<dynamic>? ?? const [];
    final orders = rawOrders
        .whereType<Map<String, dynamic>>()
        .map((o) => PlacedOrder.fromGraphqlOrder(o, message: message))
        .toList();
    if (orders.isEmpty) {
      throw Exception(message ?? 'Failed to place order');
    }
    await clearCartToken();
    return orders;
  }

  /// Places phase 1 of a two-phase checkout — every preorder group
  /// currently pending in the cart, paid for with a single combined online
  /// payment. See CheckoutService.PlacePreorderOrdersAsync on the API side.
  ///
  /// Unlike [placeOrder], this does NOT clear the cached cart token on
  /// success — the backend only removes the preorder items it just placed,
  /// leaving any regular items (and the cart itself) intact for a separate,
  /// later [placeOrder] call.
  Future<List<PlacedOrder>> placePreorderOrders({
    required RazorpayPaymentDetails razorpayPayment,
  }) async {
    final input = <String, dynamic>{...razorpayPayment.toJson()};
    final response = await _graphql(
      query: r'''
        mutation PlacePreorderOrders($input: PlaceOrderInput!) {
          placePreorderOrders(input: $input) {
            success
            message
            orders {
              id
              orderId
              orderIncrementId
              isPreorder
              grandTotal
            }
          }
        }
      ''',
      variables: {'input': input},
    );
    final payload =
        response['data']?['placePreorderOrders'] as Map<String, dynamic>?;
    if (payload == null) {
      throw Exception('Failed to place preorder items');
    }
    final ok = payload['success'] as bool? ?? false;
    if (!ok) {
      throw Exception(
        (payload['message'] as String?) ?? 'Failed to place preorder items',
      );
    }
    final message = payload['message'] as String?;
    final rawOrders = payload['orders'] as List<dynamic>? ?? const [];
    final orders = rawOrders
        .whereType<Map<String, dynamic>>()
        .map((o) => PlacedOrder.fromGraphqlOrder(o, message: message))
        .toList();
    if (orders.isEmpty) {
      throw Exception(message ?? 'Failed to place preorder items');
    }
    return orders;
  }

  // ===========================================================================
  // ORDER APIs
  // ===========================================================================

  /// Fetch all orders for the authenticated customer from the backend.
  /// Returns `null` when the user is not authenticated (401/403) so the
  /// caller can fall back to the local [OrderHistoryStorage] cache.
  /// Throws on unexpected server errors so the UI can show an error state.
  Future<List<OrderHistoryEntry>?> getCustomerOrders() async {
    final response = await _get('$baseUrl/api/shop/customer-orders');
    if (response.statusCode == 401 || response.statusCode == 403) {
      return null;
    }
    if (response.statusCode != 200 || response.body.isEmpty) {
      throw Exception('Failed to load orders (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    final List<dynamic> list;
    if (decoded is List) {
      list = decoded;
    } else if (decoded is Map<String, dynamic>) {
      final d = decoded['data'];
      list = d is List ? d : const [];
    } else {
      list = const [];
    }
    return list
        .whereType<Map<String, dynamic>>()
        .map(_orderEntryFromApi)
        .toList();
  }

  static OrderHistoryEntry _orderEntryFromApi(Map<String, dynamic> o) {
    final grandTotal = (o['grand_total'] as num?)?.toDouble() ?? 0;
    final subTotal = (o['sub_total'] as num?)?.toDouble() ?? 0;
    return OrderHistoryEntry(
      orderId: (o['id'] as num?)?.toInt(),
      incrementId: o['increment_id'] as String? ?? '',
      status: o['status'] as String? ?? 'pending',
      grandTotal: grandTotal,
      formattedGrandTotal: formatInr(grandTotal),
      subTotal: subTotal,
      formattedSubTotal: formatInr(subTotal),
      taxTotal: (o['tax_amount'] as num?)?.toDouble() ?? 0,
      discountAmount: (o['discount_amount'] as num?)?.toDouble() ?? 0,
      itemsCount: (o['total_item_count'] as num?)?.toInt() ?? 0,
      isPreorder: o['is_preorder'] as bool? ?? false,
      preorderDeliveryDate: DateTime.tryParse(
        o['preorder_delivery_date'] as String? ?? '',
      ),
      preorderSlotLabel: o['preorder_slot_label'] as String?,
      placedAt: () {
        final raw = (o['created_at'] as String?) ?? '';
        if (raw.isEmpty) return DateTime.now();
        final iso = raw.contains('T') ? raw : raw.replaceFirst(' ', 'T');
        final utc = iso.endsWith('Z') || iso.contains('+') ? iso : '${iso}Z';
        return DateTime.tryParse(utc)?.toLocal() ?? DateTime.now();
      }(),
      items: (o['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(
            (i) => OrderHistoryItem(
              id: (i['id'] as num?)?.toInt(),
              productId: (i['product_id'] as num?)?.toInt(),
              urlKey: i['url_key'] as String?,
              name: i['name'] as String? ?? '',
              quantity: (i['qty_ordered'] as num?)?.toInt() ?? 0,
              price: (i['price'] as num?)?.toDouble() ?? 0,
              total: (i['total'] as num?)?.toDouble() ?? 0,
              imageUrl: i['image_url'] as String?,
              qtyCanceled: (i['qty_canceled'] as num?)?.toInt() ?? 0,
            ),
          )
          .toList(),
      shippingMethodTitle: o['shipping_title'] as String?,
    );
  }

  /// Fetch full detail for one order, including its line items.
  /// Returns `null` when unauthenticated or the order isn't found.
  Future<OrderHistoryEntry?> getCustomerOrderDetail(int orderId) async {
    try {
      final response = await _get('$baseUrl/api/shop/customer-orders/$orderId');
      if (response.statusCode == 401 || response.statusCode == 403) {
        return null;
      }
      if (response.statusCode != 200 || response.body.isEmpty) return null;

      final o = jsonDecode(response.body) as Map<String, dynamic>;
      final grandTotal = (o['grand_total'] as num?)?.toDouble() ?? 0;
      final subTotal = (o['sub_total'] as num?)?.toDouble() ?? 0;

      final rawItems = o['items'] as List<dynamic>? ?? const [];
      final items = rawItems
          .whereType<Map<String, dynamic>>()
          .map(
            (i) => OrderHistoryItem(
              id: (i['id'] as num?)?.toInt(),
              productId: (i['product_id'] as num?)?.toInt(),
              urlKey: i['url_key'] as String?,
              name: i['name'] as String? ?? '',
              quantity: (i['qty_ordered'] as num?)?.toInt() ?? 0,
              price: (i['price'] as num?)?.toDouble() ?? 0,
              formattedPrice: formatInr((i['price'] as num?)?.toDouble() ?? 0),
              total: (i['total'] as num?)?.toDouble() ?? 0,
              formattedTotal: formatInr((i['total'] as num?)?.toDouble() ?? 0),
              imageUrl: i['image_url'] as String?,
              qtyCanceled: (i['qty_canceled'] as num?)?.toInt() ?? 0,
            ),
          )
          .toList();

      // Map the shipping address (fall back to billing if shipping absent)
      final rawAddr =
          (o['shipping_address'] ?? o['billing_address'])
              as Map<String, dynamic>?;
      OrderHistoryAddress? address;
      if (rawAddr != null) {
        final lines = rawAddr['address'];
        final addrStr = lines is List
            ? (lines).join(', ')
            : lines?.toString() ?? '';
        address = OrderHistoryAddress(
          fullName:
              '${rawAddr['first_name'] ?? ''} ${rawAddr['last_name'] ?? ''}'
                  .trim(),
          address: addrStr,
          city: rawAddr['city'] as String? ?? '',
          state: rawAddr['state'] as String? ?? '',
          country: rawAddr['country'] as String? ?? '',
          postcode: rawAddr['postcode'] as String? ?? '',
          phone: rawAddr['phone'] as String? ?? '',
          email: rawAddr['email'] as String? ?? '',
        );
      }

      final payment = o['payment'] as Map<String, dynamic>?;

      final shippingAmount = (o['shipping_amount'] as num?)?.toDouble() ?? 0;
      final extraChargesTotal =
          (o['extra_charges_total'] as num?)?.toDouble() ?? 0;
      final extraCharges = (o['extra_charges'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(
            (c) => OrderHistoryExtraCharge(
              id: (c['id'] as num?)?.toInt(),
              name: c['name'] as String? ?? '',
              chargeType: c['charge_type'] as String? ?? 'fixed',
              rate: (c['rate'] as num?)?.toDouble() ?? 0,
              amount: (c['amount'] as num?)?.toDouble() ?? 0,
              formattedAmount:
                  c['formatted_amount'] as String? ??
                  formatInr((c['amount'] as num?)?.toDouble() ?? 0),
            ),
          )
          .toList();

      return OrderHistoryEntry(
        orderId: (o['id'] as num?)?.toInt(),
        incrementId: o['increment_id'] as String? ?? '',
        status: o['status'] as String? ?? 'pending',
        grandTotal: grandTotal,
        formattedGrandTotal: formatInr(grandTotal),
        subTotal: subTotal,
        formattedSubTotal: formatInr(subTotal),
        taxTotal: (o['tax_amount'] as num?)?.toDouble() ?? 0,
        discountAmount: (o['discount_amount'] as num?)?.toDouble() ?? 0,
        shippingAmount: shippingAmount,
        formattedShippingAmount:
            o['formatted_shipping_amount'] as String? ??
            formatInr(shippingAmount),
        extraChargesTotal: extraChargesTotal,
        extraCharges: extraCharges,
        itemsCount: (o['total_item_count'] as num?)?.toInt() ?? 0,
        placedAt:
            DateTime.tryParse(o['created_at'] as String? ?? '')?.toLocal() ??
            DateTime.now(),
        items: items,
        address: address,
        shippingMethodTitle: o['shipping_title'] as String?,
        paymentMethodTitle: _resolvePaymentTitle(payment),
        paymentMethodCode: payment?['method'] as String?,
        deliveredAt: DateTime.tryParse(o['delivered_at'] as String? ?? '')?.toLocal(),
        refundWindowDays: (o['refund_window_days'] as num?)?.toInt(),
        isPreorder: o['is_preorder'] as bool? ?? false,
        preorderDeliveryDate: DateTime.tryParse(
          o['preorder_delivery_date'] as String? ?? '',
        )?.toLocal(),
        preorderSlotLabel: o['preorder_slot_label'] as String?,
      );
    } catch (e) {
      debugPrint('[API] getCustomerOrderDetail error: $e');
      return null;
    }
  }

  // ===========================================================================
  // NOTIFICATIONS
  // ===========================================================================

  /// In-app notification inbox for the logged-in customer (last 30 days,
  /// server-enforced — see ShopNotificationController). Returns an empty,
  /// zero-page result rather than throwing on failure, since the bell icon
  /// should degrade to an empty inbox, not crash the screen.
  Future<NotificationListResponse> getNotifications({
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _get(
        '$baseUrl/api/shop/notifications?page=$page&limit=$limit',
      );
      if (response.statusCode != 200) {
        return const NotificationListResponse(
          items: [],
          total: 0,
          currentPage: 1,
          lastPage: 1,
        );
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return NotificationListResponse.fromJson(json);
    } catch (e) {
      debugPrint('[API] getNotifications error: $e');
      return const NotificationListResponse(
        items: [],
        total: 0,
        currentPage: 1,
        lastPage: 1,
      );
    }
  }

  /// Unread count for the Home screen's bell-icon dot. Returns 0 (not an
  /// error state) on failure — a missed badge update is harmless, unlike
  /// crashing Home.
  Future<int> getUnreadNotificationCount() async {
    try {
      final response = await _get(
        '$baseUrl/api/shop/notifications/unread-count',
      );
      if (response.statusCode != 200) return 0;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final data = json['data'] as Map<String, dynamic>?;
      return (data?['unread'] as num?)?.toInt() ?? 0;
    } catch (e) {
      debugPrint('[API] getUnreadNotificationCount error: $e');
      return 0;
    }
  }

  /// Marks every unread personal notification as read — called when the
  /// inbox screen opens so the Home bell dot clears on the next visit.
  Future<bool> markNotificationsRead() async {
    try {
      final response = await _post('$baseUrl/api/shop/notifications/mark-read');
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('[API] markNotificationsRead error: $e');
      return false;
    }
  }

  // ===========================================================================
  // CANCEL / REFUND APIs
  // ===========================================================================

  /// Cancel a pending order. Returns (success, message) — on success the
  /// message is the server's guidance for this order (e.g. whether a refund
  /// request still needs to be submitted separately for a paid order); on
  /// failure it's the error to show.
  Future<(bool, String?)> cancelOrder(int orderId) async {
    try {
      final response = await _post(
        '$baseUrl/api/shop/cancel-order',
        body: {'orderId': orderId},
      );
      final decoded = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>?
          : null;
      if (response.statusCode == 200) {
        return (
          true,
          decoded?['message'] as String? ?? 'Order canceled successfully.',
        );
      }
      return (
        false,
        decoded?['message'] as String? ?? 'Failed to cancel order',
      );
    } catch (e) {
      debugPrint('[API] cancelOrder error: $e');
      return (false, 'An error occurred. Please try again.');
    }
  }

  /// Cancel specific item(s) within a still-pending order — not necessarily
  /// the whole order. [items] is `{orderItemId, qty}` pairs; send each
  /// item's full remaining quantity to cancel it entirely. Returns
  /// (success, message, orderFullyCanceled) — the last is true when every
  /// item ended up canceled, in which case the order itself is now
  /// "canceled" too.
  Future<(bool, String?, bool)> cancelOrderItems(
    int orderId,
    List<Map<String, dynamic>> items,
  ) async {
    try {
      final response = await _post(
        '$baseUrl/api/shop/cancel-order/items',
        body: {'orderId': orderId, 'items': items},
      );
      final decoded = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>?
          : null;
      if (response.statusCode == 200) {
        return (
          true,
          decoded?['message'] as String? ?? 'Item(s) canceled.',
          decoded?['orderFullyCanceled'] as bool? ?? false,
        );
      }
      return (
        false,
        decoded?['message'] as String? ?? 'Failed to cancel item(s)',
        false,
      );
    } catch (e) {
      debugPrint('[API] cancelOrderItems error: $e');
      return (false, 'An error occurred. Please try again.', false);
    }
  }

  /// Submit a refund request for an order.
  /// [items] is optional — null means refund the whole order.
  Future<(bool, String?)> requestRefund(
    int orderId,
    String reason, {
    List<Map<String, dynamic>>? items,
  }) async {
    try {
      final body = <String, dynamic>{'reason': reason};
      if (items != null) body['items'] = items;
      final response = await _post(
        '$baseUrl/api/v1/customer/orders/$orderId/refund-request',
        body: body,
      );
      if (response.statusCode == 200) return (true, null);
      final decoded = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>?
          : null;
      return (
        false,
        decoded?['message'] as String? ?? 'Failed to submit refund',
      );
    } catch (e) {
      debugPrint('[API] requestRefund error: $e');
      return (false, 'An error occurred. Please try again.');
    }
  }

  /// Get existing refund status for an order. Returns null if no refund exists.
  Future<Map<String, dynamic>?> getOrderRefund(int orderId) async {
    try {
      final response = await _get(
        '$baseUrl/api/v1/customer/orders/$orderId/refund',
      );
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return decoded['data'] as Map<String, dynamic>?;
      }
      return null;
    } catch (e) {
      debugPrint('[API] getOrderRefund error: $e');
      return null;
    }
  }

  // ===========================================================================
  // WISHLIST APIs
  // ===========================================================================

  /// Fetch all wishlist items for the authenticated customer.
  /// Returns an empty list for guests (401) or on transport error.
  Future<List<WishlistItem>> getWishlist() async {
    try {
      final response = await _get('$baseUrl/api/shop/wishlists');
      if (response.statusCode == 401 || response.statusCode == 403) {
        return const [];
      }
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        final List<dynamic> list;
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map<String, dynamic>) {
          final d = decoded['data'];
          list = d is List ? d : const [];
        } else {
          list = const [];
        }
        return list
            .whereType<Map<String, dynamic>>()
            .map(WishlistItem.fromJson)
            .toList();
      }
      return const [];
    } catch (e) {
      debugPrint('[API] getWishlist error: $e');
      return const [];
    }
  }

  /// Add a product to the authenticated customer's wishlist.
  /// Throws on non-2xx so the caller can surface the error.
  Future<void> addToWishlist(int productId) async {
    final response = await _post(
      '$baseUrl/api/shop/wishlists',
      body: {'productId': productId},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractMessage(response) ?? 'Failed to add to wishlist');
    }
  }

  /// Remove a wishlist item by its wishlist-row id (not the product id).
  /// Throws on non-2xx.
  Future<void> removeFromWishlist(int wishlistItemId) async {
    final response = await _delete(
      '$baseUrl/api/shop/wishlists/$wishlistItemId',
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        _extractMessage(response) ?? 'Failed to remove from wishlist',
      );
    }
  }

  /// Low-level GraphQL POST. Adds the storefront key + cart token headers
  /// and decodes the JSON envelope. The Bearer JWT is attached by [_post]
  /// via the auth interceptor — this layer only handles the cart-session
  /// headers GraphQL needs.
  Future<Map<String, dynamic>> _graphql({
    required String query,
    Map<String, dynamic>? variables,
  }) async {
    final headers = Map<String, String>.from(_headers);
    headers['X-STOREFRONT-KEY'] = _storefrontKey;
    final cartToken = await _getCartToken();
    if (cartToken != null && cartToken.isNotEmpty) {
      // BagistoApi's CheckoutService reads `X-Session-Token` to look up
      // the guest cart (see AllMutations.cs → checkoutAddress handler).
      // Send the same value under every header name we use for REST so
      // whichever the GraphQL middleware happens to read will match.
      headers[_cartTokenHeader] = cartToken;
      headers['X-Session-Token'] = cartToken;
      headers['x-session-token'] = cartToken;
    }
    final response = await _post(
      '$baseUrl/api/graphql',
      headers: headers,
      body: {'query': query, if (variables != null) 'variables': variables},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('GraphQL HTTP ${response.statusCode}');
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final errors = json['errors'];
    if (errors is List && errors.isNotEmpty) {
      final first = errors.first;
      final msg = (first is Map && first['message'] is String)
          ? first['message'] as String
          : 'GraphQL error';
      Fluttertoast.showToast(
        msg: 'Something went wrong, please try again later.!',
        toastLength: Toast.LENGTH_LONG,
        gravity: ToastGravity.BOTTOM,
        backgroundColor: const Color(0xFFD32F2F),
        textColor: const Color(0xFFFFFFFF),
        fontSize: 14.0,
      );
      throw Exception(msg);
    }
    return json;
  }

  // ===========================================================================
  // REVIEW APIs
  // ===========================================================================

  /// Fetch all reviews the authenticated customer has ever submitted, keyed
  /// by productId. One call covers all products — used to pre-fill the rate
  /// screen when re-ordering a previously reviewed product.
  Future<Map<int, CustomerOwnReview>> getCustomerOwnReviews() async {
    try {
      final response = await _get('$baseUrl/api/shop/customer-reviews');
      if (response.statusCode == 401 || response.statusCode == 403) return {};
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        final List<dynamic> list = decoded is List ? decoded : const [];
        final result = <int, CustomerOwnReview>{};
        for (final item in list.whereType<Map<String, dynamic>>()) {
          try {
            final r = CustomerOwnReview.fromJson(item);
            result[r.productId] = r;
          } catch (_) {}
        }
        return result;
      }
      return {};
    } catch (e) {
      debugPrint('[API] getCustomerOwnReviews error: $e');
      return {};
    }
  }

  /// Update an existing review (owner only). Used when the same product is
  /// ordered again — instead of blocking with "already reviewed", we let the
  /// customer update their previous rating.
  Future<void> updateProductReview({
    required int reviewId,
    required int rating,
    String? comment,
  }) async {
    final response = await _patch(
      '$baseUrl/api/shop/reviews/$reviewId',
      body: <String, dynamic>{
        'rating': rating,
        if (comment != null && comment.isNotEmpty) 'comment': comment,
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        _extractMessage(response) ??
            'Failed to update review (${response.statusCode})',
      );
    }
  }

  /// Check if the authenticated customer can review a product.
  /// Returns [ReviewEligibility] with canReview, alreadyReviewed flags.
  /// Returns null when unauthenticated.
  Future<ReviewEligibility?> checkReviewEligibility(int productId) async {
    try {
      final response = await _get(
        '$baseUrl/api/shop/reviews/eligibility?productId=$productId',
      );
      if (response.statusCode == 401 || response.statusCode == 403) return null;
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return ReviewEligibility.fromJson(json);
      }
      return null;
    } catch (e) {
      debugPrint('[API] checkReviewEligibility error: $e');
      return null;
    }
  }

  /// Submit a product review for a product the customer has purchased and received.
  /// Throws on failure (e.g. already reviewed, no completed order, server error).
  Future<void> submitProductReview({
    required int productId,
    required int rating,
    String? title,
    String? comment,
    String? name,
  }) async {
    final response = await _post(
      '$baseUrl/api/shop/reviews',
      body: {
        'productId': productId,
        'rating': rating,
        if (title != null && title.isNotEmpty) 'title': title,
        if (comment != null && comment.isNotEmpty) 'comment': comment,
        if (name != null && name.isNotEmpty) 'name': name,
      },
    );
    if (response.statusCode == 409) {
      throw const AlreadyReviewedException();
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        _extractMessage(response) ??
            'Failed to submit review (${response.statusCode})',
      );
    }
  }

  /// Fetch all approved reviews for a product by its numeric ID.
  Future<List<ProductReviewModel>> getProductReviews(int productId) async {
    try {
      final response = await _get(
        '$baseUrl/api/shop/reviews?product_id=$productId',
      );
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        final List<dynamic> list = decoded is List ? decoded : const [];
        return list
            .whereType<Map<String, dynamic>>()
            .map(ProductReviewModel.fromJson)
            .toList();
      }
      return const [];
    } catch (e) {
      debugPrint('[API] getProductReviews error: $e');
      return const [];
    }
  }

  static String? _resolvePaymentTitle(Map<String, dynamic>? payment) {
    if (payment == null) return null;
    final title = payment['method_title'] as String?;
    if (title != null && title.trim().isNotEmpty) return title.trim();
    return _formatPaymentMethod(payment['method'] as String?);
  }

  static String? _formatPaymentMethod(String? method) {
    if (method == null || method.trim().isEmpty) return null;
    return switch (method.toLowerCase().trim()) {
      'cashondelivery' || 'cash_on_delivery' => 'Cash on Delivery',
      'razorpay' => 'Razorpay (UPI / Card)',
      'upi' => 'UPI',
      'card' || 'creditcard' || 'credit_card' => 'Credit / Debit Card',
      'netbanking' || 'net_banking' => 'Net Banking',
      'wallet' => 'Wallet',
      'free' => 'Free',
      _ =>
        method
            .replaceAll('_', ' ')
            .split(' ')
            .map(
              (w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}',
            )
            .join(' '),
    };
  }

  Future<CartMutationResult> _parseCartMutation(
    http.Response response,
    String fallbackError,
  ) async {
    await _captureTokenFromResponse(response);
    Map<String, dynamic>? json;
    if (response.body.isNotEmpty) {
      try {
        json = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (kDebugMode && json != null) {
        debugPrint('[API] Mutation JSON keys: ${json.keys.toList()}');
        final data = json['data'];
        if (data is Map<String, dynamic>) {
          debugPrint('[API] Mutation data keys: ${data.keys.toList()}');
          for (final k in data.keys) {
            final v = data[k];
            if (v is String || v is num || v is bool) {
              debugPrint('[API]   data.$k = $v');
            }
          }
        }
      }
      final cart = _extractCart(json);
      // Only persist a token that the server explicitly ships in the response
      // body AND that looks like an HMAC session token (contains '.').
      // _captureTokenFromResponse() above already handles the X-Cart-Token
      // header. Never overwrite the header-derived HMAC token with a bare
      // numeric cart-id — the server's TryReadGuestCartToken rejects values
      // that lack the 'payload.signature' dot separator, which makes every
      // subsequent guest checkout call return "Cart not found".
      final pickedToken = _pickToken(json);
      if (pickedToken != null &&
          pickedToken.isNotEmpty &&
          pickedToken.contains('.')) {
        await _saveCartToken(pickedToken);
      }
      return CartMutationResult(
        message: (json?['message'] as String?) ?? 'Success',
        cart: cart,
      );
    }

    final message =
        (json?['message'] as String?) ??
        '$fallbackError (${response.statusCode})';
    throw Exception(message);
  }
}

// ---------------------------------------------------------------------------
// Review-related value types
// ---------------------------------------------------------------------------

class ReviewEligibility {
  final bool canReview;
  final bool alreadyReviewed;
  final int? existingReviewId;
  final bool hasCompletedOrder;

  const ReviewEligibility({
    required this.canReview,
    required this.alreadyReviewed,
    this.existingReviewId,
    required this.hasCompletedOrder,
  });

  factory ReviewEligibility.fromJson(Map<String, dynamic> json) {
    return ReviewEligibility(
      canReview: json['canReview'] as bool? ?? false,
      alreadyReviewed: json['alreadyReviewed'] as bool? ?? false,
      existingReviewId: (json['existingReviewId'] as num?)?.toInt(),
      hasCompletedOrder: json['hasCompletedOrder'] as bool? ?? false,
    );
  }
}

class AlreadyReviewedException implements Exception {
  const AlreadyReviewedException();
  @override
  String toString() => 'You have already reviewed this product.';
}

// ---------------------------------------------------------------------------
// Checkout settings
// ---------------------------------------------------------------------------

class CheckoutSettings {
  final double minimumOrderValue;

  const CheckoutSettings({required this.minimumOrderValue});

  static const CheckoutSettings zero = CheckoutSettings(minimumOrderValue: 0);

  bool get hasMinimum => minimumOrderValue > 0;

  bool isBelowMinimum(double cartTotal) =>
      hasMinimum && cartTotal < minimumOrderValue;

  double shortfall(double cartTotal) => hasMinimum
      ? (minimumOrderValue - cartTotal).clamp(0, double.infinity)
      : 0;
}

/// Result of [ApiService.getAreaGate] — whether to show [AreaSelectionScreen]
/// right now, and the area to silently apply instead when [shouldShow] is
/// false.
class AreaGateResult {
  final bool shouldShow;
  final int? areaId;
  final String? areaName;

  const AreaGateResult({
    required this.shouldShow,
    required this.areaId,
    required this.areaName,
  });
}

class CustomerOwnReview {
  final int id;
  final int productId;
  final int rating;
  final String? comment;
  final String? title;

  const CustomerOwnReview({
    required this.id,
    required this.productId,
    required this.rating,
    this.comment,
    this.title,
  });

  factory CustomerOwnReview.fromJson(Map<String, dynamic> json) {
    return CustomerOwnReview(
      id: (json['id'] as num).toInt(),
      productId: (json['product_id'] as num).toInt(),
      rating: (json['rating'] as num).toInt(),
      comment: json['comment'] as String?,
      title: json['title'] as String?,
    );
  }
}
