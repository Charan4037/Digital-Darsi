import '../api/api_service.dart';
import 'product_model.dart';

class CategoryModel {
  final int id;
  final String name;
  final String? slug;
  final String? description;
  final String? logoPath;
  final String? bannerPath;
  final int childCount;
  final List<SubCategoryModel> children;

  CategoryModel({
    required this.id,
    required this.name,
    this.slug,
    this.description,
    this.logoPath,
    this.bannerPath,
    this.childCount = 0,
    this.children = const [],
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      slug: json['slug'] as String?,
      description: json['description'] as String?,
      logoPath: ApiService.resolveImageUrl(json['logoPath'] as String?),
      bannerPath: ApiService.resolveImageUrl(json['bannerPath'] as String?),
      childCount: json['childCount'] as int? ?? 0,
      children:
          (json['children'] as List<dynamic>?)
              ?.map((e) => SubCategoryModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class SubCategoryModel {
  final int id;
  final String name;
  final String? slug;
  final String? description;
  final String? logoPath;
  final String? bannerPath;

  SubCategoryModel({
    required this.id,
    required this.name,
    this.slug,
    this.description,
    this.logoPath,
    this.bannerPath,
  });

  factory SubCategoryModel.fromJson(Map<String, dynamic> json) {
    return SubCategoryModel(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      slug: json['slug'] as String?,
      description: json['description'] as String?,
      logoPath: ApiService.resolveImageUrl(json['logoPath'] as String?),
      bannerPath: ApiService.resolveImageUrl(json['bannerPath'] as String?),
    );
  }
}

/// One screen of the nested catalogue, returned by
/// `GET /api/v1/categories/{id}/browse`. Mirrors how the website drills down:
/// it carries the category itself, the ancestor breadcrumb, the direct
/// sub-categories, and the products that sit directly at this level.
class CategoryBrowseModel {
  final BrowseCategory category;
  final List<CategoryCrumb> breadcrumb;

  /// The store (top-level category) this category belongs to.
  final CategoryCrumb store;

  /// The store's top-level categories — rendered as the Flipkart-style tab
  /// strip pinned on every category screen.
  final List<BrowseSubcategory> mainCategories;

  final List<BrowseSubcategory> subcategories;
  final bool hasSubcategories;
  final ProductListResponse products;

  CategoryBrowseModel({
    required this.category,
    required this.breadcrumb,
    required this.store,
    required this.mainCategories,
    required this.subcategories,
    required this.hasSubcategories,
    required this.products,
  });

  factory CategoryBrowseModel.fromJson(Map<String, dynamic> json) {
    return CategoryBrowseModel(
      category: BrowseCategory.fromJson(
        json['category'] as Map<String, dynamic>? ?? const {},
      ),
      breadcrumb:
          (json['breadcrumb'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(CategoryCrumb.fromJson)
              .toList() ??
          const [],
      store: CategoryCrumb.fromJson(
        json['store'] as Map<String, dynamic>? ?? const {},
      ),
      mainCategories:
          (json['mainCategories'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(BrowseSubcategory.fromJson)
              .toList() ??
          const [],
      subcategories:
          (json['subcategories'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(BrowseSubcategory.fromJson)
              .toList() ??
          const [],
      hasSubcategories: json['hasSubcategories'] as bool? ?? false,
      products: ProductListResponse.fromJson(
        json['products'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}

/// The category a browse screen is showing.
class BrowseCategory {
  final int id;
  final String name;
  final String? slug;
  final String? description;
  final int? parentId;
  final String? logoUrl;
  final String? bannerUrl;

  BrowseCategory({
    required this.id,
    required this.name,
    this.slug,
    this.description,
    this.parentId,
    this.logoUrl,
    this.bannerUrl,
  });

  factory BrowseCategory.fromJson(Map<String, dynamic> json) {
    return BrowseCategory(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      slug: json['slug'] as String?,
      description: json['description'] as String?,
      parentId: json['parentId'] as int?,
      logoUrl: ApiService.resolveImageUrl(
        (json['logoUrl'] ?? json['logoPath']) as String?,
      ),
      bannerUrl: ApiService.resolveImageUrl(
        (json['bannerUrl'] ?? json['bannerPath']) as String?,
      ),
    );
  }
}

/// One node of the ancestor trail (store → … → parent).
class CategoryCrumb {
  final int id;
  final String name;
  final String? slug;

  CategoryCrumb({required this.id, required this.name, this.slug});

  factory CategoryCrumb.fromJson(Map<String, dynamic> json) => CategoryCrumb(
    id: json['id'] as int? ?? 0,
    name: json['name'] as String? ?? '',
    slug: json['slug'] as String?,
  );
}

/// A direct child category shown as a tile on a browse screen.
class BrowseSubcategory {
  final int id;
  final String name;
  final String? slug;
  final String? description;
  final String? logoUrl;

  /// True when tapping this tile drills into another category screen; false
  /// marks a leaf that only has products.
  final bool hasChildren;

  /// Total products discoverable anywhere under this sub-category.
  final int productCount;

  BrowseSubcategory({
    required this.id,
    required this.name,
    this.slug,
    this.description,
    this.logoUrl,
    this.hasChildren = false,
    this.productCount = 0,
  });

  factory BrowseSubcategory.fromJson(Map<String, dynamic> json) {
    return BrowseSubcategory(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      slug: json['slug'] as String?,
      description: json['description'] as String?,
      logoUrl: ApiService.resolveImageUrl(
        (json['logoUrl'] ?? json['logoPath']) as String?,
      ),
      hasChildren: json['hasChildren'] as bool? ?? false,
      productCount: json['productCount'] as int? ?? 0,
    );
  }
}
