import '../api/api_service.dart';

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
  });

  double get effectivePrice => (specialPrice != null && specialPrice! > 0)
      ? specialPrice!
      : (price ?? 0);

  double? get oldPrice =>
      (specialPrice != null && specialPrice! > 0) ? price : null;

  int get discountPercent {
    if (price == null || price == 0 || specialPrice == null || specialPrice == 0)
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
          ? '\u20B9${((json['specialPrice'] as num?) != null && (json['specialPrice'] as num) > 0 ? (json['specialPrice'] as num) : (json['price'] as num)).toStringAsFixed(0)}'
          : null,
      urlKey: json['urlKey'] as String?,
      baseImage: ApiService.resolveImageUrl(json['baseImage'] as String?),
      images: (json['images'] as List<dynamic>?)
              ?.map((e) => ApiService.resolveImageUrl(e.toString()) ?? '')
              .where((e) => e.isNotEmpty)
              .toList() ??
          [],
      inStock: json['inStock'] as bool? ?? true,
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
      products: (json['data'] as List<dynamic>?)
              ?.map((e) => ProductModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      total: meta['total'] as int? ?? 0,
      currentPage: meta['currentPage'] as int? ?? 1,
      lastPage: meta['lastPage'] as int? ?? 1,
    );
  }
}
