/// A delivery/service zone the customer picks at signup (and can change
/// later) — drives which vendors' products/categories/banners they see.
/// Backend: GET /api/v1/areas -> { data: [{ id, name, nameTe }] }.
class AreaModel {
  final int id;
  final String name;
  final String? nameTe;

  AreaModel({required this.id, required this.name, this.nameTe});

  factory AreaModel.fromJson(Map<String, dynamic> json) {
    return AreaModel(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      nameTe: json['nameTe'] as String?,
    );
  }
}
