import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/category_model.dart';
import '../models/product_model.dart';
import '../models/cart_model.dart';
import '../models/checkout_models.dart';

class ApiService {
  static const String baseUrl = 'http://192.168.0.112:8000'; //PG
  // static const String baseUrl = 'http://192.168.0.123:8000'; //Office
  static const String _cartTokenKey = 'x_cart_token';
  static const String _cartTokenHeader = 'X-Cart-Token';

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
  ApiService._internal();

  final http.Client _client = http.Client();
  String? _cartToken;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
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
    return {
      ...body,
      'cartId': id ?? token,
      'cart_id': id ?? token,
    };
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

  Future<void> _captureTokenFromResponse(http.Response response) async {
    final headerToken = response.headers[_cartTokenHeader.toLowerCase()];
    if (headerToken != null && headerToken.isNotEmpty) {
      await _saveCartToken(headerToken);
    }
  }

  void _logHeaders(Map<String, String> headers) {
    final filtered = Map<String, String>.from(headers)
      ..remove('Content-Type')
      ..remove('Accept');
    if (filtered.isNotEmpty) {
      debugPrint('[API] Headers: $filtered');
    }
  }

  void _logResponse(http.Response response) {
    debugPrint('[API] <-- ${response.statusCode} ${response.request?.url}');
    if (response.headers.isNotEmpty) {
      debugPrint('[API] <-- Headers: ${response.headers}');
    }
    final body = response.body;
    if (body.isEmpty) {
      debugPrint('[API] <-- Body: <empty>');
    } else {
      debugPrint('[API] <-- Body (${body.length}B):');
      _logChunked(body);
    }
  }

  /// Android's logcat / Flutter's debugPrint drops characters past ~1000 per
  /// line, so we split long strings ourselves to see the whole payload.
  void _logChunked(String s, {int chunk = 900}) {
    for (var i = 0; i < s.length; i += chunk) {
      final end = (i + chunk < s.length) ? i + chunk : s.length;
      debugPrint('[API]   ${s.substring(i, end)}');
    }
  }

  String _truncate(String s, [int max = 4000]) =>
      s.length <= max ? s : '${s.substring(0, max)}... (+${s.length - max})';

  Future<http.Response> _get(String url, {Map<String, String>? headers}) async {
    final h = headers ?? _headers;
    debugPrint('[API] --> GET $url');
    _logHeaders(h);
    try {
      final response = await _client
          .get(Uri.parse(url), headers: h)
          .timeout(const Duration(seconds: 15));
      _logResponse(response);
      return response;
    } catch (e) {
      debugPrint('[API] !! ERROR GET $url -> $e');
      rethrow;
    }
  }

  Future<http.Response> _post(
    String url, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    final h = headers ?? _headers;
    final encoded = body == null ? null : jsonEncode(body);
    debugPrint('[API] --> POST $url');
    _logHeaders(h);
    if (encoded != null) {
      debugPrint('[API] --> Body: ${_truncate(encoded)}');
    }
    try {
      final response = await _client
          .post(Uri.parse(url), headers: h, body: encoded)
          .timeout(const Duration(seconds: 15));
      _logResponse(response);
      return response;
    } catch (e) {
      debugPrint('[API] !! ERROR POST $url -> $e');
      rethrow;
    }
  }

  /// Get the 4 main store categories (Build Store, Food Store, etc.)
  Future<List<CategoryModel>> getMainCategories() async {
    final response = await _get('$baseUrl/api/v1/categories/main');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>;
      debugPrint('[API] Loaded ${data.length} main categories');
      return data
          .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Failed to load main categories: ${response.statusCode}');
  }

  /// Get subcategories of a given category
  Future<List<CategoryModel>> getSubCategories(int parentId) async {
    final response = await _get('$baseUrl/api/v1/categories?parentId=$parentId');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>;
      return data
          .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Failed to load subcategories: ${response.statusCode}');
  }

  /// Get products for a category (includes all descendant categories)
  Future<ProductListResponse> getCategoryProducts(
    int categoryId, {
    int page = 1,
    int limit = 10,
  }) async {
    final response = await _get(
        '$baseUrl/api/v1/categories/$categoryId/products?page=$page&limit=$limit');

    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final result = ProductListResponse.fromJson(json);
      debugPrint('[API] Loaded ${result.products.length} products for category $categoryId (page ${result.currentPage}/${result.lastPage})');
      return result;
    }
    throw Exception('Failed to load products: ${response.statusCode}');
  }

  /// Get every product in a category by walking pagination until `lastPage`.
  Future<List<ProductModel>> getAllCategoryProducts(
    int categoryId, {
    int pageSize = 50,
  }) async {
    final first = await getCategoryProducts(categoryId, page: 1, limit: pageSize);
    final all = <ProductModel>[...first.products];
    for (var page = 2; page <= first.lastPage; page++) {
      final next = await getCategoryProducts(categoryId, page: page, limit: pageSize);
      all.addAll(next.products);
    }
    debugPrint('[API] Loaded ${all.length} total products for category $categoryId');
    return all;
  }

  // ===========================================================================
  // CART APIs
  // ===========================================================================

  /// Get the current cart. The server does not return a cart-token header or
  /// cookie, so we identify the guest's cart by the id we saved from the last
  /// mutation. Returns null when we have no known cart yet.
  Future<CartModel?> getCart() async {
    final token = await _getCartToken();
    // No token yet → we have no cart to fetch. Asking the server with no
    // identifier just yields 204 and a misleading "no cart" result.
    if (token == null || token.isEmpty) return null;

    final response = await _get(
      '$baseUrl/api/shop/cart-tokens/$token',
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

  /// Backend shapes we've seen:
  ///   { data: { id, items, ... } }
  ///   { data: { cart: { ... } } }
  ///   { cart: { ... } }
  ///   { id, items, ... }         (flat)
  /// Looks for any plausible session/cart-token field in the response.
  String? _pickToken(Map<String, dynamic>? json) {
    if (json == null) return null;
    const keys = [
      'cart_token', 'cartToken', 'token',
      'session_id', 'sessionId', 'sessionToken',
      'cart_id', 'cartId',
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
  // CHECKOUT APIs
  // ===========================================================================
  //
  // The .NET BagistoApi exposes checkout under `/api/shop/checkout-*` as REST
  // controllers. The one exception is payment methods — those only exist on
  // the GraphQL surface, so we POST raw GraphQL-over-HTTP for those two calls
  // to avoid adding a graphql_flutter dependency.

  /// Storefront key required by the GraphQL endpoint (matches the value in
  /// BagistoApi `appsettings.json` → `App:StorefrontKey`). If your deployment
  /// rotates this, update it here.
  static const String _storefrontKey =
      'pk_storefront_cjgFEwmK7mwFvcMqjHz2Rtebqj5TWm1H';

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
          (payload?['message'] as String?) ?? 'Failed to save address');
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
          }
        }
      ''',
    );
    final list = response['data']?['collectionShippingRates']
            as List<dynamic>? ??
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
      throw Exception((payload?['message'] as String?) ??
          'Failed to save shipping method');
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
    final list = response['data']?['collectionPaymentMethods']
            as List<dynamic>? ??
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
      final msg = (payload?['message'] as String?) ??
          'Failed to save payment method';
      throw Exception(msg);
    }
  }

  /// Place the order. Schema:
  ///   checkoutOrder(input: PlaceOrderInput!): CheckoutOrderResponse
  ///   PlaceOrderInput { dummy: String }   (all fields optional)
  ///   CheckoutOrderResponse { success, message, id, orderId, orderIncrementId }
  /// On success BagistoApi deactivates the cart, so we clear the cached cart
  /// token too.
  Future<PlacedOrder> placeOrder() async {
    final response = await _graphql(
      query: r'''
        mutation CheckoutOrder($input: PlaceOrderInput!) {
          checkoutOrder(input: $input) {
            success
            message
            id
            orderId
            orderIncrementId
          }
        }
      ''',
      variables: {
        'input': <String, dynamic>{},
      },
    );
    final payload =
        response['data']?['checkoutOrder'] as Map<String, dynamic>?;
    if (payload == null) {
      throw Exception('Failed to place order');
    }
    final ok = payload['success'] as bool? ?? false;
    if (!ok) {
      throw Exception(
          (payload['message'] as String?) ?? 'Failed to place order');
    }
    final rawId = payload['id'] ?? payload['orderId'];
    final order = PlacedOrder(
      id: rawId is num ? rawId.toInt() : null,
      incrementId: payload['orderIncrementId'] as String?,
      message: payload['message'] as String?,
    );
    await clearCartToken();
    return order;
  }

  /// Low-level GraphQL POST. Adds the storefront key + cart token headers
  /// and decodes the JSON envelope. Throws on transport errors or when the
  /// GraphQL response contains an `errors` array.
  Future<Map<String, dynamic>> _graphql({
    required String query,
    Map<String, dynamic>? variables,
  }) async {
    final headers = Map<String, String>.from(_headers);
    headers['X-STOREFRONT-KEY'] = _storefrontKey;
    final token = await _getCartToken();
    if (token != null && token.isNotEmpty) {
      // BagistoApi's CheckoutService reads `X-Session-Token` to look up the
      // guest cart (see AllMutations.cs → checkoutAddress handler). Send the
      // same value under every header name we're already using for REST so
      // whichever the GraphQL middleware happens to read will match.
      headers[_cartTokenHeader] = token;
      headers['X-Session-Token'] = token;
      headers['x-session-token'] = token;
      headers['Authorization'] = 'Bearer $token';
    }
    final response = await _post(
      '$baseUrl/api/graphql',
      headers: headers,
      body: {
        'query': query,
        if (variables != null) 'variables': variables,
      },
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
      throw Exception(msg);
    }
    return json;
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
      // Dump top-level and data keys so we can discover any session/token
      // field the server returns (debugPrint truncates long lines, so the
      // raw Body log often hides fields near the end).
      if (json != null) {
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
      // Prefer an explicit token field if the server ships one; fall back to
      // the cart id. (We persist something so later requests can identify
      // the cart — the backend contract is still unknown.)
      final token = _pickToken(json) ?? cart?.id.toString();
      if (token != null && token.isNotEmpty) {
        await _saveCartToken(token);
      }
      return CartMutationResult(
        message: (json?['message'] as String?) ?? 'Success',
        cart: cart,
      );
    }

    final message =
        (json?['message'] as String?) ?? '$fallbackError (${response.statusCode})';
    throw Exception(message);
  }
}
