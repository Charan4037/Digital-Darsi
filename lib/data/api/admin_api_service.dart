import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../utils/constants/api_config.dart';
import '../../modules/admin/models/admin_models.dart';
import 'api_service.dart';
import 'auth_api_service.dart';

/// Thrown for 401/403 admin API responses — distinct from a generic
/// [Exception] so screens can tell "you don't have permission" apart from
/// a real network/server failure and show a fitting message instead of a
/// misleading "Something went wrong, Retry" state (retrying changes nothing
/// until a role grant changes).
class AdminAccessDeniedException implements Exception {
  final String message;
  AdminAccessDeniedException(this.message);
  @override
  String toString() => message;
}

/// Client for the live Admin Dashboard API (`Digital-Darsi-Apis`,
/// `Controllers/Admin/*`). Authorizes via the logged-in customer's own JWT
/// (see AdminBaseController.IsAdmin() — accepts a Bearer token carrying the
/// "admin" role claim) — no static admin key is sent or stored client-side.
///
/// Route note: three endpoint groups are deployed under different paths than
/// the original spec — `global-products`, `global-orders`, `global-categories`
/// instead of `products`/`orders`/`categories`. This service targets the
/// paths that are actually live, per the team's call to treat the deployment
/// as source of truth.
class AdminApiService {
  static String get baseUrl => ApiConfig.baseUrl;

  static final AdminApiService _instance = AdminApiService._internal();
  factory AdminApiService() => _instance;
  AdminApiService._internal() : auth = ApiService().auth;

  /// Reuses ApiService's AuthApiService instance so token refresh is
  /// single-flight across the whole app, not duplicated per service.
  final AuthApiService auth;

  final http.Client _client = http.Client();
  static const _requestTimeout = Duration(seconds: 30);

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Future<http.Response> _get(String url) async {
    if (kDebugMode) debugPrint('[AdminAPI] --> GET $url');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final merged = {..._headers, ...authHeaders};
      return _client.get(Uri.parse(url), headers: merged).timeout(_requestTimeout);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    return response;
  }

  Future<http.Response> _post(String url, {Object? body}) async {
    final encoded = body == null ? null : jsonEncode(body);
    if (kDebugMode) debugPrint('[AdminAPI] --> POST $url ${encoded ?? ''}');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final merged = {..._headers, ...authHeaders};
      return _client.post(Uri.parse(url), headers: merged, body: encoded).timeout(_requestTimeout);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    return response;
  }

  /// Sent as POST + `X-Http-Method-Override: PUT` — the shared IIS host's
  /// WebDAV module intercepts native PUT before ASP.NET Core sees it (same
  /// constraint as ApiService._put); `UseHttpMethodOverride()` is registered
  /// globally in Program.cs so this applies to admin routes too.
  Future<http.Response> _put(String url, {Object? body}) async {
    final encoded = body == null ? null : jsonEncode(body);
    if (kDebugMode) debugPrint('[AdminAPI] --> PUT $url ${encoded ?? ''}');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final merged = {..._headers, ...authHeaders, 'X-Http-Method-Override': 'PUT'};
      return _client.post(Uri.parse(url), headers: merged, body: encoded).timeout(_requestTimeout);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    return response;
  }

  Future<http.Response> _patch(String url, {Object? body}) async {
    final encoded = body == null ? null : jsonEncode(body);
    if (kDebugMode) debugPrint('[AdminAPI] --> PATCH $url ${encoded ?? ''}');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final merged = {..._headers, ...authHeaders};
      return _client.patch(Uri.parse(url), headers: merged, body: encoded).timeout(_requestTimeout);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    return response;
  }

  /// See [_put] — same POST + method-override workaround for DELETE.
  Future<http.Response> _delete(String url) async {
    if (kDebugMode) debugPrint('[AdminAPI] --> DELETE $url');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final merged = {..._headers, ...authHeaders, 'X-Http-Method-Override': 'DELETE'};
      return _client.post(Uri.parse(url), headers: merged).timeout(_requestTimeout);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    return response;
  }

  Map<String, dynamic> _decodeObject(http.Response response) =>
      jsonDecode(response.body) as Map<String, dynamic>;

  String _extractMessage(http.Response response, String fallback) {
    if (response.body.isEmpty) return fallback;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final m = decoded['message'];
        if (m is String && m.isNotEmpty) return m;
      }
    } catch (_) {}
    return fallback;
  }

  void _throwOnError(http.Response response, String fallback) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw AdminAccessDeniedException(_extractMessage(response, fallback));
    }
    throw Exception(_extractMessage(response, fallback));
  }

  String _qs(Map<String, dynamic> params) {
    final entries = params.entries
        .where((e) => e.value != null && e.value.toString().isNotEmpty)
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}');
    return entries.isEmpty ? '' : '?${entries.join('&')}';
  }

  // ===========================================================================
  // DASHBOARD
  // ===========================================================================

  Future<AdminDashboardData> getDashboard() async {
    final response = await _get('$baseUrl/api/v1/admin/dashboard');
    _throwOnError(response, 'Failed to load dashboard');
    final json = _decodeObject(response);
    return AdminDashboardData.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  // ===========================================================================
  // VENDORS
  // ===========================================================================

  Future<({List<AdminVendor> items, AdminPageMeta meta})> getVendors({
    int page = 1,
    int limit = 20,
    String? search,
    String? status,
  }) async {
    final url = '$baseUrl/api/v1/admin/vendors${_qs({
      'page': page,
      'limit': limit,
      'search': search,
      'status': status,
    })}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load vendors');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminVendor.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    return (items: items, meta: meta);
  }

  /// Lightweight vendor list for the product form's vendor picker — no
  /// product/order/revenue aggregates, so it's cheap to call every time the
  /// form opens (see AdminVendorsController.Lookup on the backend).
  /// Pass [categoryId] to narrow to vendors that actually sell in that
  /// category (or any of its subcategories) — used by the Products list's
  /// Vendor filter once a Category filter is also active.
  Future<List<AdminVendorOption>> getVendorOptions({bool activeOnly = true, int? categoryId}) async {
    final url = '$baseUrl/api/v1/admin/vendors/lookup${_qs({'activeOnly': activeOnly, 'categoryId': categoryId})}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load vendors');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminVendorOption.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminVendor> createVendor({
    required String name,
    String? nameTe,
    String? phone,
    String? address,
    required bool active,
    int sortOrder = 0,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/vendors', body: {
      'name': name,
      'nameTe': ?nameTe,
      'phone': ?phone,
      'address': ?address,
      'active': active,
      'sortOrder': sortOrder,
    });
    _throwOnError(response, 'Failed to create vendor');
    final json = _decodeObject(response);
    return AdminVendor.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// [sortOrder] — home-page priority; omit to leave it unchanged.
  Future<AdminVendor> updateVendor(
    int id, {
    required String name,
    String? nameTe,
    String? phone,
    String? address,
    required bool active,
    int? sortOrder,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/vendors/$id', body: {
      'name': name,
      'nameTe': nameTe ?? '',
      'phone': phone ?? '',
      'address': address ?? '',
      'active': active,
      'sortOrder': ?sortOrder,
    });
    _throwOnError(response, 'Failed to update vendor');
    final json = _decodeObject(response);
    return AdminVendor.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminVendorDetail> getVendorDetail(int id) async {
    final response = await _get('$baseUrl/api/v1/admin/vendors/$id');
    _throwOnError(response, 'Failed to load vendor');
    final json = _decodeObject(response);
    return AdminVendorDetail.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> updateVendorStatus(int id, bool active) async {
    final response = await _patch(
      '$baseUrl/api/v1/admin/vendors/$id/status',
      body: {'active': active},
    );
    _throwOnError(response, 'Failed to update vendor status');
    return _extractMessage(response, active ? 'Vendor activated' : 'Vendor deactivated');
  }

  Future<({List<AdminProduct> items, AdminPageMeta meta})> getVendorProducts(
    int vendorId, {
    int page = 1,
    int limit = 20,
    String? search,
    String? filter,
    int? categoryId,
  }) async {
    final url = '$baseUrl/api/v1/admin/vendors/$vendorId/products${_qs({
      'page': page,
      'limit': limit,
      'search': search,
      'filter': filter,
      'categoryId': categoryId,
    })}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load vendor products');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminProduct.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    return (items: items, meta: meta);
  }

  Future<String> updateVendorProductStatus(int vendorId, int productId, bool active) async {
    final response = await _patch(
      '$baseUrl/api/v1/admin/vendors/$vendorId/products/$productId/status',
      body: {'active': active},
    );
    _throwOnError(response, 'Failed to update product status');
    return _extractMessage(response, active ? 'Product activated' : 'Product deactivated');
  }

  Future<List<AdminCategory>> getVendorCategories(int vendorId) async {
    final response = await _get('$baseUrl/api/v1/admin/vendors/$vendorId/categories');
    _throwOnError(response, 'Failed to load categories');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminCategory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<({List<AdminOrder> items, AdminPageMeta meta})> getVendorOrders(
    int vendorId, {
    int page = 1,
    int limit = 20,
    String? status,
  }) async {
    final url = '$baseUrl/api/v1/admin/vendors/$vendorId/orders${_qs({
      'page': page,
      'limit': limit,
      'status': status,
    })}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load vendor orders');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminOrder.fromListJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    return (items: items, meta: meta);
  }

  /// Note: currently a backend stub — always returns an empty list with a
  /// zeroed summary regardless of real vendor activity. Not a wiring bug.
  Future<({
    List<AdminVendorTransaction> items,
    AdminPageMeta meta,
    AdminVendorTransactionSummary summary,
  })> getVendorTransactions(int vendorId, {int page = 1, int limit = 20}) async {
    final url = '$baseUrl/api/v1/admin/vendors/$vendorId/transactions${_qs({
      'page': page,
      'limit': limit,
    })}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load vendor transactions');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminVendorTransaction.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    final summary = AdminVendorTransactionSummary.fromJson(
      json['summary'] as Map<String, dynamic>? ?? const {},
    );
    return (items: items, meta: meta, summary: summary);
  }

  // ===========================================================================
  // GLOBAL PRODUCTS  (deployed at /admin/global-products, not /admin/products)
  // ===========================================================================

  Future<({List<AdminProduct> items, AdminPageMeta meta})> getProducts({
    int page = 1,
    int limit = 20,
    String? search,
    String? filter,
    int? categoryId,
    String? vendorName,
  }) async {
    final url = '$baseUrl/api/v1/admin/global-products${_qs({
      'page': page,
      'limit': limit,
      'search': search,
      'filter': filter,
      'categoryId': categoryId,
      'vendorName': vendorName,
    })}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load products');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminProduct.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    return (items: items, meta: meta);
  }

  Future<AdminProduct> createProduct({
    required String name,
    required String sku,
    required String vendorName,
    String? categoryName,
    int? categoryId,
    required double price,
    double? specialPrice,
    required int stockQty,
    required bool inStock,
    required bool active,
    String? shortDescription,
    String? description,
    String? nameTe,
    String? shortDescriptionTe,
    String? descriptionTe,
    int? minQty,
    int? maxQty,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/global-products', body: {
      'name': name,
      'sku': sku,
      'vendorName': vendorName,
      'categoryName': ?categoryName,
      'categoryId': ?categoryId,
      'price': price,
      'specialPrice': ?specialPrice,
      'stockQty': stockQty,
      'inStock': inStock,
      'active': active,
      'shortDescription': ?shortDescription,
      'description': ?description,
      'nameTe': ?nameTe,
      'shortDescriptionTe': ?shortDescriptionTe,
      'descriptionTe': ?descriptionTe,
      'minQty': ?minQty,
      'maxQty': ?maxQty,
    });
    _throwOnError(response, 'Failed to create product');
    final json = _decodeObject(response);
    return AdminProduct.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminProduct> updateProduct(
    int id, {
    required String name,
    required String sku,
    required String vendorName,
    String? categoryName,
    int? categoryId,
    required double price,
    double? specialPrice,
    required int stockQty,
    required bool inStock,
    required bool active,
    String? shortDescription,
    String? description,
    String? nameTe,
    String? shortDescriptionTe,
    String? descriptionTe,
    int? minQty,
    int? maxQty,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/global-products/$id', body: {
      'name': name,
      'sku': sku,
      'vendorName': vendorName,
      'categoryName': ?categoryName,
      'categoryId': ?categoryId,
      'price': price,
      'specialPrice': ?specialPrice,
      'stockQty': stockQty,
      'inStock': inStock,
      'active': active,
      // Sent even when empty — an explicit "" means "clear the field", not
      // "leave unchanged" (see AdminGlobalProductsController.Update()).
      'shortDescription': shortDescription ?? '',
      'description': description ?? '',
      // Telugu fields: sending "" (not omitting) means "clear it and fall
      // back to mirroring the English text" — same semantics as above.
      'nameTe': nameTe ?? '',
      'shortDescriptionTe': shortDescriptionTe ?? '',
      'descriptionTe': descriptionTe ?? '',
      'minQty': ?minQty,
      'maxQty': ?maxQty,
    });
    _throwOnError(response, 'Failed to update product');
    final json = _decodeObject(response);
    return AdminProduct.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> updateProductStatus(int id, bool active) async {
    final response = await _patch('$baseUrl/api/v1/admin/global-products/$id/status', body: {
      'active': active,
    });
    _throwOnError(response, 'Failed to update product status');
    return _extractMessage(response, active ? 'Product activated' : 'Product deactivated');
  }

  Future<String> deleteProduct(int id) async {
    final response = await _delete('$baseUrl/api/v1/admin/global-products/$id');
    _throwOnError(response, 'Failed to delete product');
    return _extractMessage(response, 'Product removed');
  }

  /// Full image gallery for a product, ordered primary-first.
  Future<List<AdminProductImage>> getProductImages(int productId) async {
    final response = await _get('$baseUrl/api/v1/admin/global-products/$productId/images');
    _throwOnError(response, 'Failed to load images');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminProductImage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Adds one image to the product's gallery — does not replace existing ones.
  Future<AdminProductImage> addProductImage(int productId, File imageFile) async {
    final url = '$baseUrl/api/v1/admin/global-products/$productId/images';
    if (kDebugMode) debugPrint('[AdminAPI] --> POST $url (multipart image)');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers.addAll(authHeaders);
      request.files.add(await http.MultipartFile.fromPath('image', imageFile.path));
      final streamed = await request.send().timeout(_requestTimeout);
      return http.Response.fromStream(streamed);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    _throwOnError(response, 'Failed to upload image');
    final json = _decodeObject(response);
    return AdminProductImage.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> setPrimaryProductImage(int productId, int imageId) async {
    final response = await _patch('$baseUrl/api/v1/admin/global-products/$productId/images/$imageId/set-primary');
    _throwOnError(response, 'Failed to update main image');
    return _extractMessage(response, 'Main image updated');
  }

  Future<String> deleteProductImage(int productId, int imageId) async {
    final response = await _delete('$baseUrl/api/v1/admin/global-products/$productId/images/$imageId');
    _throwOnError(response, 'Failed to remove image');
    return _extractMessage(response, 'Image removed');
  }

  // ===========================================================================
  // PRODUCT VARIANTS
  // ===========================================================================

  Future<List<AdminProductVariant>> getVariants(int productId) async {
    final response = await _get('$baseUrl/api/v1/admin/global-products/$productId/variants');
    _throwOnError(response, 'Failed to load variants');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminProductVariant.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminProductVariant> createVariant(
    int productId, {
    required String value,
    String? label,
    required double price,
    double? specialPrice,
    required int stockQty,
    required bool active,
    int? minQty,
    int? maxQty,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/global-products/$productId/variants', body: {
      'value': value,
      'label': ?label,
      'price': price,
      'specialPrice': ?specialPrice,
      'stockQty': stockQty,
      'active': active,
      'minQty': ?minQty,
      'maxQty': ?maxQty,
    });
    _throwOnError(response, 'Failed to add variant');
    final json = _decodeObject(response);
    return AdminProductVariant.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminProductVariant> updateVariant(
    int productId,
    int variantId, {
    required String value,
    String? label,
    required double price,
    double? specialPrice,
    required int stockQty,
    required bool active,
    int? minQty,
    int? maxQty,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/global-products/$productId/variants/$variantId', body: {
      'value': value,
      'label': ?label,
      'price': price,
      'specialPrice': ?specialPrice,
      'stockQty': stockQty,
      'active': active,
      'minQty': ?minQty,
      'maxQty': ?maxQty,
    });
    _throwOnError(response, 'Failed to update variant');
    final json = _decodeObject(response);
    return AdminProductVariant.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> deleteVariant(int productId, int variantId) async {
    final response = await _delete('$baseUrl/api/v1/admin/global-products/$productId/variants/$variantId');
    _throwOnError(response, 'Failed to remove variant');
    return _extractMessage(response, 'Variant removed');
  }

  // ===========================================================================
  // GLOBAL ORDERS  (deployed at /admin/global-orders, not /admin/orders)
  // ===========================================================================

  Future<({List<AdminOrder> items, AdminPageMeta meta})> getOrders({
    int page = 1,
    int limit = 20,
    String? search,
    String? status,
  }) async {
    final url = '$baseUrl/api/v1/admin/global-orders${_qs({
      'page': page,
      'limit': limit,
      'search': search,
      'status': status,
    })}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load orders');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminOrder.fromListJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    return (items: items, meta: meta);
  }

  Future<AdminOrder> getOrder(int id) async {
    final response = await _get('$baseUrl/api/v1/admin/global-orders/$id');
    _throwOnError(response, 'Failed to load order');
    final json = _decodeObject(response);
    return AdminOrder.fromDetailJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// [status] must be one of: processing, shipped, completed.
  Future<String> updateOrderStatus(int id, String status) async {
    final response = await _patch('$baseUrl/api/v1/admin/global-orders/$id/status', body: {
      'status': status,
    });
    _throwOnError(response, 'Failed to update order status');
    return _extractMessage(response, 'Status updated');
  }

  /// Admin-initiated cancel — only works while the order is still pending or
  /// processing (not yet shipped). Restores stock; does not touch refunds.
  Future<String> cancelOrder(int id) async {
    final response = await _post('$baseUrl/api/v1/admin/global-orders/$id/cancel');
    _throwOnError(response, 'Failed to cancel order');
    return _extractMessage(response, 'Order canceled');
  }

  /// Cancel specific item(s) within an order — not necessarily the whole
  /// order. [items] is `{orderItemId, qty}` pairs; send each item's full
  /// remaining quantity to cancel it entirely. Only works while the order is
  /// still pending or processing.
  Future<String> cancelOrderItems(int id, List<Map<String, dynamic>> items) async {
    final response = await _post('$baseUrl/api/v1/admin/global-orders/$id/cancel-items', body: {
      'items': items,
    });
    _throwOnError(response, 'Failed to cancel item(s)');
    return _extractMessage(response, 'Item(s) canceled');
  }

  // ===========================================================================
  // REFUNDS (customer refund requests — /admin/refunds, gated by the
  // "orders" permission, same as the order-management endpoints above)
  // ===========================================================================

  Future<({List<AdminRefund> items, AdminPageMeta meta})> getRefunds({
    String? state,
    int? orderId,
    int page = 1,
    int limit = 20,
  }) async {
    final url = '$baseUrl/api/v1/admin/refunds${_qs({
      'state': state,
      'orderId': orderId,
      'page': page,
      'limit': limit,
    })}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load refunds');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminRefund.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    return (items: items, meta: meta);
  }

  /// Approves the refund claim. [paymentCompleted] must reflect whether the
  /// money has actually been sent to the customer yet: `true` marks the
  /// refund paid out (state -> 'refunded') and closes its order; `false`
  /// marks it 'approved' — payment still owed — and neither closes the
  /// order nor touches its refunded totals until [markRefundPaid] is called
  /// later. This call never itself sends money — it only records what the
  /// admin confirms happened outside the app (bank transfer/UPI).
  Future<AdminRefund> approveRefund(int id, {required bool paymentCompleted}) async {
    final response = await _patch('$baseUrl/api/v1/admin/refunds/$id/approve', body: {
      'paymentCompleted': paymentCompleted,
    });
    _throwOnError(response, 'Failed to approve refund');
    final json = _decodeObject(response);
    return AdminRefund.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// Confirms payment for a refund that's 'approved' but was awaiting
  /// payment — marks it 'refunded' and closes its order.
  Future<AdminRefund> markRefundPaid(int id) async {
    final response = await _patch('$baseUrl/api/v1/admin/refunds/$id/mark-paid');
    _throwOnError(response, 'Failed to mark refund as paid');
    final json = _decodeObject(response);
    return AdminRefund.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminRefund> rejectRefund(int id, {String? reason}) async {
    final response = await _patch(
      '$baseUrl/api/v1/admin/refunds/$id/reject',
      body: reason == null || reason.isEmpty ? null : {'reason': reason},
    );
    _throwOnError(response, 'Failed to reject refund');
    final json = _decodeObject(response);
    return AdminRefund.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// Admin-initiated refund for an order — unlike [approveRefund], this
  /// creates a refund without needing a prior customer request. See
  /// [approveRefund] for what [paymentCompleted] controls. Refunds the whole
  /// order; throws with the server's message on failure — including the 409
  /// "a refund already exists for this order" case, which the caller should
  /// surface as-is.
  Future<String> createAdminRefund(int orderId, {required String reason, required bool paymentCompleted}) async {
    final response = await _post('$baseUrl/api/v1/admin/orders/$orderId/refund', body: {
      'reason': reason,
      'paymentCompleted': paymentCompleted,
    });
    _throwOnError(response, 'Failed to create refund');
    return _extractMessage(response, 'Refund created and processed');
  }

  // ===========================================================================
  // SETTINGS
  // ===========================================================================

  /// How many days after delivery "Request Refund"/"Issue Refund" stay
  /// available — see AccountService.GetRefundWindowDaysAsync on the API side.
  Future<int> getRefundWindowDays() async {
    final response = await _get('$baseUrl/api/v1/admin/settings/refund-window');
    _throwOnError(response, 'Failed to load refund window');
    final json = _decodeObject(response);
    return (json['data']?['days'] as num?)?.toInt() ?? 7;
  }

  Future<String> setRefundWindowDays(int days) async {
    final response = await _patch('$baseUrl/api/v1/admin/settings/refund-window', body: {
      'days': days,
    });
    _throwOnError(response, 'Failed to update refund window');
    return _extractMessage(response, 'Refund window updated');
  }

  /// Whether Cash on Delivery / online (Razorpay) payment are currently
  /// offered at checkout — see AdminPaymentSettingsController on the API
  /// side. `razorpayKeysConfigured` tells the screen whether it's safe to
  /// let the admin flip online payment on.
  Future<({bool codEnabled, bool onlineEnabled, bool razorpayKeysConfigured})> getPaymentMethodSettings() async {
    final response = await _get('$baseUrl/api/v1/admin/settings/payment/methods');
    _throwOnError(response, 'Failed to load payment settings');
    final data = _decodeObject(response)['data'] as Map<String, dynamic>? ?? const {};
    return (
      codEnabled: data['codEnabled'] as bool? ?? true,
      onlineEnabled: data['onlineEnabled'] as bool? ?? false,
      razorpayKeysConfigured: data['razorpayKeysConfigured'] as bool? ?? false,
    );
  }

  Future<String> setPaymentMethodSettings({required bool codEnabled, required bool onlineEnabled}) async {
    final response = await _patch('$baseUrl/api/v1/admin/settings/payment/methods', body: {
      'codEnabled': codEnabled,
      'onlineEnabled': onlineEnabled,
    });
    _throwOnError(response, 'Failed to update payment settings');
    return _extractMessage(response, 'Payment methods updated');
  }

  /// Razorpay credential status — the actual secret values are never
  /// returned by the server, only whether they're set.
  Future<({String keyId, bool hasSecret, bool hasWebhookSecret})> getRazorpayKeyStatus() async {
    final response = await _get('$baseUrl/api/v1/admin/settings/payment/razorpay-keys');
    _throwOnError(response, 'Failed to load Razorpay keys');
    final data = _decodeObject(response)['data'] as Map<String, dynamic>? ?? const {};
    return (
      keyId: (data['keyId'] as String?) ?? '',
      hasSecret: data['hasSecret'] as bool? ?? false,
      hasWebhookSecret: data['hasWebhookSecret'] as bool? ?? false,
    );
  }

  /// Blank [keySecret]/[webhookSecret] leave the previously saved value
  /// untouched — only pass them when the admin actually typed a new value.
  Future<String> setRazorpayKeys({required String keyId, String? keySecret, String? webhookSecret}) async {
    final response = await _patch('$baseUrl/api/v1/admin/settings/payment/razorpay-keys', body: {
      'keyId': keyId,
      if (keySecret != null && keySecret.isNotEmpty) 'keySecret': keySecret,
      if (webhookSecret != null && webhookSecret.isNotEmpty) 'webhookSecret': webhookSecret,
    });
    _throwOnError(response, 'Failed to update Razorpay keys');
    return _extractMessage(response, 'Razorpay credentials updated');
  }

  // ===========================================================================
  // GLOBAL CATEGORIES  (deployed at /admin/global-categories, not /admin/categories)
  // ===========================================================================

  Future<List<AdminCategory>> getCategories() async {
    final response = await _get('$baseUrl/api/v1/admin/global-categories');
    _throwOnError(response, 'Failed to load categories');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminCategory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminCategory> createCategory({
    required String name,
    required String slug,
    String? description,
    required bool active,
    int? parentId,
    String? nameTe,
    String? descriptionTe,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/global-categories', body: {
      'name': name,
      'slug': slug,
      'description': ?description,
      'active': active,
      'parentId': ?parentId,
      'nameTe': ?nameTe,
      'descriptionTe': ?descriptionTe,
    });
    _throwOnError(response, 'Failed to create category');
    final json = _decodeObject(response);
    return AdminCategory.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminCategory> updateCategory(
    int id, {
    required String name,
    required String slug,
    String? description,
    required bool active,
    int? parentId,
    String? nameTe,
    String? descriptionTe,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/global-categories/$id', body: {
      'name': name,
      'slug': slug,
      'description': ?description,
      'active': active,
      'parentId': ?parentId,
      'nameTe': nameTe ?? '',
      'descriptionTe': descriptionTe ?? '',
    });
    _throwOnError(response, 'Failed to update category');
    final json = _decodeObject(response);
    return AdminCategory.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// Uploads/replaces the category's logo or banner image. [kind] must be
  /// 'logo' or 'banner'. Returns the new absolute image URL.
  Future<String> uploadCategoryImage(int categoryId, String kind, File imageFile) async {
    final url = '$baseUrl/api/v1/admin/global-categories/$categoryId/$kind';
    if (kDebugMode) debugPrint('[AdminAPI] --> POST $url (multipart image)');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers.addAll(authHeaders);
      request.files.add(await http.MultipartFile.fromPath('file', imageFile.path));
      final streamed = await request.send().timeout(_requestTimeout);
      return http.Response.fromStream(streamed);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    _throwOnError(response, 'Failed to upload $kind');
    final data = _decodeObject(response);
    return data['url'] as String? ?? '';
  }

  Future<String> deleteCategoryImage(int categoryId, String kind) async {
    final response = await _delete('$baseUrl/api/v1/admin/global-categories/$categoryId/$kind');
    _throwOnError(response, 'Failed to remove $kind');
    return _extractMessage(response, '${kind[0].toUpperCase()}${kind.substring(1)} removed');
  }

  /// Bulk-updates the display position of several sibling categories at
  /// once — used for the reorder arrows on the Categories screen (same
  /// pattern as [reorderBanners]).
  Future<String> reorderCategories(List<({int id, int position})> items) async {
    final response = await _patch('$baseUrl/api/v1/admin/global-categories/reorder',
        body: items.map((e) => {'id': e.id, 'position': e.position}).toList());
    _throwOnError(response, 'Failed to reorder categories');
    return _extractMessage(response, 'Sort order updated');
  }

  Future<String> updateCategoryStatus(int id, bool active) async {
    final response = await _patch('$baseUrl/api/v1/admin/global-categories/$id/status', body: {
      'active': active,
    });
    _throwOnError(response, 'Failed to update category status');
    return _extractMessage(response, active ? 'Category is now Active' : 'Category is now Inactive');
  }

  /// Throws with the server's message on failure — including the 409
  /// "N products in this category" case, which the caller should surface
  /// as-is rather than a generic error.
  Future<String> deleteCategory(int id) async {
    final response = await _delete('$baseUrl/api/v1/admin/global-categories/$id');
    _throwOnError(response, 'Failed to delete category');
    return _extractMessage(response, 'Category deleted');
  }

  // ===========================================================================
  // BANNERS (homepage promotional carousels — /admin/banners)
  // ===========================================================================

  Future<List<AdminBanner>> getBanners({String? siteKey}) async {
    final url = '$baseUrl/api/v1/admin/banners${_qs({'siteKey': siteKey})}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load banners');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminBanner.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminBanner> createBanner({
    required String siteKey,
    required File imageFile,
    String? title,
    String? subtitle,
    String? linkUrl,
    int sortOrder = 0,
  }) async {
    final url = '$baseUrl/api/v1/admin/banners';
    if (kDebugMode) debugPrint('[AdminAPI] --> POST $url (multipart banner)');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers.addAll(authHeaders);
      request.fields['siteKey'] = siteKey;
      if (title != null) request.fields['title'] = title;
      if (subtitle != null) request.fields['subtitle'] = subtitle;
      if (linkUrl != null) request.fields['linkUrl'] = linkUrl;
      request.fields['sortOrder'] = '$sortOrder';
      request.files.add(await http.MultipartFile.fromPath('image', imageFile.path));
      final streamed = await request.send().timeout(_requestTimeout);
      return http.Response.fromStream(streamed);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    _throwOnError(response, 'Failed to create banner');
    final json = _decodeObject(response);
    return AdminBanner.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// [imageFile] is optional — omit to keep the current image while changing
  /// only text/order/site.
  Future<AdminBanner> updateBanner(
    int id, {
    String? siteKey,
    File? imageFile,
    String? title,
    String? subtitle,
    String? linkUrl,
    int? sortOrder,
  }) async {
    final url = '$baseUrl/api/v1/admin/banners/$id';
    if (kDebugMode) debugPrint('[AdminAPI] --> PUT $url (multipart banner)');
    final response = await auth.authenticatedRequest((authHeaders) async {
      final request = http.MultipartRequest('PUT', Uri.parse(url));
      request.headers.addAll(authHeaders);
      request.headers['X-Http-Method-Override'] = 'PUT';
      if (siteKey != null) request.fields['siteKey'] = siteKey;
      if (title != null) request.fields['title'] = title;
      if (subtitle != null) request.fields['subtitle'] = subtitle;
      if (linkUrl != null) request.fields['linkUrl'] = linkUrl;
      if (sortOrder != null) request.fields['sortOrder'] = '$sortOrder';
      if (imageFile != null) {
        request.files.add(await http.MultipartFile.fromPath('image', imageFile.path));
      }
      final streamed = await request.send().timeout(_requestTimeout);
      return http.Response.fromStream(streamed);
    });
    if (kDebugMode) debugPrint('[AdminAPI] <-- ${response.statusCode} $url');
    _throwOnError(response, 'Failed to update banner');
    final json = _decodeObject(response);
    return AdminBanner.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> reorderBanners(List<({int id, int sortOrder})> items) async {
    final response = await _patch('$baseUrl/api/v1/admin/banners/reorder',
        body: items.map((e) => {'id': e.id, 'sortOrder': e.sortOrder}).toList());
    _throwOnError(response, 'Failed to reorder banners');
    return _extractMessage(response, 'Sort order updated');
  }

  Future<String> deleteBanner(int id) async {
    final response = await _delete('$baseUrl/api/v1/admin/banners/$id');
    _throwOnError(response, 'Failed to delete banner');
    return _extractMessage(response, 'Banner deleted');
  }

  // ===========================================================================
  // SERVICE AREAS (delivery pincode allowlist — /admin/service-areas)
  // ===========================================================================

  Future<List<AdminServiceablePincode>> getServiceAreas() async {
    final response = await _get('$baseUrl/api/v1/admin/service-areas');
    _throwOnError(response, 'Failed to load service areas');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminServiceablePincode.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminServiceablePincode> createServiceArea({
    required String pincode,
    required String town,
    String? district,
    String? postalDivision,
    bool active = true,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/service-areas', body: {
      'pincode': pincode,
      'town': town,
      'district': ?district,
      'postalDivision': ?postalDivision,
      'active': active,
    });
    _throwOnError(response, 'Failed to add pincode');
    final json = _decodeObject(response);
    return AdminServiceablePincode.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminServiceablePincode> updateServiceArea(
    int id, {
    required String pincode,
    required String town,
    String? district,
    String? postalDivision,
    bool active = true,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/service-areas/$id', body: {
      'pincode': pincode,
      'town': town,
      'district': ?district,
      'postalDivision': ?postalDivision,
      'active': active,
    });
    _throwOnError(response, 'Failed to update pincode');
    final json = _decodeObject(response);
    return AdminServiceablePincode.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> setServiceAreaStatus(int id, bool active) async {
    final response = await _patch('$baseUrl/api/v1/admin/service-areas/$id/status', body: {
      'active': active,
    });
    _throwOnError(response, 'Failed to update status');
    return _extractMessage(response, 'Status updated');
  }

  Future<String> deleteServiceArea(int id) async {
    final response = await _delete('$baseUrl/api/v1/admin/service-areas/$id');
    _throwOnError(response, 'Failed to delete pincode');
    return _extractMessage(response, 'Pincode removed');
  }

  // ===========================================================================
  // EXTRA CHARGES (cart-wide fees — /admin/extra-charges)
  // ===========================================================================

  Future<List<AdminExtraCharge>> getExtraCharges() async {
    final response = await _get('$baseUrl/api/v1/admin/extra-charges');
    _throwOnError(response, 'Failed to load extra charges');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminExtraCharge.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminExtraCharge> createExtraCharge({
    required String name,
    required String chargeType,
    required double amount,
    int? categoryId,
    int sortOrder = 0,
    bool active = true,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/extra-charges', body: {
      'name': name,
      'chargeType': chargeType,
      'amount': amount,
      'categoryId': ?categoryId,
      'sortOrder': sortOrder,
      'active': active,
    });
    _throwOnError(response, 'Failed to add charge');
    final json = _decodeObject(response);
    return AdminExtraCharge.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// Adds the same charge scoped to several categories at once — one
  /// independent charge row per category id, each editable/deletable on its
  /// own afterwards. Returns all the created rows.
  Future<List<AdminExtraCharge>> createExtraChargesBulk({
    required String name,
    required String chargeType,
    required double amount,
    required List<int> categoryIds,
    int sortOrder = 0,
    bool active = true,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/extra-charges/bulk', body: {
      'name': name,
      'chargeType': chargeType,
      'amount': amount,
      'categoryIds': categoryIds,
      'sortOrder': sortOrder,
      'active': active,
    });
    _throwOnError(response, 'Failed to add charges');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminExtraCharge.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Extends an existing bulk-created charge group with more categories,
  /// copying the group's shared name/type/amount onto each new row.
  Future<List<AdminExtraCharge>> addCategoriesToExtraChargeGroup(
    String groupId,
    List<int> categoryIds,
  ) async {
    final response = await _post('$baseUrl/api/v1/admin/extra-charges/groups/$groupId/categories', body: {
      'categoryIds': categoryIds,
    });
    _throwOnError(response, 'Failed to add categories');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminExtraCharge.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminExtraCharge> updateExtraCharge(
    int id, {
    required String name,
    required String chargeType,
    required double amount,
    int? categoryId,
    int sortOrder = 0,
    bool active = true,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/extra-charges/$id', body: {
      'name': name,
      'chargeType': chargeType,
      'amount': amount,
      'categoryId': ?categoryId,
      'sortOrder': sortOrder,
      'active': active,
    });
    _throwOnError(response, 'Failed to update charge');
    final json = _decodeObject(response);
    return AdminExtraCharge.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> setExtraChargeStatus(int id, bool active) async {
    final response = await _patch('$baseUrl/api/v1/admin/extra-charges/$id/status', body: {
      'active': active,
    });
    _throwOnError(response, 'Failed to update status');
    return _extractMessage(response, 'Status updated');
  }

  Future<String> deleteExtraCharge(int id) async {
    final response = await _delete('$baseUrl/api/v1/admin/extra-charges/$id');
    _throwOnError(response, 'Failed to delete charge');
    return _extractMessage(response, 'Charge removed');
  }

  // ===========================================================================
  // DELIVERY TYPES (checkout shipping tiers — /admin/delivery-types)
  // ===========================================================================

  Future<List<AdminDeliveryType>> getDeliveryTypes() async {
    final response = await _get('$baseUrl/api/v1/admin/delivery-types');
    _throwOnError(response, 'Failed to load delivery types');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminDeliveryType.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminDeliveryType> createDeliveryType({
    required String code,
    required String name,
    String? description,
    required double price,
    required int deliveryHours,
    int sortOrder = 0,
    bool active = true,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/delivery-types', body: {
      'code': code,
      'name': name,
      'description': ?description,
      'price': price,
      'deliveryHours': deliveryHours,
      'sortOrder': sortOrder,
      'active': active,
    });
    _throwOnError(response, 'Failed to add delivery type');
    final json = _decodeObject(response);
    return AdminDeliveryType.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminDeliveryType> updateDeliveryType(
    int id, {
    required String code,
    required String name,
    String? description,
    required double price,
    required int deliveryHours,
    int sortOrder = 0,
    bool active = true,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/delivery-types/$id', body: {
      'code': code,
      'name': name,
      'description': ?description,
      'price': price,
      'deliveryHours': deliveryHours,
      'sortOrder': sortOrder,
      'active': active,
    });
    _throwOnError(response, 'Failed to update delivery type');
    final json = _decodeObject(response);
    return AdminDeliveryType.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> setDeliveryTypeStatus(int id, bool active) async {
    final response = await _patch('$baseUrl/api/v1/admin/delivery-types/$id/status', body: {
      'active': active,
    });
    _throwOnError(response, 'Failed to update status');
    return _extractMessage(response, 'Status updated');
  }

  Future<String> deleteDeliveryType(int id) async {
    final response = await _delete('$baseUrl/api/v1/admin/delivery-types/$id');
    _throwOnError(response, 'Failed to delete delivery type');
    return _extractMessage(response, 'Delivery type removed');
  }

  Future<AdminDeliveryTypeCategoryPrice> createDeliveryTypeCategoryPrice(
    int deliveryTypeId, {
    required int categoryId,
    required double price,
    bool active = true,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/delivery-types/$deliveryTypeId/category-prices', body: {
      'categoryId': categoryId,
      'price': price,
      'active': active,
    });
    _throwOnError(response, 'Failed to add category price');
    final json = _decodeObject(response);
    return AdminDeliveryTypeCategoryPrice.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// Adds the same price override to several categories at once for a tier.
  /// Categories that already have an override for this tier are skipped
  /// (not overwritten) — `skipped` names which ones, so the caller can tell
  /// the admin to edit those individually instead.
  Future<({List<AdminDeliveryTypeCategoryPrice> created, List<(int categoryId, String categoryName)> skipped})>
      createDeliveryTypeCategoryPricesBulk(
    int deliveryTypeId, {
    required List<int> categoryIds,
    required double price,
    bool active = true,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/delivery-types/$deliveryTypeId/category-prices/bulk', body: {
      'categoryIds': categoryIds,
      'price': price,
      'active': active,
    });
    _throwOnError(response, 'Failed to add category prices');
    final json = _decodeObject(response);
    final created = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminDeliveryTypeCategoryPrice.fromJson(e as Map<String, dynamic>))
        .toList();
    final skipped = (json['skipped'] as List<dynamic>? ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .map((e) => (
              (e['categoryId'] as num).toInt(),
              e['categoryName'] as String? ?? '',
            ))
        .toList();
    return (created: created, skipped: skipped);
  }

  /// Extends an existing bulk-created price-override group with more
  /// categories, copying the group's shared price onto each new row.
  /// Categories that already have any override for this tier are skipped,
  /// same rule as [createDeliveryTypeCategoryPricesBulk].
  Future<({List<AdminDeliveryTypeCategoryPrice> created, List<(int categoryId, String categoryName)> skipped})>
      addCategoriesToDeliveryTypePriceGroup(
    int deliveryTypeId,
    String groupId,
    List<int> categoryIds,
  ) async {
    final response = await _post(
      '$baseUrl/api/v1/admin/delivery-types/$deliveryTypeId/category-prices/groups/$groupId/categories',
      body: {'categoryIds': categoryIds},
    );
    _throwOnError(response, 'Failed to add categories');
    final json = _decodeObject(response);
    final created = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminDeliveryTypeCategoryPrice.fromJson(e as Map<String, dynamic>))
        .toList();
    final skipped = (json['skipped'] as List<dynamic>? ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .map((e) => (
              (e['categoryId'] as num).toInt(),
              e['categoryName'] as String? ?? '',
            ))
        .toList();
    return (created: created, skipped: skipped);
  }

  Future<AdminDeliveryTypeCategoryPrice> updateDeliveryTypeCategoryPrice(
    int deliveryTypeId,
    int id, {
    required int categoryId,
    required double price,
    bool active = true,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/delivery-types/$deliveryTypeId/category-prices/$id', body: {
      'categoryId': categoryId,
      'price': price,
      'active': active,
    });
    _throwOnError(response, 'Failed to update category price');
    final json = _decodeObject(response);
    return AdminDeliveryTypeCategoryPrice.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<String> setDeliveryTypeCategoryPriceStatus(int deliveryTypeId, int id, bool active) async {
    final response = await _patch('$baseUrl/api/v1/admin/delivery-types/$deliveryTypeId/category-prices/$id/status', body: {
      'active': active,
    });
    _throwOnError(response, 'Failed to update status');
    return _extractMessage(response, 'Status updated');
  }

  Future<String> deleteDeliveryTypeCategoryPrice(int deliveryTypeId, int id) async {
    final response = await _delete('$baseUrl/api/v1/admin/delivery-types/$deliveryTypeId/category-prices/$id');
    _throwOnError(response, 'Failed to delete category price');
    return _extractMessage(response, 'Category price removed');
  }

  // ===========================================================================
  // CUSTOMERS
  // ===========================================================================

  Future<({List<AdminCustomer> items, AdminPageMeta meta})> getCustomers({
    int page = 1,
    int limit = 20,
    String? search,
    String? status,
  }) async {
    final url = '$baseUrl/api/v1/admin/customers${_qs({
      'page': page,
      'limit': limit,
      'search': search,
      'status': status,
    })}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load customers');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminCustomer.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    return (items: items, meta: meta);
  }

  Future<String> updateCustomerStatus(int id, bool active) async {
    final response = await _patch('$baseUrl/api/v1/admin/customers/$id/status', body: {
      'active': active,
    });
    _throwOnError(response, 'Failed to update customer status');
    return _extractMessage(response, active ? 'Customer enabled' : 'Customer suspended');
  }

  // ===========================================================================
  // GLOBAL TRANSACTIONS
  // ===========================================================================

  Future<({
    List<AdminTransaction> items,
    AdminPageMeta meta,
    AdminTransactionSummary summary,
  })> getTransactions({int page = 1, int limit = 20}) async {
    final url = '$baseUrl/api/v1/admin/transactions${_qs({'page': page, 'limit': limit})}';
    final response = await _get(url);
    _throwOnError(response, 'Failed to load transactions');
    final json = _decodeObject(response);
    final items = (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminTransaction.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = AdminPageMeta.fromJson(json['meta'] as Map<String, dynamic>? ?? const {});
    final summary = AdminTransactionSummary.fromJson(json['summary'] as Map<String, dynamic>? ?? const {});
    return (items: items, meta: meta, summary: summary);
  }

  // ===========================================================================
  // ROLES & PERMISSIONS
  // ===========================================================================

  Future<List<AdminRole>> getRoles() async {
    final response = await _get('$baseUrl/api/v1/admin/roles');
    _throwOnError(response, 'Failed to load roles');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminRole.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<AdminPermission>> getPermissionCatalog() async {
    final response = await _get('$baseUrl/api/v1/admin/roles/permissions');
    _throwOnError(response, 'Failed to load permissions');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminPermission.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AdminRoleDetail> getRole(int id) async {
    final response = await _get('$baseUrl/api/v1/admin/roles/$id');
    _throwOnError(response, 'Failed to load role');
    final json = _decodeObject(response);
    return AdminRoleDetail.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminRoleDetail> createRole({
    required String name,
    String? description,
    required List<AdminPermissionGrant> permissions,
  }) async {
    final response = await _post('$baseUrl/api/v1/admin/roles', body: {
      'name': name,
      'description': ?description,
      'permissions': permissions.map((p) => p.toJson()).toList(),
    });
    _throwOnError(response, 'Failed to create role');
    final json = _decodeObject(response);
    return AdminRoleDetail.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  Future<AdminRoleDetail> updateRole(
    int id, {
    required String name,
    String? description,
    required List<AdminPermissionGrant> permissions,
  }) async {
    final response = await _put('$baseUrl/api/v1/admin/roles/$id', body: {
      'name': name,
      'description': ?description,
      'permissions': permissions.map((p) => p.toJson()).toList(),
    });
    _throwOnError(response, 'Failed to update role');
    final json = _decodeObject(response);
    return AdminRoleDetail.fromJson(json['data'] as Map<String, dynamic>? ?? const {});
  }

  /// Throws with the server's message on failure — including the 409
  /// "still assigned to admin users" case, which the caller should surface
  /// as-is rather than a generic error.
  Future<String> deleteRole(int id) async {
    final response = await _delete('$baseUrl/api/v1/admin/roles/$id');
    _throwOnError(response, 'Failed to delete role');
    return _extractMessage(response, 'Role deleted');
  }

  /// The caller's own resolved `{featureKey: {canRead, canWrite}}` map —
  /// used only to decide which Quick Actions tiles to show. The server
  /// remains the sole enforcement authority on every actual request.
  Future<Map<String, ({bool canRead, bool canWrite})>> getMyPermissions() async {
    final response = await _get('$baseUrl/api/v1/admin/me/permissions');
    _throwOnError(response, 'Failed to load permissions');
    final json = _decodeObject(response);
    final data = json['data'] as Map<String, dynamic>? ?? const {};
    return data.map((key, value) {
      final flags = value as Map<String, dynamic>;
      return MapEntry(key, (canRead: flags['canRead'] as bool? ?? false, canWrite: flags['canWrite'] as bool? ?? false));
    });
  }

  /// The caller's own role name/slug (e.g. "Data Evaluator") — same backend
  /// response as [getMyPermissions], fetched separately so callers that only
  /// need the permission map (the vast majority) aren't forced to also
  /// thread a role object through. Returns null for the X-Admin-Key bypass
  /// path (no customer, so no role) or if the caller isn't an admin at all.
  Future<({String name, String slug})?> getMyRole() async {
    final response = await _get('$baseUrl/api/v1/admin/me/permissions');
    _throwOnError(response, 'Failed to load role');
    final json = _decodeObject(response);
    final role = json['role'] as Map<String, dynamic>?;
    if (role == null) return null;
    return (name: role['name'] as String? ?? '', slug: role['slug'] as String? ?? '');
  }

  // ===========================================================================
  // PUSH NOTIFICATION DEVICE TOKENS (admin/staff devices)
  // ===========================================================================
  //
  // Separate from ApiService.registerDeviceToken/unregisterDeviceToken (the
  // customer-side registry) — this targets `admin_device_tokens` so the
  // device also receives staff broadcasts (order-placed alerts to every
  // Admin/Super Admin — see NotificationService.SendToAdminsAsync on the
  // backend). Same auth as every other AdminApiService call: the caller's
  // own customer JWT, checked server-side for a `customer_admins` row.

  /// Register or refresh the calling admin's FCM token. Idempotent on the
  /// server; returns false (not thrown) on failure since push registration
  /// is non-critical and callers should not crash on it.
  Future<bool> registerDeviceToken({
    required String token,
    Map<String, dynamic>? extra,
  }) async {
    try {
      final response = await _post(
        '$baseUrl/api/v1/admin/devices',
        body: <String, dynamic>{'token': token, if (extra != null) ...extra},
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      if (kDebugMode) debugPrint('[AdminAPI] registerDeviceToken error: $e');
      return false;
    }
  }

  /// Drop the admin device token server-side (called on logout / demotion).
  Future<bool> unregisterDeviceToken({required String token}) async {
    try {
      final response = await auth.authenticatedRequest((authHeaders) async {
        final merged = {..._headers, ...authHeaders, 'X-Http-Method-Override': 'DELETE'};
        return _client
            .post(
              Uri.parse('$baseUrl/api/v1/admin/devices'),
              headers: merged,
              body: jsonEncode({'token': token}),
            )
            .timeout(_requestTimeout);
      });
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      if (kDebugMode) debugPrint('[AdminAPI] unregisterDeviceToken error: $e');
      return false;
    }
  }

  // ===========================================================================
  // ADMIN USERS (staff — customers with a role assigned)
  // ===========================================================================

  Future<List<AdminUser>> getAdminUsers() async {
    final response = await _get('$baseUrl/api/v1/admin/customers/admins');
    _throwOnError(response, 'Failed to load admin users');
    final json = _decodeObject(response);
    return (json['data'] as List<dynamic>? ?? const [])
        .map((e) => AdminUser.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<String> promoteCustomer(int customerId, int roleId) async {
    final response = await _post('$baseUrl/api/v1/admin/customers/$customerId/promote', body: {
      'roleId': roleId,
    });
    _throwOnError(response, 'Failed to assign role');
    return _extractMessage(response, 'Role assigned');
  }

  /// Throws with the server's message on failure — including the 409
  /// "at least one Super Admin must remain" guard.
  Future<String> updateAdminRole(int customerId, int roleId) async {
    final response = await _put('$baseUrl/api/v1/admin/customers/$customerId/role', body: {
      'roleId': roleId,
    });
    _throwOnError(response, 'Failed to update role');
    return _extractMessage(response, 'Role updated');
  }

  /// Throws with the server's message on failure — including the 409
  /// "at least one Super Admin must remain" guard.
  Future<String> demoteAdmin(int customerId) async {
    final response = await _delete('$baseUrl/api/v1/admin/customers/$customerId/admin');
    _throwOnError(response, 'Failed to revoke admin access');
    return _extractMessage(response, 'Admin access revoked');
  }
}
