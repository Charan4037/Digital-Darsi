/// Public vendor profile shown on the consumer-facing vendor store page —
/// backend `GET /api/shop/vendors/{id}` (Controllers/Shop/ShopVendorController.cs).
class VendorProfile {
  final int id;
  final String name;
  final String? nameTe;
  final int productCount;

  const VendorProfile({
    required this.id,
    required this.name,
    this.nameTe,
    required this.productCount,
  });

  factory VendorProfile.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] as Map<String, dynamic>?) ?? json;
    return VendorProfile(
      id: (data['id'] as num).toInt(),
      name: data['name'] as String? ?? '',
      nameTe: data['nameTe'] as String?,
      productCount: (data['productCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One entry in a vendor's "Categories" tab — backend
/// `GET /api/shop/vendors/{id}/categories`.
class VendorCategoryTag {
  final int id;
  final String name;

  const VendorCategoryTag({required this.id, required this.name});

  factory VendorCategoryTag.fromJson(Map<String, dynamic> json) => VendorCategoryTag(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
      );
}
