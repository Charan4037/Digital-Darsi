import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/order_history_model.dart';

/// On-device persistence for the order history shown in the My Orders screen.
///
/// Stored as a single JSON array under `order_history` in SharedPreferences.
/// Newest orders come first. This is the complete source of truth for the
/// My Orders screen today — BagistoApi's `customer-orders` endpoint requires
/// a JWT Bearer token which the app doesn't yet manage. When JWT auth lands,
/// this class stays useful as an offline cache layer.
class OrderHistoryStorage {
  static const String _key = 'order_history';

  /// Load all saved orders, newest first. Returns an empty list if nothing
  /// has been persisted yet or the stored payload is corrupt.
  static Future<List<OrderHistoryEntry>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(OrderHistoryEntry.fromJson)
          .toList();
    } catch (e, st) {
      // Corrupt JSON — don't crash the screen, just start fresh.
      debugPrint('[OrderHistoryStorage] load failed: $e\n$st');
      return const [];
    }
  }

  /// Prepend a new order to the history.
  static Future<void> add(OrderHistoryEntry entry) async {
    final current = await load();
    final updated = <OrderHistoryEntry>[entry, ...current];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(updated.map((e) => e.toJson()).toList()),
    );
  }

  /// Remove every stored order. Called when the user logs out, since the
  /// history is tied to the guest session on this device.
  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
