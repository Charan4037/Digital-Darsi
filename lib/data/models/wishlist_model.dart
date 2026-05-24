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

  // The wishlist endpoint returns snake_case product fields with nested prices,
  // so we normalize them into the shape ProductModel.fromJson expects.
  static ProductModel _parseProduct(Map<String, dynamic> p) {
    final prices = p['prices'] as Map<String, dynamic>? ?? {};
    final regular = prices['regular'] as Map<String, dynamic>? ?? {};
    final finalPriceMap = prices['final'] as Map<String, dynamic>? ?? {};

    final regularPrice = double.tryParse(regular['price']?.toString() ?? '');
    final finalPrice = double.tryParse(finalPriceMap['price']?.toString() ?? '');

    final double? specialPrice = (finalPrice != null &&
            regularPrice != null &&
            finalPrice < regularPrice)
        ? finalPrice
        : null;

    return ProductModel.fromJson({
      'id': p['id'],
      'sku': p['sku'],
      'name': p['name'],
      'description': p['description'],
      'price': regularPrice ?? finalPrice,
      'specialPrice': specialPrice,
      'urlKey': p['url_key'],
      'baseImage': p['base_image'],
      'images': p['images'],
      'inStock': (p['is_saleable'] as num?)?.toInt() == 1,
    });
  }
}
