/// Models for the 4-step checkout flow (address → shipping → payment → place).
///
/// Ports the reference Bagisto checkout against the .NET BagistoApi REST
/// endpoints under `/api/shop/checkout-*`. JSON shapes are parsed defensively
/// because the backend returns slightly different key casing between REST
/// controllers and the GraphQL layer.

import '../../utils/core/currency_formatter.dart';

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
      code:
          (json['method'] ??
                  json['code'] ??
                  json['id'] ??
                  json['shippingMethod'] ??
                  '')
              .toString(),
      title:
          (json['methodTitle'] ??
                  json['method_title'] ??
                  json['label'] ??
                  json['title'] ??
                  json['method'] ??
                  '')
              .toString(),
      description: (json['description'] ?? '').toString(),
      price: (json['price'] as num?)?.toDouble() ?? 0,
      formattedPrice: formatInr((json['price'] as num?)?.toDouble() ?? 0),
      carrierTitle: (json['carrierTitle'] ?? json['carrier_title']) as String?,
      deliveryHours: (json['deliveryHours'] ?? json['delivery_hours']) as int?,
    );
  }

  String get displayPrice => formattedPrice ?? formatInr(price);

  String? get etaLabel => deliveryHours == null || deliveryHours! <= 0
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
      orderId: (data['orderId'] ?? data['order_id'] ?? data['id'] ?? '')
          .toString(),
      amountInPaise: (data['amount'] as num?)?.toInt() ?? 0,
      currency: (data['currency'] ?? 'INR').toString(),
      keyId: (data['keyId'] ?? data['key_id'] ?? '').toString(),
    );
  }

  double get amountInRupees => amountInPaise / 100.0;
}

/// One admin-defined extra charge line (Handling, Processing Fee, etc.) as
/// part of a [PreorderTotal] breakdown — same-named lines from different
/// preorder groups are already summed together by the backend, so this is
/// one row per distinct charge name across the whole preorder charge.
class PreorderExtraCharge {
  final String name;
  final double amount;
  final String? formattedAmount;

  const PreorderExtraCharge({
    required this.name,
    required this.amount,
    this.formattedAmount,
  });

  factory PreorderExtraCharge.fromJson(Map<String, dynamic> json) {
    return PreorderExtraCharge(
      name: (json['name'] ?? '').toString(),
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      formattedAmount: json['formatted_amount'] as String?,
    );
  }
}

/// The authoritative preorder charge from
/// GET /api/shop/preorder/total — tax, coupon discount, and admin-defined
/// extra charges all included, exactly what
/// CreateRazorpayOrderAsync(preorderOnly: true) will actually charge. The
/// Review step shows this full breakdown instead of a client-computed sum
/// of item prices, which can silently diverge once tax, a coupon, or an
/// extra charge is involved.
class PreorderTotal {
  final double subTotal;
  final double taxAmount;
  final double discountAmount;
  final List<PreorderExtraCharge> extraCharges;
  final double extraChargesTotal;
  final double grandTotal;
  final String? formattedGrandTotal;

  /// Per preorder-rule grand total, keyed by ruleId — lets the Review step
  /// show each group's own confirmed total next to its delivery slot, not
  /// just one combined figure.
  final Map<int, double> groupTotals;

  const PreorderTotal({
    this.subTotal = 0,
    this.taxAmount = 0,
    this.discountAmount = 0,
    this.extraCharges = const [],
    this.extraChargesTotal = 0,
    required this.grandTotal,
    this.formattedGrandTotal,
    this.groupTotals = const {},
  });

  factory PreorderTotal.fromJson(Map<String, dynamic> json) {
    final groups = (json['groups'] as List?) ?? const [];
    final groupTotals = <int, double>{};
    for (final g in groups) {
      if (g is Map<String, dynamic>) {
        final ruleId = (g['rule_id'] as num?)?.toInt();
        final total = (g['grand_total'] as num?)?.toDouble();
        if (ruleId != null && total != null) groupTotals[ruleId] = total;
      }
    }
    final extraCharges = ((json['extra_charges'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PreorderExtraCharge.fromJson)
        .toList();
    return PreorderTotal(
      subTotal: (json['sub_total'] as num?)?.toDouble() ?? 0,
      taxAmount: (json['tax_amount'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      extraCharges: extraCharges,
      extraChargesTotal: (json['extra_charges_total'] as num?)?.toDouble() ?? 0,
      grandTotal: (json['grand_total'] as num?)?.toDouble() ?? 0,
      formattedGrandTotal: json['formatted_grand_total'] as String?,
      groupTotals: groupTotals,
    );
  }
}

/// The authoritative charge for just the cart's regular (non-preorder)
/// items — the counterpart to [PreorderTotal] for the other bucket. A mixed
/// cart's own combined totals (CartModel.subTotal/grandTotal/extraCharges)
/// may still include preorder items still waiting on their own, separate
/// checkout, so the Review step fetches this instead of trusting those —
/// see ApiService.getRegularItemsTotal / GET /api/shop/regular-items/total.
class RegularItemsTotal {
  final int itemCount;
  final double subTotal;
  final double taxAmount;
  final double discountAmount;
  final double shippingAmount;
  final String? shippingTitle;
  final String? shippingDescription;
  final List<PreorderExtraCharge> extraCharges;
  final double extraChargesTotal;
  final double grandTotal;
  final String? formattedGrandTotal;

  const RegularItemsTotal({
    this.itemCount = 0,
    this.subTotal = 0,
    this.taxAmount = 0,
    this.discountAmount = 0,
    this.shippingAmount = 0,
    this.shippingTitle,
    this.shippingDescription,
    this.extraCharges = const [],
    this.extraChargesTotal = 0,
    required this.grandTotal,
    this.formattedGrandTotal,
  });

  factory RegularItemsTotal.fromJson(Map<String, dynamic> json) {
    final extraCharges = ((json['extra_charges'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PreorderExtraCharge.fromJson)
        .toList();
    return RegularItemsTotal(
      itemCount: (json['item_count'] as num?)?.toInt() ?? 0,
      subTotal: (json['sub_total'] as num?)?.toDouble() ?? 0,
      taxAmount: (json['tax_amount'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      shippingAmount: (json['shipping_amount'] as num?)?.toDouble() ?? 0,
      shippingTitle: json['shipping_title'] as String?,
      shippingDescription: json['shipping_description'] as String?,
      extraCharges: extraCharges,
      extraChargesTotal: (json['extra_charges_total'] as num?)?.toDouble() ?? 0,
      grandTotal: (json['grand_total'] as num?)?.toDouble() ?? 0,
      formattedGrandTotal: json['formatted_grand_total'] as String?,
    );
  }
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

/// One order returned from placing an order. A checkout that mixes regular
/// and preorder items in one cart now produces TWO of these (see
/// ApiService.placeOrder) — one regular, one preorder, each with its own id
/// and independently-computed grand total.
class PlacedOrder {
  final int? id;
  final String? incrementId;
  final String? message;
  final bool isPreorder;
  final num? grandTotal;

  const PlacedOrder({
    this.id,
    this.incrementId,
    this.message,
    this.isPreorder = false,
    this.grandTotal,
  });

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
      incrementId:
          (order['incrementId'] ??
                  order['increment_id'] ??
                  order['orderIncrementId'])
              as String?,
      message: json['message'] as String?,
      isPreorder:
          (order['isPreorder'] ?? order['is_preorder']) as bool? ?? false,
      grandTotal: (order['grandTotal'] ?? order['grand_total']) as num?,
    );
  }

  /// One entry from CheckoutOrderResponse.orders — the GraphQL shape the app
  /// actually places orders through (see ApiService.placeOrder).
  factory PlacedOrder.fromGraphqlOrder(
    Map<String, dynamic> order, {
    String? message,
  }) {
    final rawId = order['id'] ?? order['orderId'];
    return PlacedOrder(
      id: rawId is num ? rawId.toInt() : null,
      incrementId: order['orderIncrementId'] as String?,
      message: message,
      isPreorder: order['isPreorder'] as bool? ?? false,
      grandTotal: order['grandTotal'] as num?,
    );
  }
}
