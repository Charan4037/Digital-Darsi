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

  const ShippingMethod({
    required this.code,
    required this.title,
    required this.description,
    required this.price,
    this.formattedPrice,
    this.carrierTitle,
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
    );
  }

  String get displayPrice =>
      formattedPrice ?? '\u20B9${price.toStringAsFixed(0)}';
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
