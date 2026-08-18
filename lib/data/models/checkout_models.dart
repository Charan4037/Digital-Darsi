/// Models for the 4-step checkout flow (address → shipping → payment → place).
///
/// Ports the reference Bagisto checkout against the .NET BagistoApi REST
/// endpoints under `/api/shop/checkout-*`. JSON shapes are parsed defensively
/// because the backend returns slightly different key casing between REST
/// controllers and the GraphQL layer.

/// Data the user enters on the Address step.
/// Used as the POST body for `/api/shop/checkout-addresses` and echoed back
/// on the Review step so the user can see what they entered.
class CheckoutAddressData {
  final String firstName;
  final String lastName;
  final String email;
  final String address;
  final String city;
  final String state;
  final String country;
  final String postcode;
  final String phone;
  final bool useForShipping;

  const CheckoutAddressData({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.address,
    required this.city,
    required this.state,
    required this.country,
    required this.postcode,
    required this.phone,
    this.useForShipping = true,
  });

  /// POST body for `/api/shop/checkout-addresses`. We send both camelCase and
  /// snake_case aliases because the .NET REST controllers may bind either.
  Map<String, dynamic> toJson() => {
        'firstName': firstName,
        'first_name': firstName,
        'lastName': lastName,
        'last_name': lastName,
        'email': email,
        'address': address,
        'address1': address,
        'city': city,
        'state': state,
        'country': country,
        'postcode': postcode,
        'phone': phone,
        'useForShipping': useForShipping,
        'use_for_shipping': useForShipping,
        'defaultAddress': false,
      };

  String get fullName => '$firstName $lastName'.trim();
}

/// A single shipping rate returned by `/api/shop/checkout-shipping-methods`
/// (or `estimate-shippings`). The `code` is the identifier we echo back when
/// the user picks a rate.
class ShippingMethod {
  final String code;
  final String title;
  final String description;
  final double price;
  final String? formattedPrice;
  final String? carrierTitle;
  final int? deliveryHours;

  const ShippingMethod({
    required this.code,
    required this.title,
    required this.description,
    required this.price,
    this.formattedPrice,
    this.carrierTitle,
    this.deliveryHours,
  });

  factory ShippingMethod.fromJson(Map<String, dynamic> json) {
    return ShippingMethod(
      // The reference app passes the `method` field (combined carrier_method
      // identifier like "free_free") into `saveShippingMethod`, so we prefer
      // it over `code` / `id` here.
      code: (json['method'] ??
              json['code'] ??
              json['id'] ??
              json['shippingMethod'] ??
              '')
          .toString(),
      title: (json['methodTitle'] ??
              json['method_title'] ??
              json['label'] ??
              json['title'] ??
              json['method'] ??
              '')
          .toString(),
      description: (json['description'] ?? '').toString(),
      price: (json['price'] as num?)?.toDouble() ?? 0,
      formattedPrice:
          '\u20B9${((json['price'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)}',
      carrierTitle:
          (json['carrierTitle'] ?? json['carrier_title']) as String?,
      deliveryHours:
          (json['deliveryHours'] ?? json['delivery_hours']) as int?,
    );
  }

  String get displayPrice =>
      formattedPrice ?? '\u20B9${price.toStringAsFixed(0)}';

  String? get etaLabel =>
      deliveryHours == null || deliveryHours! <= 0
          ? null
          : deliveryHours! >= 24 && deliveryHours! % 24 == 0
              ? 'Delivers within ${deliveryHours! ~/ 24} day${deliveryHours! ~/ 24 > 1 ? 's' : ''}'
              : 'Delivers within $deliveryHours hrs';
}

/// A payment method from the GraphQL `collectionPaymentMethods` query.
/// BagistoApi exposes no REST endpoint for this list.
class PaymentMethod {
  final String method;
  final String title;
  final String? description;
  final bool isAllowed;

  const PaymentMethod({
    required this.method,
    required this.title,
    this.description,
    this.isAllowed = true,
  });

  factory PaymentMethod.fromJson(Map<String, dynamic> json) {
    return PaymentMethod(
      method: (json['method'] ?? json['id'] ?? '').toString(),
      title: (json['title'] ?? json['method'] ?? '').toString(),
      description: json['description'] as String?,
      isAllowed: json['isAllowed'] as bool? ?? true,
    );
  }
}

/// Gateway configuration fetched from the backend at checkout time. Keeping
/// the public key server-side means we can swap test↔live credentials in the
/// database without shipping a new app build.
///
/// Backend contract (REST):
///   GET /api/shop/payment-gateway-config
///   200 → { "razorpay": { "enabled": true, "keyId": "rzp_...", "currency": "INR" } }
class PaymentGatewayConfig {
  final RazorpayConfig? razorpay;

  const PaymentGatewayConfig({this.razorpay});

  factory PaymentGatewayConfig.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final rp = data['razorpay'];
    return PaymentGatewayConfig(
      razorpay: rp is Map<String, dynamic> ? RazorpayConfig.fromJson(rp) : null,
    );
  }
}

class RazorpayConfig {
  final bool enabled;
  final String keyId;
  final String currency;

  const RazorpayConfig({
    required this.enabled,
    required this.keyId,
    this.currency = 'INR',
  });

  factory RazorpayConfig.fromJson(Map<String, dynamic> json) {
    return RazorpayConfig(
      enabled: json['enabled'] as bool? ?? (json['keyId'] != null),
      keyId: (json['keyId'] ?? json['key_id'] ?? '').toString(),
      currency: (json['currency'] ?? 'INR').toString(),
    );
  }

  bool get isUsable => enabled && keyId.isNotEmpty;
}

/// Response from the backend after it creates a server-side Razorpay Order.
/// The `orderId` this returns is what the app passes to the Razorpay SDK so
/// signature verification can succeed later.
///
/// Backend contract (REST):
///   POST /api/shop/payment/razorpay/create-order
///   Body: `{ "cartId": 123, "amount": 1500 }`
///   200 → { "orderId": "order_xyz", "amount": 10000, "currency": "INR", "keyId": "rzp_..." }
class RazorpayOrder {
  final String orderId;
  final int amountInPaise;
  final String currency;
  final String keyId;

  const RazorpayOrder({
    required this.orderId,
    required this.amountInPaise,
    required this.currency,
    required this.keyId,
  });

  factory RazorpayOrder.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return RazorpayOrder(
      orderId:
          (data['orderId'] ?? data['order_id'] ?? data['id'] ?? '').toString(),
      amountInPaise: (data['amount'] as num?)?.toInt() ?? 0,
      currency: (data['currency'] ?? 'INR').toString(),
      keyId: (data['keyId'] ?? data['key_id'] ?? '').toString(),
    );
  }

  double get amountInRupees => amountInPaise / 100.0;
}

/// Bundle of Razorpay transaction fields the app collects post-payment and
/// forwards to the backend for verification + order linking.
class RazorpayPaymentDetails {
  final String paymentId;
  final String? orderId;
  final String? signature;

  const RazorpayPaymentDetails({
    required this.paymentId,
    this.orderId,
    this.signature,
  });

  Map<String, dynamic> toJson() => {
        'razorpayPaymentId': paymentId,
        'razorpay_payment_id': paymentId,
        if (orderId != null) 'razorpayOrderId': orderId,
        if (orderId != null) 'razorpay_order_id': orderId,
        if (signature != null) 'razorpaySignature': signature,
        if (signature != null) 'razorpay_signature': signature,
      };
}

/// The order returned from `POST /api/shop/checkout-orders`. We only need the
/// id and increment id for the confirmation screen; the rest is ignored.
class PlacedOrder {
  final int? id;
  final String? incrementId;
  final String? message;

  const PlacedOrder({this.id, this.incrementId, this.message});

  factory PlacedOrder.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> order;
    if (rawData is Map<String, dynamic>) {
      // Shape: { data: { id, incrementId, ... } } or { data: { order: {...} } }
      final inner = rawData['order'];
      order = inner is Map<String, dynamic> ? inner : rawData;
    } else {
      order = json;
    }
    return PlacedOrder(
      id: (order['id'] as num?)?.toInt(),
      incrementId: (order['incrementId'] ??
              order['increment_id'] ??
              order['orderIncrementId']) as String?,
      message: json['message'] as String?,
    );
  }
}
