import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_service.dart';
import '../../modules/legal/screens/policy_webview_screen.dart';

/// A policy link (terms, privacy, etc.) as exposed to the UI.
class PolicyLink {
  final String title;
  final String url;
  const PolicyLink({required this.title, required this.url});

  Map<String, dynamic> toJson() => {'title': title, 'url': url};
  static PolicyLink? fromJson(dynamic json) {
    if (json is! Map) return null;
    final url = json['url'];
    if (url is! String || url.isEmpty) return null;
    final title = json['title'];
    return PolicyLink(
      title: title is String && title.isNotEmpty ? title : '',
      url: url,
    );
  }
}

/// Resolves the Terms and Privacy URLs/titles with three-tier lookup:
///   1. Latest successful fetch from the backend (`refresh()`).
///   2. Last-known-good cached in SharedPreferences.
///   3. Baked-in defaults (so the app always works).
///
/// This lets ops change the policy page location from the backend without
/// shipping a new build. Call [load] once at app start and [refresh] in the
/// background so taps on the login screen use the freshest value.
class PolicyConfigService {
  static const _prefsKey = 'policy_config_v1';

  static final PolicyConfigService instance = PolicyConfigService._();
  PolicyConfigService._();

  PolicyLink _terms = const PolicyLink(
    title: 'Terms & Conditions',
    url: PolicyWebViewScreen.termsUrl,
  );
  PolicyLink _privacy = const PolicyLink(
    title: 'Privacy Policy',
    url: PolicyWebViewScreen.privacyUrl,
  );
  bool _loadedFromCache = false;

  PolicyLink get terms => _terms;
  PolicyLink get privacy => _privacy;

  /// Reads cached config off disk. Safe to call multiple times.
  Future<void> load() async {
    if (_loadedFromCache) return;
    _loadedFromCache = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      _applyJson(jsonDecode(raw));
    } catch (e) {
      debugPrint('[PolicyConfig] load failed: $e');
    }
  }

  /// Fetches the latest config from the backend, persists it, and applies it
  /// in-memory. Failures are swallowed — callers keep using the previous
  /// value (cached or default).
  Future<void> refresh() async {
    try {
      final json = await ApiService().getLegalPages();
      if (json == null || json.isEmpty) return;
      _applyJson(json);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(json));
    } catch (e) {
      debugPrint('[PolicyConfig] refresh failed: $e');
    }
  }

  void _applyJson(dynamic json) {
    if (json is! Map) return;
    final root = (json['data'] is Map) ? json['data'] as Map : json;
    final terms = PolicyLink.fromJson(root['terms']);
    final privacy = PolicyLink.fromJson(root['privacy']);
    if (terms != null) {
      _terms = PolicyLink(
        title: terms.title.isEmpty ? _terms.title : terms.title,
        url: terms.url,
      );
    }
    if (privacy != null) {
      _privacy = PolicyLink(
        title: privacy.title.isEmpty ? _privacy.title : privacy.title,
        url: privacy.url,
      );
    }
  }
}
