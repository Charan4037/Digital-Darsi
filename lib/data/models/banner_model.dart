import '../api/api_service.dart';

/// A single home-screen banner / promotional slide.
///
/// Backend contract (REST):
///   GET /api/v1/banners?placement=home
///   200 → { "data": [
///     {
///       "id": 1,
///       "placement": "home",
///       "title": "Up to 40% OFF",
///       "subtitle": "On your first order",
///       "tagline": "LIMITED TIME",
///       "imagePath": "banners/home-1.jpg",
///       "ctaLabel": "Shop Now",
///       "linkType": "category",          // category | product | vendor | url | none
///       "linkRef":  "42",                 // id or absolute url
///       "backgroundColor": "#1C63F2",     // optional, hex
///       "sortOrder": 0,
///       "isActive": true
///     }
///   ] }
///
/// All fields except `id` are optional — a minimal banner can be just an image.
/// The client falls back to a hardcoded promo card when the list is empty or
/// the endpoint is unreachable.
class BannerModel {
  final int id;
  final String placement;
  final String? title;
  final String? subtitle;
  final String? tagline;
  final String? imageUrl;
  final String? ctaLabel;
  final BannerLinkType linkType;
  final String? linkRef;
  final String? backgroundColor;
  final int sortOrder;

  const BannerModel({
    required this.id,
    this.placement = 'home',
    this.title,
    this.subtitle,
    this.tagline,
    this.imageUrl,
    this.ctaLabel,
    this.linkType = BannerLinkType.none,
    this.linkRef,
    this.backgroundColor,
    this.sortOrder = 0,
  });

  factory BannerModel.fromJson(Map<String, dynamic> json) {
    return BannerModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      placement: (json['placement'] ?? 'home').toString(),
      title: json['title'] as String?,
      subtitle: json['subtitle'] as String?,
      tagline: (json['tagline'] ?? json['badge']) as String?,
      imageUrl: ApiService.resolveImageUrl(
          (json['imagePath'] ?? json['imageUrl'] ?? json['image']) as String?),
      ctaLabel: (json['ctaLabel'] ?? json['cta_label']) as String?,
      linkType: BannerLinkType.fromRaw(
          (json['linkType'] ?? json['link_type']) as String?),
      linkRef: (json['linkRef'] ?? json['link_ref']) as String?,
      backgroundColor:
          (json['backgroundColor'] ?? json['background_color']) as String?,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }

  /// True when the server returned enough data for the banner to render at all
  /// (either an image or a title). Defensive guard against mis-configured rows.
  bool get isRenderable =>
      (imageUrl != null && imageUrl!.isNotEmpty) ||
      (title != null && title!.isNotEmpty);
}

enum BannerLinkType {
  none,
  category,
  product,
  vendor,
  url;

  static BannerLinkType fromRaw(String? raw) {
    switch (raw?.toLowerCase()) {
      case 'category':
        return BannerLinkType.category;
      case 'product':
        return BannerLinkType.product;
      case 'vendor':
        return BannerLinkType.vendor;
      case 'url':
      case 'link':
        return BannerLinkType.url;
      default:
        return BannerLinkType.none;
    }
  }
}
