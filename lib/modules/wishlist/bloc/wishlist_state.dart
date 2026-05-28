import 'package:flutter/foundation.dart';
import '../../../data/models/wishlist_model.dart';

enum WishlistStatus { initial, loading, success, failure }

@immutable
class WishlistState {
  final WishlistStatus status;
  final List<WishlistItem> items;
  final String? errorMessage;
  final String? lastActionMessage;
  final int lastActionId;

  /// Product id currently being toggled (for per-product heart spinners).
  final int? togglingProductId;

  const WishlistState({
    this.status = WishlistStatus.initial,
    this.items = const [],
    this.errorMessage,
    this.lastActionMessage,
    this.lastActionId = 0,
    this.togglingProductId,
  });

  bool isSaved(int productId) => items.any((i) => i.product.id == productId);

  WishlistItem? findByProductId(int productId) {
    for (final item in items) {
      if (item.product.id == productId) return item;
    }
    return null;
  }

  WishlistState copyWith({
    WishlistStatus? status,
    List<WishlistItem>? items,
    String? errorMessage,
    String? lastActionMessage,
    int? togglingProductId,
    bool clearError = false,
    bool clearToggling = false,
  }) {
    final hasNewAction = lastActionMessage != null;
    return WishlistState(
      status: status ?? this.status,
      items: items ?? this.items,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastActionMessage:
          hasNewAction ? lastActionMessage : this.lastActionMessage,
      lastActionId:
          hasNewAction ? this.lastActionId + 1 : this.lastActionId,
      togglingProductId:
          clearToggling ? null : (togglingProductId ?? this.togglingProductId),
    );
  }
}
