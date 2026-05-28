/// Local snapshot of an order the user just placed. BagistoApi's
/// `customer-orders` endpoint requires a JWT Bearer token which Digital-Darsi
/// doesn't currently manage, so we persist a lightweight copy on-device the
/// moment the `checkoutOrder` mutation succeeds. When JWT auth is added later,
/// this store can become a cache layer over the real endpoint.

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
  final int itemsCount;
  final List<OrderHistoryItem> items;
  final OrderHistoryAddress? address;
  final String? shippingMethodTitle;
  final String? paymentMethodTitle;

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
    required this.itemsCount,
    required this.items,
    this.address,
    this.shippingMethodTitle,
    this.paymentMethodTitle,
  });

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
        'itemsCount': itemsCount,
        'items': items.map((e) => e.toJson()).toList(),
        'address': address?.toJson(),
        'shippingMethodTitle': shippingMethodTitle,
        'paymentMethodTitle': paymentMethodTitle,
      };

  factory OrderHistoryEntry.fromJson(Map<String, dynamic> json) {
    return OrderHistoryEntry(
      incrementId: json['incrementId'] as String? ?? '',
      orderId: (json['orderId'] as num?)?.toInt(),
      placedAt: DateTime.tryParse(json['placedAt'] as String? ?? '') ??
          DateTime.now(),
      status: json['status'] as String? ?? 'pending',
      grandTotal: (json['grandTotal'] as num?)?.toDouble() ?? 0,
      formattedGrandTotal:
          '\u20B9${((json['grandTotal'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)}',
      subTotal: (json['subTotal'] as num?)?.toDouble() ?? 0,
      formattedSubTotal:
          '\u20B9${((json['subTotal'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)}',
      taxTotal: (json['taxTotal'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0,
      itemsCount: (json['itemsCount'] as num?)?.toInt() ?? 0,
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OrderHistoryItem.fromJson)
          .toList(),
      address: json['address'] is Map<String, dynamic>
          ? OrderHistoryAddress.fromJson(
              json['address'] as Map<String, dynamic>)
          : null,
      shippingMethodTitle: json['shippingMethodTitle'] as String?,
      paymentMethodTitle: json['paymentMethodTitle'] as String?,
    );
  }
}

class OrderHistoryItem {
  final int? id;
  final int? productId;
  final String name;
  final int quantity;
  final double price;
  final String? formattedPrice;
  final double total;
  final String? formattedTotal;
  final String? imageUrl;

  const OrderHistoryItem({
    this.id,
    this.productId,
    required this.name,
    required this.quantity,
    required this.price,
    this.formattedPrice,
    required this.total,
    this.formattedTotal,
    this.imageUrl,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'productId': productId,
        'name': name,
        'quantity': quantity,
        'price': price,
        'formattedPrice': formattedPrice,
        'total': total,
        'formattedTotal': formattedTotal,
        'imageUrl': imageUrl,
      };

  factory OrderHistoryItem.fromJson(Map<String, dynamic> json) {
    return OrderHistoryItem(
      id: (json['id'] as num?)?.toInt(),
      productId: (json['productId'] as num?)?.toInt(),
      name: json['name'] as String? ?? '',
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      price: (json['price'] as num?)?.toDouble() ?? 0,
      formattedPrice:
          '\u20B9${((json['price'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)}',
      total: (json['total'] as num?)?.toDouble() ?? 0,
      formattedTotal:
          '\u20B9${((json['total'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)}',
      imageUrl: json['imageUrl'] as String?,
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
