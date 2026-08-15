import 'dart:convert';

/// One row in the in-app notifications inbox — backend `NotificationRecord`
/// via `GET /api/shop/notifications` (Controllers/Shop/ShopNotificationController.cs).
class AppNotification {
  final int id;
  final String title;
  final String body;
  final String? type;

  /// Raw FCM `data` payload, JSON-decoded (e.g. `{"orderId": "123"}`) — used
  /// to deep-link a tap (see NotificationsScreen._openNotification).
  final Map<String, dynamic> data;
  final String? imageUrl;
  final DateTime createdAt;
  final bool isRead;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.type,
    this.data = const {},
    this.imageUrl,
    required this.createdAt,
    this.isRead = true,
  });

  /// `orderId` is sent as a string in the FCM data payload (FCM data values
  /// are always strings) — parsed here so callers don't repeat the cast.
  int? get orderId {
    final raw = data['orderId'];
    if (raw == null) return null;
    return int.tryParse(raw.toString());
  }

  /// Deep-link target for `type: "product"` — the same `urlKey` used by
  /// ProductDetailsScreen elsewhere in the app, so no id-to-slug lookup is
  /// needed on tap.
  String? get productUrlKey {
    final raw = data['urlKey'];
    return raw == null || raw.toString().isEmpty ? null : raw.toString();
  }

  /// Deep-link target for `type: "vendor"`.
  int? get vendorId {
    final raw = data['vendorId'];
    if (raw == null) return null;
    return int.tryParse(raw.toString());
  }

  /// Optional display name to show immediately while VendorStoreScreen
  /// fetches the real profile — falls back to a generic label if absent.
  String? get vendorName {
    final raw = data['vendorName'];
    return raw == null || raw.toString().isEmpty ? null : raw.toString();
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    // The backend stores `data` as a JSON-encoded string column (data_json)
    // and passes it through as-is under the `data` key — decode it here so
    // the rest of the app works with a real map, not a string.
    Map<String, dynamic> parsedData = const {};
    final rawData = json['data'];
    if (rawData is String && rawData.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawData);
        if (decoded is Map<String, dynamic>) parsedData = decoded;
      } catch (_) {
        // Malformed data_json shouldn't break the whole notification list.
      }
    } else if (rawData is Map<String, dynamic>) {
      parsedData = rawData;
    }

    return AppNotification(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      type: json['type'] as String?,
      data: parsedData,
      imageUrl: json['imageUrl'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      isRead: json['isRead'] as bool? ?? true,
    );
  }
}

class NotificationListResponse {
  final List<AppNotification> items;
  final int total;
  final int currentPage;
  final int lastPage;

  const NotificationListResponse({
    required this.items,
    required this.total,
    required this.currentPage,
    required this.lastPage,
  });

  factory NotificationListResponse.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    return NotificationListResponse(
      items: (json['data'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AppNotification.fromJson)
          .toList(),
      total: (meta['total'] as num?)?.toInt() ?? 0,
      currentPage: (meta['currentPage'] as num?)?.toInt() ?? 1,
      lastPage: (meta['lastPage'] as num?)?.toInt() ?? 1,
    );
  }
}
