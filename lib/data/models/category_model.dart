import '../api/api_service.dart';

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
      children: (json['children'] as List<dynamic>?)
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
