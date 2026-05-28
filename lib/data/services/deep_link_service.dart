import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;
  String? _pendingUrlKey;

  String? get pendingUrlKey => _pendingUrlKey;
  void clearPending() => _pendingUrlKey = null;

  /// Call once before runApp to capture the link that cold-started the app.
  Future<void> init() async {
    try {
      final uri = await _appLinks.getInitialLink();
      if (uri != null) {
        final key = _extractUrlKey(uri);
        if (key != null) _pendingUrlKey = key;
      }
    } catch (e) {
      debugPrint('[DeepLink] init error: $e');
    }
  }

  /// Call from the first screen that can handle product navigation (HomeScreen).
  /// [onProduct] is invoked whenever a link arrives while the app is running.
  void startListening(void Function(String urlKey) onProduct) {
    _sub?.cancel();
    _sub = _appLinks.uriLinkStream.listen(
      (uri) {
        final key = _extractUrlKey(uri);
        if (key != null) onProduct(key);
      },
      onError: (e) => debugPrint('[DeepLink] stream error: $e'),
    );
  }

  void stopListening() {
    _sub?.cancel();
    _sub = null;
  }

  // digitaldarsi://product/{urlKey}
  // https://digital-darsi-prod.web.app/product/{urlKey}
  String? _extractUrlKey(Uri uri) {
    if (uri.scheme == 'digitaldarsi' && uri.host == 'product') {
      final segments = uri.pathSegments;
      if (segments.isNotEmpty) return segments.first;
    }
    if (uri.scheme == 'https' &&
        uri.host == 'digital-darsi-prod.web.app' &&
        uri.pathSegments.length >= 2 &&
        uri.pathSegments[0] == 'product') {
      return uri.pathSegments[1];
    }
    return null;
  }
}
