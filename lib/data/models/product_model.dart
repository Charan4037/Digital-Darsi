import '../api/api_service.dart';
import '../../utils/core/currency_formatter.dart';

/// A single variation/variant option of a configurable product (e.g. "50g",
/// "100g"). Most fields are optional because the backend doesn't always
/// return them — when they're present we use them to drive selection-aware
/// pricing and add-to-cart, otherwise we degrade gracefully.
class ProductVariation {
  /// Human-readable attribute name as returned by the backend (e.g. "Grams").
  /// Often comes back in the store's default language regardless of the
  /// request's `Accept-Language`, so screens should prefer their own
  /// localized header text and only fall back to this when nothing else is
  /// available.
  final String label;

  /// The option value shown in the selector chip (e.g. "50g", "Red"). This
  /// is the locale-neutral piece in most catalogs.
  final String value;

  /// The variant's own product id. Required if the cart backend expects each
  /// variant to be added by its child product id (Bagisto contract).
  final int? productId;

  /// Variant base price; null when the backend doesn't ship per-variant
  /// pricing.
  final double? price;

  /// Variant special / sale price.
  final double? specialPrice;

  /// Pre-formatted price string from the backend (already includes currency
  /// symbol). Preferred over [price] when present.
  final String? formattedPrice;

  /// Whether the variant can be added to the cart.
  final bool inStock;

  /// Minimum quantity that must be added to cart per order (default: 1).
  final int minQty;

  /// Maximum quantity that can be added to cart per order (null = unlimited).
  final int? maxQty;

  ProductVariation({
    required this.label,
    required this.value,
    this.productId,
    this.price,
    this.specialPrice,
    this.formattedPrice,
    this.inStock = true,
    this.minQty = 1,
    this.maxQty,
  });

  double? get effectivePrice {
    if (specialPrice != null && specialPrice! > 0) return specialPrice;
    return price;
  }

  /// Struck-through MRP to show alongside [effectivePrice] — null when this
  /// variant isn't actually on sale, same rule as [ProductDetailsModel.oldPrice].
  double? get oldPrice =>
      (specialPrice != null && specialPrice! > 0) ? price : null;

  /// Percentage off this variant's own price, or 0 when it isn't discounted.
  int get discountPercent {
    if (price == null ||
        price == 0 ||
        specialPrice == null ||
        specialPrice == 0) {
      return 0;
    }
    return (((price! - specialPrice!) / price!) * 100).round();
  }

  factory ProductVariation.fromJson(Map<String, dynamic> json) {
    // Server payload shape varies between Bagisto's REST and GraphQL surfaces;
    // accept the common alternates so we don't drop data when the backend is
    // upgraded.
    final productId =
        (json['productId'] as num?)?.toInt() ??
        (json['product_id'] as num?)?.toInt() ??
        (json['id'] as num?)?.toInt();
    final price = (json['price'] as num?)?.toDouble();
    final specialPrice =
        (json['specialPrice'] as num?)?.toDouble() ??
        (json['special_price'] as num?)?.toDouble();
    final minQty =
        (json['minQty'] as num?)?.toInt() ??
        (json['min_qty'] as num?)?.toInt() ??
        1;
    final maxQty =
        (json['maxQty'] as num?)?.toInt() ?? (json['max_qty'] as num?)?.toInt();
    return ProductVariation(
      label: json['label']?.toString() ?? '',
      value: json['value']?.toString() ?? '',
      productId: productId,
      price: price,
      specialPrice: specialPrice,
      formattedPrice:
          json['formattedPrice']?.toString() ??
          json['formatted_price']?.toString(),
      inStock: json['inStock'] as bool? ?? json['in_stock'] as bool? ?? true,
      minQty: minQty,
      maxQty: maxQty,
    );
  }
}

class ProductModel {
  final int id;
  final String sku;
  final String name;
  final String? description;
  final double? price;
  final double? specialPrice;
  final String? formattedPrice;
  final String? urlKey;
  final String? baseImage;
  final List<String> images;
  final bool inStock;
  final String? vendorName;
  final List<ProductVariation> variations;

  /// True when the product has selectable variants (e.g. weight, size). The
  /// storefront uses this to decide whether the card-level ADD button can add
  /// directly or must open a variant picker first.
  final bool hasVariants;
  final double averageRating;
  final int reviewsCount;

  /// Minimum quantity that must be added to cart per order (default: 1).
  final int minQty;

  /// Maximum quantity that can be added to cart per order (null = unlimited).
  final int? maxQty;

  /// True when a preorder rule matches this product — the storefront shows a
  /// "PREORDER" button instead of "ADD" wherever this is true, though the
  /// underlying add-to-cart action is unchanged (slot selection happens later
  /// in the cart).
  final bool isPreorder;

  ProductModel({
    required this.id,
    required this.sku,
    required this.name,
    this.description,
    this.price,
    this.specialPrice,
    this.formattedPrice,
    this.urlKey,
    this.baseImage,
    this.images = const [],
    this.inStock = true,
    this.vendorName,
    this.variations = const [],
    this.hasVariants = false,
    this.averageRating = 0,
    this.reviewsCount = 0,
    this.minQty = 1,
    this.maxQty,
    this.isPreorder = false,
  });

  double get effectivePrice => (specialPrice != null && specialPrice! > 0)
      ? specialPrice!
      : (price ?? 0);

  double? get oldPrice =>
      (specialPrice != null && specialPrice! > 0) ? price : null;

  int get discountPercent {
    if (price == null ||
        price == 0 ||
        specialPrice == null ||
        specialPrice == 0)
      return 0;
    return (((price! - specialPrice!) / price!) * 100).round();
  }

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'] as int,
      sku: json['sku'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      price: (json['price'] as num?)?.toDouble(),
      specialPrice: (json['specialPrice'] as num?)?.toDouble(),
      formattedPrice: (json['price'] as num?) != null
          ? formatInr(
              (json['specialPrice'] as num?) != null &&
                      (json['specialPrice'] as num) > 0
                  ? (json['specialPrice'] as num)
                  : (json['price'] as num),
            )
          : null,
      urlKey: json['urlKey'] as String?,
      baseImage: ApiService.resolveImageUrl(json['baseImage'] as String?),
      images:
          (json['images'] as List<dynamic>?)
              ?.map((e) => ApiService.resolveImageUrl(e.toString()) ?? '')
              .where((e) => e.isNotEmpty)
              .toList() ??
          [],
      inStock: json['inStock'] as bool? ?? true,
      vendorName: json['vendorName'] as String?,
      variations:
          (json['variations'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(ProductVariation.fromJson)
              .toList() ??
          const [],
      // Server sends explicit hasVariants for the cheap list endpoints; for
      // older payloads we infer from the type ("configurable" → variants).
      hasVariants:
          json['hasVariants'] as bool? ??
          (json['type']?.toString() == 'configurable'),
      averageRating: (json['averageRating'] as num?)?.toDouble() ?? 0,
      reviewsCount: (json['reviewsCount'] as num?)?.toInt() ?? 0,
      minQty:
          (json['minQty'] as num?)?.toInt() ??
          (json['min_qty'] as num?)?.toInt() ??
          1,
      maxQty:
          (json['maxQty'] as num?)?.toInt() ??
          (json['max_qty'] as num?)?.toInt(),
      isPreorder:
          json['isPreorder'] as bool? ??
          (json['is_preorder'] == 1 || json['is_preorder'] == true),
    );
  }
}

class ProductListResponse {
  final List<ProductModel> products;
  final int total;
  final int currentPage;
  final int lastPage;

  ProductListResponse({
    required this.products,
    required this.total,
    required this.currentPage,
    required this.lastPage,
  });

  factory ProductListResponse.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>? ?? {};
    return ProductListResponse(
      products:
          (json['data'] as List<dynamic>?)
              ?.map((e) => ProductModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      total: meta['total'] as int? ?? 0,
      currentPage: meta['currentPage'] as int? ?? 1,
      lastPage: meta['lastPage'] as int? ?? 1,
    );
  }
}
