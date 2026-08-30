import '../api/api_service.dart';
import 'banner_model.dart';

/// A home-screen "roadblock" popup — a one-time promotional interstitial
/// shown when the app opens. The whole creative (heading, price, CTA
/// button) is baked into [imageUrl]; there is no separate title/subtitle.
/// Global — not scoped to any store section.
///
/// Backend contract (REST):
///   GET /api/v1/roadblock
///   200 → { "data": [] }  // no active popups
///   200 → { "data": [
///     {
///       "id": 1,
///       "imageUrl": "...",
///       "linkType": "category",   // none | category | product | vendor | url
///       "linkRef": "42"
///     },
///     ...
///   ] }
/// All active popups are returned, in the order they should be shown one
/// after another — see ApiService.getRoadblocks.
class RoadblockModel {
  final int id;
  final String? imageUrl;
  final BannerLinkType linkType;
  final String? linkRef;

  const RoadblockModel({
    required this.id,
    this.imageUrl,
    this.linkType = BannerLinkType.none,
    this.linkRef,
  });

  factory RoadblockModel.fromJson(Map<String, dynamic> json) {
    return RoadblockModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      imageUrl: ApiService.resolveImageUrl(json['imageUrl'] as String?),
      linkType: BannerLinkType.fromRaw(json['linkType'] as String?),
      linkRef: json['linkRef'] as String?,
    );
  }

  bool get isRenderable => imageUrl != null && imageUrl!.isNotEmpty;
}
