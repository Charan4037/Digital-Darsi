import 'package:flutter/foundation.dart';
import '../../../data/models/cart_model.dart';

enum CartStatus { initial, loading, success, failure }

@immutable
class CartState {
  final CartStatus status;
  final CartModel? cart;
  final String? errorMessage;

  /// Success message from the last mutation (e.g. "Item added to cart").
  /// Cleared on the next action so listeners can show it exactly once.
  final String? lastActionMessage;
  final int lastActionId;

  /// ID of a cart item currently being mutated (for per-item spinners).
  final int? mutatingItemId;

  /// True when a cart-wide mutation (add, clear) is in flight.
  final bool isMutating;

  /// Product id currently being added (for per-product ADD button spinners).
  final int? addingProductId;

  const CartState({
    this.status = CartStatus.initial,
    this.cart,
    this.errorMessage,
    this.lastActionMessage,
    this.lastActionId = 0,
    this.mutatingItemId,
    this.isMutating = false,
    this.addingProductId,
  });

  int get itemCount => cart?.itemsCount ?? 0;

  bool get isEmpty => (cart?.items.isEmpty ?? true);

  CartState copyWith({
    CartStatus? status,
    CartModel? cart,
    String? errorMessage,
    String? lastActionMessage,
    int? mutatingItemId,
    bool? isMutating,
    int? addingProductId,
    bool clearError = false,
    bool clearMutatingItem = false,
    bool clearAddingProduct = false,
  }) {
    final hasNewAction = lastActionMessage != null;
    return CartState(
      status: status ?? this.status,
      cart: cart ?? this.cart,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastActionMessage: hasNewAction ? lastActionMessage : this.lastActionMessage,
      lastActionId: hasNewAction ? this.lastActionId + 1 : this.lastActionId,
      mutatingItemId:
          clearMutatingItem ? null : (mutatingItemId ?? this.mutatingItemId),
      isMutating: isMutating ?? this.isMutating,
      addingProductId:
          clearAddingProduct ? null : (addingProductId ?? this.addingProductId),
    );
  }
}
