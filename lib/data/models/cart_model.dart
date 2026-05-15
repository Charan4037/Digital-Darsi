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

/// One selected attribute on a configurable cart item \u2014 e.g.
/// `{label: "Weight", value: "50g"}`. Bagisto returns these inside
/// `additional.attributes`; we surface them on the cart row so the user can
/// see exactly which variant they chose.
class CartItemOption {
  final String label;
  final String value;

  const CartItemOption({required this.label, required this.value});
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
  final String? sku;

  /// Original (pre-sale) unit price, when the backend ships one \u2014 used to
  /// render strike-through MRP next to the live price.
  final double? originalPrice;
  final String? formattedOriginalPrice;

  /// Display name for the source store / vendor. We try a handful of payload
  /// shapes (root `vendor_name`, `additional.vendor_name`, etc.) so the UI
  /// can group items by storefront in a multi-store cart.
  final String? storeName;

  /// The variation attributes the user picked when adding this item
  /// (e.g. Weight=50g, Colour=Red). Empty for simple products.
  final List<CartItemOption> selectedOptions;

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
    this.sku,
    this.originalPrice,
    this.formattedOriginalPrice,
    this.storeName,
    this.selectedOptions = const [],
  });

  /// True when the item carries a non-zero discount (line total < MRP*qty)
  /// \u2014 drives the savings badge in the cart row.
  bool get hasDiscount {
    final mrp = originalPrice;
    if (mrp != null && mrp > price) return true;
    return discountAmount > 0;
  }

  /// MRP \u00D7 qty when an original price is known, else falls back to current
  /// total + discount. Returns null when there's nothing to strike through.
  double? get lineMrpTotal {
    final mrp = originalPrice;
    if (mrp != null && mrp > price) return mrp * quantity;
    if (discountAmount > 0) return total + discountAmount;
    return null;
  }

  CartItemModel copyWith({
    int? quantity,
    int? productId,
    String? sku,
    String? storeName,
    List<CartItemOption>? selectedOptions,
  }) {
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
      sku: sku ?? this.sku,
      originalPrice: originalPrice,
      formattedOriginalPrice: formattedOriginalPrice,
      storeName: storeName ?? this.storeName,
      selectedOptions: selectedOptions ?? this.selectedOptions,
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

    final nestedProduct = json['product'] is Map<String, dynamic>
        ? json['product'] as Map<String, dynamic>
        : null;
    final additional = json['additional'] is Map<String, dynamic>
        ? json['additional'] as Map<String, dynamic>
        : null;

    int? productId = (json['product_id'] as num?)?.toInt();
    productId ??= (nestedProduct?['id'] as num?)?.toInt();

    // Variant attributes — Bagisto ships them under additional.attributes;
    // keep accepting a couple of fallback shapes seen in the wild so we don't
    // silently drop data when the backend version drifts.
    final selected = <CartItemOption>[];
    final rawAttrs = additional?['attributes'] ??
        json['attributes'] ??
        json['selected_attributes'];
    if (rawAttrs is List) {
      for (final entry in rawAttrs) {
        if (entry is! Map) continue;
        final label = (entry['attribute_name'] ??
                entry['label'] ??
                entry['name'] ??
                entry['code'])
            ?.toString();
        final value = (entry['option_label'] ??
                entry['value'] ??
                entry['option'] ??
                entry['display_value'])
            ?.toString();
        if (label != null &&
            value != null &&
            label.isNotEmpty &&
            value.isNotEmpty) {
          selected.add(CartItemOption(label: label, value: value));
        }
      }
    } else if (rawAttrs is Map) {
      rawAttrs.forEach((k, v) {
        if (v == null) return;
        selected.add(
          CartItemOption(label: k.toString(), value: v.toString()),
        );
      });
    }

    final storeName = (json['vendor_name'] ??
            json['store_name'] ??
            json['storeName'] ??
            additional?['vendor_name'] ??
            additional?['store_name'] ??
            nestedProduct?['vendor_name'] ??
            nestedProduct?['store_name'])
        ?.toString();

    final price = (json['price'] as num?)?.toDouble() ?? 0;
    final total = (json['total'] as num?)?.toDouble() ?? 0;
    final discount = (json['discount_amount'] as num?)?.toDouble() ?? 0;
    // Some Bagisto deployments surface the pre-discount unit price as
    // `base_price` / `price_incl_tax`; treat them as candidates so we can
    // render an MRP strikethrough when one is present.
    final originalPrice = (json['base_price'] as num?)?.toDouble() ??
        (json['price_incl_tax'] as num?)?.toDouble() ??
        (nestedProduct?['price'] as num?)?.toDouble();

    return CartItemModel(
      id: (json['id'] as num).toInt(),
      productId: productId,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      type: json['type'] as String?,
      name: json['name'] as String? ?? '',
      price: price,
      total: total,
      discountAmount: discount,
      formattedPrice: _inr(price),
      formattedTotal: _inr(total),
      formattedDiscountAmount: _inr(discount),
      baseImageUrl: ApiService.resolveImageUrl(image),
      productUrlKey: json['product_url_key'] as String?,
      sku: (json['sku'] ?? nestedProduct?['sku'])?.toString(),
      originalPrice: (originalPrice != null && originalPrice > price)
          ? originalPrice
          : null,
      formattedOriginalPrice: (originalPrice != null && originalPrice > price)
          ? _inr(originalPrice)
          : null,
      storeName: (storeName != null && storeName.isNotEmpty) ? storeName : null,
      selectedOptions: selected,
    );
  }
}

class CartMutationResult {
  final String message;
  final CartModel? cart;
  CartMutationResult({required this.message, this.cart});
}
