import '../api/api_service.dart';

String _inr(num v) => '\u20B9${v.toStringAsFixed(0)}';

class CartModel {
  final int id;
  final bool isGuest;
  final int? customerId;
  final int itemsCount;
  final double itemsQty;
  final double subTotal;
  final double taxTotal;
  final double discountAmount;
  final double grandTotal;
  final String? formattedSubTotal;
  final String? formattedTaxTotal;
  final String? formattedDiscountAmount;
  final String? formattedGrandTotal;
  final String? couponCode;
  final String? shippingMethod;
  final String? paymentMethod;
  final String? paymentMethodTitle;
  final bool haveStockableItems;
  final List<CartItemModel> items;

  CartModel({
    required this.id,
    required this.isGuest,
    this.customerId,
    required this.itemsCount,
    required this.itemsQty,
    required this.subTotal,
    required this.taxTotal,
    required this.discountAmount,
    required this.grandTotal,
    this.formattedSubTotal,
    this.formattedTaxTotal,
    this.formattedDiscountAmount,
    this.formattedGrandTotal,
    this.couponCode,
    this.shippingMethod,
    this.paymentMethod,
    this.paymentMethodTitle,
    required this.haveStockableItems,
    required this.items,
  });

  /// Builds a cart from a list of items, recomputing the totals locally.
  /// Used when we merge carts client-side (backend has no session, so each
  /// mutation returns a fresh single-item cart — we stitch them together).
  CartModel copyWithItems(List<CartItemModel> newItems) {
    final subTotal = newItems.fold<double>(0, (sum, i) => sum + i.total);
    final itemsQty = newItems.fold<double>(0, (sum, i) => sum + i.quantity);
    return CartModel(
      id: id,
      isGuest: isGuest,
      customerId: customerId,
      itemsCount: newItems.length,
      itemsQty: itemsQty,
      subTotal: subTotal,
      taxTotal: taxTotal,
      discountAmount: discountAmount,
      grandTotal: subTotal + taxTotal - discountAmount,
      formattedSubTotal: '\u20B9${subTotal.toStringAsFixed(0)}',
      formattedTaxTotal: formattedTaxTotal,
      formattedDiscountAmount: formattedDiscountAmount,
      formattedGrandTotal:
          '\u20B9${(subTotal + taxTotal - discountAmount).toStringAsFixed(0)}',
      couponCode: couponCode,
      shippingMethod: shippingMethod,
      paymentMethod: paymentMethod,
      paymentMethodTitle: paymentMethodTitle,
      haveStockableItems: haveStockableItems,
      items: newItems,
    );
  }

  factory CartModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return CartModel(
      id: (json['id'] as num).toInt(),
      isGuest: json['is_guest'] as bool? ?? true,
      customerId: (json['customer_id'] as num?)?.toInt(),
      itemsCount: (json['items_count'] as num?)?.toInt() ?? 0,
      itemsQty: (json['items_qty'] as num?)?.toDouble() ?? 0,
      subTotal: (json['sub_total'] as num?)?.toDouble() ?? 0,
      taxTotal: (json['tax_total'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      grandTotal: (json['grand_total'] as num?)?.toDouble() ?? 0,
      formattedSubTotal: _inr((json['sub_total'] as num?)?.toDouble() ?? 0),
      formattedTaxTotal: _inr((json['tax_total'] as num?)?.toDouble() ?? 0),
      formattedDiscountAmount:
          _inr((json['discount_amount'] as num?)?.toDouble() ?? 0),
      formattedGrandTotal:
          _inr((json['grand_total'] as num?)?.toDouble() ?? 0),
      couponCode: json['coupon_code'] as String?,
      shippingMethod: json['shipping_method'] as String?,
      paymentMethod: json['payment_method'] as String?,
      paymentMethodTitle: json['payment_method_title'] as String?,
      haveStockableItems: json['have_stockable_items'] as bool? ?? false,
      items: rawItems
          .map((e) => CartItemModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class CartItemModel {
  final int id;
  final int? productId;
  final int quantity;
  final String? type;
  final String name;
  final double price;
  final double total;
  final double discountAmount;
  final String? formattedPrice;
  final String? formattedTotal;
  final String? formattedDiscountAmount;
  final String? baseImageUrl;
  final String? productUrlKey;

  CartItemModel({
    required this.id,
    this.productId,
    required this.quantity,
    this.type,
    required this.name,
    required this.price,
    required this.total,
    required this.discountAmount,
    this.formattedPrice,
    this.formattedTotal,
    this.formattedDiscountAmount,
    this.baseImageUrl,
    this.productUrlKey,
  });

  CartItemModel copyWith({int? quantity, int? productId}) {
    final q = quantity ?? this.quantity;
    final newTotal = price * q;
    return CartItemModel(
      id: id,
      productId: productId ?? this.productId,
      quantity: q,
      type: type,
      name: name,
      price: price,
      total: newTotal,
      discountAmount: discountAmount,
      formattedPrice: formattedPrice,
      formattedTotal: '\u20B9${newTotal.toStringAsFixed(0)}',
      formattedDiscountAmount: formattedDiscountAmount,
      baseImageUrl: baseImageUrl,
      productUrlKey: productUrlKey,
    );
  }

  factory CartItemModel.fromJson(Map<String, dynamic> json) {
    String? image;
    final rawImage = json['base_image'];
    if (rawImage is Map<String, dynamic>) {
      image = rawImage['medium_image_url'] as String? ??
          rawImage['large_image_url'] as String? ??
          rawImage['small_image_url'] as String? ??
          rawImage['original_image_url'] as String?;
    } else if (rawImage is String) {
      image = rawImage;
    }

    int? productId = (json['product_id'] as num?)?.toInt();
    if (productId == null) {
      final nestedProduct = json['product'];
      if (nestedProduct is Map<String, dynamic>) {
        productId = (nestedProduct['id'] as num?)?.toInt();
      }
    }

    return CartItemModel(
      id: (json['id'] as num).toInt(),
      productId: productId,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      type: json['type'] as String?,
      name: json['name'] as String? ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0,
      total: (json['total'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      formattedPrice: _inr((json['price'] as num?)?.toDouble() ?? 0),
      formattedTotal: _inr((json['total'] as num?)?.toDouble() ?? 0),
      formattedDiscountAmount:
          _inr((json['discount_amount'] as num?)?.toDouble() ?? 0),
      baseImageUrl: ApiService.resolveImageUrl(image),
      productUrlKey: json['product_url_key'] as String?,
    );
  }
}

class CartMutationResult {
  final String message;
  final CartModel? cart;
  CartMutationResult({required this.message, this.cart});
}
