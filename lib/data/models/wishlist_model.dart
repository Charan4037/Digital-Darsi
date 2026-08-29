import 'product_model.dart';

class WishlistItem {
  final int id;
  final ProductModel product;

  const WishlistItem({required this.id, required this.product});

  factory WishlistItem.fromJson(Map<String, dynamic> json) {
    final productRaw = json['product'] as Map<String, dynamic>? ?? {};
    return WishlistItem(
      id: json['id'] as int,
      product: _parseProduct(productRaw),
    );
  }

  // The wishlist endpoint returns snake_case product fields with nested prices.
  // base_image and each item in images are ImageHelper objects
  // { small_image_url, medium_image_url, large_image_url, original_image_url }
  // rather than plain strings — we extract the best available URL before
  // forwarding to ProductModel.fromJson.
  static ProductModel _parseProduct(Map<String, dynamic> p) {
    final prices = p['prices'] as Map<String, dynamic>? ?? {};
    final regular = prices['regular'] as Map<String, dynamic>? ?? {};
    final finalPriceMap = prices['final'] as Map<String, dynamic>? ?? {};

    final regularPrice = double.tryParse(regular['price']?.toString() ?? '');
    final finalPrice = double.tryParse(
      finalPriceMap['price']?.toString() ?? '',
    );

    final double? specialPrice =
        (finalPrice != null &&
            regularPrice != null &&
            finalPrice < regularPrice)
        ? finalPrice
        : null;

    // Extract the best URL string from an ImageHelper-style image object.
    // Falls back gracefully for plain strings (future-proofing).
    String? resolveImage(dynamic raw) {
      if (raw == null) return null;
      if (raw is String) return raw.isEmpty ? null : raw;
      if (raw is Map<String, dynamic>) {
        return raw['original_image_url'] as String? ??
            raw['large_image_url'] as String? ??
            raw['medium_image_url'] as String? ??
            raw['small_image_url'] as String?;
      }
      return null;
    }

    final baseImage = resolveImage(p['base_image']);

    final rawImages = p['images'];
    final images = <String>[];
    if (rawImages is List) {
      for (final item in rawImages) {
        final url = resolveImage(item);
        if (url != null && url.isNotEmpty) images.add(url);
      }
    }

    return ProductModel.fromJson({
      'id': p['id'],
      'sku': p['sku'],
      'name': p['name'],
      'description': p['description'],
      'price': regularPrice ?? finalPrice,
      'specialPrice': specialPrice,
      'urlKey': p['url_key'],
      'vendorName': p['vendor_name'],
      'baseImage': baseImage,
      'images': images,
      'inStock': (p['is_saleable'] as num?)?.toInt() == 1,
      'is_preorder': p['is_preorder'],
    });
  }
}
