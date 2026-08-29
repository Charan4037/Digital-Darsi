import '../api/api_service.dart';
import 'product_model.dart';

class ProductDetailsModel {
  final int id;
  final String sku;
  final String? type;
  final String name;
  final String? urlKey;
  final double? price;
  final double? specialPrice;
  final String? formattedPrice;
  final String? description;
  final String? shortDescription;
  final String? baseImage;
  final List<String> images;
  final bool inStock;
  final int reviewsCount;
  final double averageRating;
  final List<ProductReviewModel> reviews;
  final List<RelatedProductModel> relatedProducts;
  final String? vendorName;
  final int? vendorId;
  final int minQty;
  final int? maxQty;
  final List<ProductVariation> variations;

  /// Product specification table (Brand, Weight, Shelf Life, …) scraped from
  /// the source site. Empty when the product has no specs.
  final List<ProductSpec> specs;

  /// True when a preorder rule matches this product — see [ProductModel.isPreorder].
  final bool isPreorder;

  /// How many days ahead delivery can be scheduled for this preorder item —
  /// only meaningful when [isPreorder] is true. Defaults to the backend's
  /// own fallback (6) when the matching rule doesn't override it.
  final int preorderWindowDays;

  /// Minimum notice (in hours) a delivery slot needs before its start time —
  /// only meaningful when [isPreorder] is true. Defaults to the backend's
  /// own fallback (12).
  final int preorderMinLeadHours;

  /// How many active delivery time slots this preorder item offers — only
  /// meaningful when [isPreorder] is true.
  final int preorderSlotsCount;

  ProductDetailsModel({
    required this.id,
    required this.sku,
    this.type,
    required this.name,
    this.urlKey,
    this.price,
    this.specialPrice,
    this.formattedPrice,
    this.description,
    this.shortDescription,
    this.baseImage,
    this.images = const [],
    this.inStock = true,
    this.reviewsCount = 0,
    this.averageRating = 0,
    this.reviews = const [],
    this.relatedProducts = const [],
    this.vendorName,
    this.vendorId,
    this.minQty = 1,
    this.maxQty,
    this.variations = const [],
    this.specs = const [],
    this.isPreorder = false,
    this.preorderWindowDays = 6,
    this.preorderMinLeadHours = 12,
    this.preorderSlotsCount = 0,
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
        specialPrice == 0) {
      return 0;
    }
    return (((price! - specialPrice!) / price!) * 100).round();
  }

  /// Gallery used by the image carousel — base image first, then extra images,
  /// duplicates removed.
  List<String> get gallery {
    final list = <String>[];
    if (baseImage != null && baseImage!.isNotEmpty) list.add(baseImage!);
    for (final img in images) {
      if (img.isNotEmpty && !list.contains(img)) list.add(img);
    }
    return list;
  }

  /// Parse variants from API response 'variations' array.
  /// Each variation has label, value, productId, price, specialPrice, formattedPrice, inStock.
  static List<ProductVariation> _parseVariations(Map<String, dynamic> data) {
    final variationsArray = data['variations'] as List<dynamic>?;
    if (variationsArray == null || variationsArray.isEmpty) return const [];

    return variationsArray
        .whereType<Map<String, dynamic>>()
        .map(ProductVariation.fromJson)
        .toList();
  }

  factory ProductDetailsModel.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] as Map<String, dynamic>?) ?? json;

    final rawImages = data['images'];
    final List<String> parsedImages;
    if (rawImages is List) {
      parsedImages = rawImages
          .map((e) {
            if (e is Map<String, dynamic>) {
              return ApiService.resolveImageUrl(e['url']?.toString()) ?? '';
            }
            return ApiService.resolveImageUrl(e?.toString()) ?? '';
          })
          .where((e) => e.isNotEmpty)
          .toList();
    } else {
      parsedImages = const [];
    }

    final rawReviews = data['reviews'] as List<dynamic>? ?? const [];
    final rawRelated = data['relatedProducts'] as List<dynamic>? ?? const [];

    // Extract prices from API response
    double? regularPrice;
    double? salePrice;
    String? formattedPriceValue = data['formattedPrice'] as String?;

    // Try root-level price first
    final rootPrice = data['price'];
    if (rootPrice != null) {
      if (rootPrice is num) {
        regularPrice = rootPrice.toDouble();
      } else if (rootPrice is String) {
        regularPrice = double.tryParse(rootPrice);
      }
    }

    final rootSpecial = data['specialPrice'];
    if (rootSpecial != null) {
      if (rootSpecial is num) {
        salePrice = rootSpecial.toDouble();
      } else if (rootSpecial is String) {
        salePrice = double.tryParse(rootSpecial);
      }
    }

    return ProductDetailsModel(
      id: (data['id'] as num).toInt(),
      sku: data['sku'] as String? ?? '',
      type: data['type'] as String?,
      name: data['name'] as String? ?? '',
      urlKey: data['urlKey'] as String?,
      price: regularPrice,
      specialPrice: salePrice,
      formattedPrice: formattedPriceValue,
      description: data['description'] as String?,
      shortDescription: data['shortDescription'] as String?,
      baseImage: ApiService.resolveImageUrl(data['baseImage'] as String?),
      images: parsedImages,
      inStock: data['inStock'] as bool? ?? true,
      reviewsCount: (data['reviewsCount'] as num?)?.toInt() ?? 0,
      averageRating: (data['averageRating'] as num?)?.toDouble() ?? 0,
      reviews: rawReviews
          .whereType<Map<String, dynamic>>()
          .map(ProductReviewModel.fromJson)
          .toList(),
      relatedProducts: rawRelated
          .whereType<Map<String, dynamic>>()
          .map(RelatedProductModel.fromJson)
          .toList(),
      vendorName: data['vendorName'] as String?,
      vendorId: (data['vendorId'] as num?)?.toInt(),
      minQty: (data['minQty'] as num?)?.toInt() ?? 1,
      maxQty: (data['maxQty'] as num?)?.toInt(),
      // Try to parse variants array first (has full pricing), fall back to variations array
      variations: _parseVariations(data),
      specs:
          (data['specs'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(ProductSpec.fromJson)
              .toList() ??
          const [],
      isPreorder:
          data['isPreorder'] as bool? ??
          (data['is_preorder'] == 1 || data['is_preorder'] == true),
      preorderWindowDays: (data['preorderWindowDays'] as num?)?.toInt() ?? 6,
      preorderMinLeadHours:
          (data['preorderMinLeadHours'] as num?)?.toInt() ?? 12,
      preorderSlotsCount: (data['preorderSlotsCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One row of the product specification table.
class ProductSpec {
  final String name;
  final String value;

  ProductSpec({required this.name, required this.value});

  factory ProductSpec.fromJson(Map<String, dynamic> json) {
    return ProductSpec(
      name: json['name'] as String? ?? '',
      value: json['value'] as String? ?? '',
    );
  }
}

class ProductReviewModel {
  final int id;
  final String? title;
  final String? comment;
  final double rating;
  final String? name;
  final DateTime? createdAt;

  ProductReviewModel({
    required this.id,
    this.title,
    this.comment,
    required this.rating,
    this.name,
    this.createdAt,
  });

  factory ProductReviewModel.fromJson(Map<String, dynamic> json) {
    return ProductReviewModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title'] as String?,
      comment: json['comment'] as String?,
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      name: json['name'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
    );
  }
}

class RelatedProductModel {
  final int id;
  final String name;
  final double? price;
  final String? baseImage;
  final double averageRating;
  final int reviewsCount;

  RelatedProductModel({
    required this.id,
    required this.name,
    this.price,
    this.baseImage,
    this.averageRating = 0,
    this.reviewsCount = 0,
  });

  factory RelatedProductModel.fromJson(Map<String, dynamic> json) {
    return RelatedProductModel(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      price: (json['price'] as num?)?.toDouble(),
      baseImage: ApiService.resolveImageUrl(json['baseImage'] as String?),
      averageRating: (json['averageRating'] as num?)?.toDouble() ?? 0,
      reviewsCount: (json['reviewsCount'] as num?)?.toInt() ?? 0,
    );
  }
}
