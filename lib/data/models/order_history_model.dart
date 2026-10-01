/// Local snapshot of an order the user just placed. BagistoApi's
/// `customer-orders` endpoint requires a JWT Bearer token which Digital-Darsi
/// doesn't currently manage, so we persist a lightweight copy on-device the
/// moment the `checkoutOrder` mutation succeeds. When JWT auth is added later,
/// this store can become a cache layer over the real endpoint.

import '../../utils/core/currency_formatter.dart';

class OrderHistoryEntry {
  final String incrementId;
  final int? orderId;
  final DateTime placedAt;
  final String status;
  final double grandTotal;
  final String? formattedGrandTotal;
  final double subTotal;
  final String? formattedSubTotal;
  final double taxTotal;
  final double discountAmount;

  /// Delivery-tier charge (Express/Normal/Free) resolved at checkout — see
  /// `Order.ShippingAmount` on the API side.
  final double shippingAmount;
  final String? formattedShippingAmount;

  /// Sum of [extraCharges] — see `Order.ExtraChargesTotal`.
  final double extraChargesTotal;
  final List<OrderHistoryExtraCharge> extraCharges;

  final int itemsCount;
  final List<OrderHistoryItem> items;
  final OrderHistoryAddress? address;
  final String? shippingMethodTitle;
  final String? paymentMethodTitle;

  /// Raw payment method code (e.g. "cashondelivery", "moneytransfer") — see
  /// `OrderPayment.Method` on the API side. Unlike [paymentMethodTitle] this
  /// is never a formatted display string, so it's safe to compare exactly.
  final String? paymentMethodCode;

  /// Resolved server-side (see AccountService.ResolveDeliveredAt) — null
  /// until the order is actually delivered. Paired with [refundWindowDays]
  /// to compute [isWithinRefundWindow] without re-deriving the business rule.
  final DateTime? deliveredAt;

  /// Admin-configurable — how many days after delivery "Request Refund"
  /// stays available. Backend default is 7 when the admin hasn't set one.
  final int? refundWindowDays;

  /// True when this order required a preorder delivery slot — see
  /// `Order.IsPreorder` on the API side. [preorderSlotLabel] is a resolved
  /// snapshot string (e.g. "9 AM - 12 PM"), not a live slot reference.
  final bool isPreorder;
  final DateTime? preorderDeliveryDate;
  final String? preorderSlotLabel;

  const OrderHistoryEntry({
    required this.incrementId,
    this.orderId,
    required this.placedAt,
    this.status = 'pending',
    required this.grandTotal,
    this.formattedGrandTotal,
    required this.subTotal,
    this.formattedSubTotal,
    this.taxTotal = 0,
    this.discountAmount = 0,
    this.shippingAmount = 0,
    this.formattedShippingAmount,
    this.extraChargesTotal = 0,
    this.extraCharges = const [],
    required this.itemsCount,
    required this.items,
    this.address,
    this.shippingMethodTitle,
    this.paymentMethodTitle,
    this.paymentMethodCode,
    this.deliveredAt,
    this.refundWindowDays,
    this.isPreorder = false,
    this.preorderDeliveryDate,
    this.preorderSlotLabel,
  });

  /// Cash-on-delivery collects no money until the order is actually
  /// delivered — used to gate whether "Request Refund" makes sense to show
  /// before delivery. Defaults to `false` (i.e. treated as already paid)
  /// when the payment method isn't known yet, so a missing value never
  /// hides a refund option that should be available.
  bool get isCod =>
      paymentMethodCode?.toLowerCase() == 'cashondelivery';

  /// True once delivered and past the admin-configured refund window.
  /// Undelivered orders (`deliveredAt == null`) are never time-limited —
  /// the window only starts counting once the order is actually delivered.
  bool get isPastRefundWindow {
    final delivered = deliveredAt;
    if (delivered == null) return false;
    final days = refundWindowDays ?? 7;
    return DateTime.now().isAfter(delivered.add(Duration(days: days)));
  }

  Map<String, dynamic> toJson() => {
    'incrementId': incrementId,
    'orderId': orderId,
    'placedAt': placedAt.toIso8601String(),
    'status': status,
    'grandTotal': grandTotal,
    'formattedGrandTotal': formattedGrandTotal,
    'subTotal': subTotal,
    'formattedSubTotal': formattedSubTotal,
    'taxTotal': taxTotal,
    'discountAmount': discountAmount,
    'shippingAmount': shippingAmount,
    'formattedShippingAmount': formattedShippingAmount,
    'extraChargesTotal': extraChargesTotal,
    'extraCharges': extraCharges.map((e) => e.toJson()).toList(),
    'itemsCount': itemsCount,
    'items': items.map((e) => e.toJson()).toList(),
    'address': address?.toJson(),
    'shippingMethodTitle': shippingMethodTitle,
    'paymentMethodTitle': paymentMethodTitle,
    'paymentMethodCode': paymentMethodCode,
    'deliveredAt': deliveredAt?.toIso8601String(),
    'refundWindowDays': refundWindowDays,
    'isPreorder': isPreorder,
    'preorderDeliveryDate': preorderDeliveryDate?.toIso8601String(),
    'preorderSlotLabel': preorderSlotLabel,
  };

  factory OrderHistoryEntry.fromJson(Map<String, dynamic> json) {
    return OrderHistoryEntry(
      incrementId: json['incrementId'] as String? ?? '',
      orderId: (json['orderId'] as num?)?.toInt(),
      placedAt:
          DateTime.tryParse(json['placedAt'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      status: json['status'] as String? ?? 'pending',
      grandTotal: (json['grandTotal'] as num?)?.toDouble() ?? 0,
      formattedGrandTotal: formatInr((json['grandTotal'] as num?)?.toDouble() ?? 0),
      subTotal: (json['subTotal'] as num?)?.toDouble() ?? 0,
      formattedSubTotal: formatInr((json['subTotal'] as num?)?.toDouble() ?? 0),
      taxTotal: (json['taxTotal'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0,
      shippingAmount: (json['shippingAmount'] as num?)?.toDouble() ?? 0,
      formattedShippingAmount: json['formattedShippingAmount'] as String?,
      extraChargesTotal: (json['extraChargesTotal'] as num?)?.toDouble() ?? 0,
      extraCharges: (json['extraCharges'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OrderHistoryExtraCharge.fromJson)
          .toList(),
      itemsCount: (json['itemsCount'] as num?)?.toInt() ?? 0,
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OrderHistoryItem.fromJson)
          .toList(),
      address: json['address'] is Map<String, dynamic>
          ? OrderHistoryAddress.fromJson(
              json['address'] as Map<String, dynamic>,
            )
          : null,
      shippingMethodTitle: json['shippingMethodTitle'] as String?,
      paymentMethodTitle: json['paymentMethodTitle'] as String?,
      paymentMethodCode: json['paymentMethodCode'] as String?,
      deliveredAt: DateTime.tryParse(json['deliveredAt'] as String? ?? '')?.toLocal(),
      refundWindowDays: (json['refundWindowDays'] as num?)?.toInt(),
      isPreorder: json['isPreorder'] as bool? ?? false,
      preorderDeliveryDate: DateTime.tryParse(json['preorderDeliveryDate'] as String? ?? '')?.toLocal(),
      preorderSlotLabel: json['preorderSlotLabel'] as String?,
    );
  }
}

/// One itemized extra-charge line as it was actually applied at order
/// placement (e.g. Handling Charges, Cold Chain Fee) — see
/// `OrderExtraCharge` on the API side.
class OrderHistoryExtraCharge {
  final int? id;
  final String name;
  final String chargeType;
  final double rate;
  final double amount;
  final String? formattedAmount;

  const OrderHistoryExtraCharge({
    this.id,
    required this.name,
    this.chargeType = 'fixed',
    this.rate = 0,
    required this.amount,
    this.formattedAmount,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'chargeType': chargeType,
    'rate': rate,
    'amount': amount,
    'formattedAmount': formattedAmount,
  };

  factory OrderHistoryExtraCharge.fromJson(Map<String, dynamic> json) {
    return OrderHistoryExtraCharge(
      id: (json['id'] as num?)?.toInt(),
      name: json['name'] as String? ?? '',
      chargeType: json['chargeType'] as String? ?? 'fixed',
      rate: (json['rate'] as num?)?.toDouble() ?? 0,
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      formattedAmount: json['formattedAmount'] as String?,
    );
  }
}

class OrderHistoryItem {
  final int? id;
  final int? productId;
  final String? urlKey;
  final String name;
  final int quantity;
  final double price;
  final String? formattedPrice;
  final double total;
  final String? formattedTotal;
  final String? imageUrl;

  /// How much of [quantity] has already been canceled (see
  /// `ShopCustomerOrderController`/`AccountService.CancelOrderItemsAsync` on
  /// the API side). `quantity - qtyCanceled` is what's still left to cancel.
  final int qtyCanceled;

  const OrderHistoryItem({
    this.id,
    this.productId,
    this.urlKey,
    required this.name,
    required this.quantity,
    required this.price,
    this.formattedPrice,
    required this.total,
    this.formattedTotal,
    this.imageUrl,
    this.qtyCanceled = 0,
  });

  int get remainingQty => quantity - qtyCanceled;
  bool get isFullyCanceled => remainingQty <= 0;

  Map<String, dynamic> toJson() => {
    'id': id,
    'productId': productId,
    'urlKey': urlKey,
    'name': name,
    'quantity': quantity,
    'price': price,
    'formattedPrice': formattedPrice,
    'total': total,
    'formattedTotal': formattedTotal,
    'imageUrl': imageUrl,
    'qtyCanceled': qtyCanceled,
  };

  factory OrderHistoryItem.fromJson(Map<String, dynamic> json) {
    return OrderHistoryItem(
      id: (json['id'] as num?)?.toInt(),
      productId: (json['productId'] as num?)?.toInt(),
      urlKey: json['urlKey'] as String?,
      name: json['name'] as String? ?? '',
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      price: (json['price'] as num?)?.toDouble() ?? 0,
      formattedPrice: formatInr((json['price'] as num?)?.toDouble() ?? 0),
      total: (json['total'] as num?)?.toDouble() ?? 0,
      formattedTotal: formatInr((json['total'] as num?)?.toDouble() ?? 0),
      imageUrl: json['imageUrl'] as String?,
      qtyCanceled: (json['qtyCanceled'] as num?)?.toInt() ?? 0,
    );
  }
}

class OrderHistoryAddress {
  final String fullName;
  final String address;
  final String city;
  final String state;
  final String country;
  final String postcode;
  final String phone;
  final String email;

  const OrderHistoryAddress({
    required this.fullName,
    required this.address,
    required this.city,
    required this.state,
    required this.country,
    required this.postcode,
    required this.phone,
    required this.email,
  });

  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'address': address,
    'city': city,
    'state': state,
    'country': country,
    'postcode': postcode,
    'phone': phone,
    'email': email,
  };

  factory OrderHistoryAddress.fromJson(Map<String, dynamic> json) {
    return OrderHistoryAddress(
      fullName: json['fullName'] as String? ?? '',
      address: json['address'] as String? ?? '',
      city: json['city'] as String? ?? '',
      state: json['state'] as String? ?? '',
      country: json['country'] as String? ?? '',
      postcode: json['postcode'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      email: json['email'] as String? ?? '',
    );
  }
}
