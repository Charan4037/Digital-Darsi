import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/cart_model.dart';
import '../../../data/services/push_notification_service.dart';
import 'cart_event.dart';
import 'cart_state.dart';

class CartBloc extends Bloc<CartEvent, CartState> {
  final ApiService _api;

  CartBloc({ApiService? api})
      : _api = api ?? ApiService(),
        super(const CartState()) {
    on<CartLoadRequested>(_onLoad);
    on<CartItemAdded>(_onAdd);
    on<CartItemQuantityChanged>(_onQuantityChanged);
    on<CartItemRemoved>(_onRemoved);
    on<CartCleared>(_onCleared);
  }

  Future<void> _onLoad(CartLoadRequested event, Emitter<CartState> emit) async {
    emit(state.copyWith(status: CartStatus.loading, clearError: true));
    try {
      final cart = await _api.getCart();
      // If the server returns nothing (no token yet, or 404 from a backend
      // that has no working GET-cart endpoint), keep whatever cart we already
      // have in memory from the last mutation — don't wipe it.
      if (cart == null) {
        emit(state.copyWith(
          status: CartStatus.success,
          cart: state.cart,
        ));
        return;
      }
      // Preserve fields we tagged locally on prior _onAdd calls. The server's
      // GET-cart response routinely drops product_id and the chosen variant
      // attributes, so we stitch them back in by matching cart-item ids to
      // the previous in-memory cart.
      final prevById = <int, CartItemModel>{
        for (final i in state.cart?.items ?? const <CartItemModel>[]) i.id: i,
      };
      final reconciled = cart.items.map((i) {
        final prev = prevById[i.id];
        if (prev == null) return i;
        var next = i;
        if (next.productId == null && prev.productId != null) {
          next = next.copyWith(productId: prev.productId);
        }
        if (next.selectedOptions.isEmpty && prev.selectedOptions.isNotEmpty) {
          next = next.copyWith(selectedOptions: prev.selectedOptions);
        }
        if ((next.sku == null || next.sku!.isEmpty) &&
            (prev.sku != null && prev.sku!.isNotEmpty)) {
          next = next.copyWith(sku: prev.sku);
        }
        return next;
      }).toList();
      emit(state.copyWith(
        status: CartStatus.success,
        cart: cart.copyWithItems(reconciled),
      ));
    } catch (e) {
      emit(state.copyWith(
        status: CartStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  // NOTE: Until the backend ships a cart session/token mechanism, every
  // add-to-cart POST returns a brand-new single-item cart. We merge those
  // into a single in-memory cart so the UI behaves as the user expects.
  // Remove/update/clear are therefore also applied locally — the server
  // can't find these items by id anyway.
  Future<void> _onAdd(CartItemAdded event, Emitter<CartState> emit) async {
    emit(state.copyWith(
      addingProductId: event.productId,
      clearError: true,
    ));
    try {
      final result = await _api.addToCart(
        productId: event.productId,
        quantity: event.quantity,
      );
      final incoming = result.cart;
      CartModel? merged;
      if (incoming == null) {
        merged = state.cart;
      } else {
        // API returns the full cart (all items, correct quantities).
        // Enrich only the item that was just added: tag missing productId and
        // fold in the variant context (selectedOptions, sku) captured by the
        // picker. Apply only to the target product — not to every item — to
        // avoid leaking one item's variant options onto unrelated cart rows.
        final enriched = incoming.items.map((i) {
          final isTarget =
              i.productId == event.productId || i.productId == null;
          if (!isTarget) return i;
          var next =
              i.productId == null ? i.copyWith(productId: event.productId) : i;
          if (event.selectedOptions.isNotEmpty &&
              next.selectedOptions.isEmpty) {
            next = next.copyWith(selectedOptions: event.selectedOptions);
          }
          if (event.sku != null && (next.sku == null || next.sku!.isEmpty)) {
            next = next.copyWith(sku: event.sku);
          }
          return next;
        }).toList();
        merged = incoming.copyWithItems(enriched);
      }
      emit(state.copyWith(
        status: CartStatus.success,
        cart: merged ?? state.cart,
        clearAddingProduct: true,
        lastActionMessage: result.message,
      ));
      // First add-to-cart creates the cart/session token. Register the FCM
      // token as guest now so the order-placed notification can reach this
      // device even without login. No-op if auth tokens already exist or if
      // the FCM token was already registered.
      PushNotificationService.instance.registerWithBackend();
    } catch (e) {
      emit(state.copyWith(
        clearAddingProduct: true,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onQuantityChanged(
    CartItemQuantityChanged event,
    Emitter<CartState> emit,
  ) async {
    final current = state.cart;
    if (current == null) return;
    // Optimistic update for immediate UI feedback.
    final optimistic = current.items
        .map((i) => i.id == event.cartItemId
            ? i.copyWith(quantity: event.quantity)
            : i)
        .toList();
    emit(state.copyWith(cart: current.copyWithItems(optimistic)));
    try {
      final result = await _api.updateCartItem(
        cartItemId: event.cartItemId,
        quantity: event.quantity,
      );
      if (result.cart != null) {
        emit(state.copyWith(status: CartStatus.success, cart: result.cart));
      }
    } catch (e) {
      // Revert to pre-change state on failure.
      emit(state.copyWith(cart: current, errorMessage: e.toString()));
    }
  }

  Future<void> _onRemoved(
    CartItemRemoved event,
    Emitter<CartState> emit,
  ) async {
    final current = state.cart;
    if (current == null) return;
    // Optimistic update.
    final remaining =
        current.items.where((i) => i.id != event.cartItemId).toList();
    emit(state.copyWith(cart: current.copyWithItems(remaining)));
    try {
      final result = await _api.removeCartItem(event.cartItemId);
      if (result.cart != null) {
        emit(state.copyWith(status: CartStatus.success, cart: result.cart));
      }
    } catch (e) {
      // Revert on failure.
      emit(state.copyWith(cart: current, errorMessage: e.toString()));
    }
  }

  Future<void> _onCleared(CartCleared event, Emitter<CartState> emit) async {
    final current = state.cart;
    if (current == null) return;
    emit(state.copyWith(isMutating: true, clearError: true));
    try {
      await _api.clearCart();
      emit(state.copyWith(
        status: CartStatus.success,
        cart: current.copyWithItems(const []),
        isMutating: false,
      ));
    } catch (e) {
      emit(state.copyWith(
        isMutating: false,
        errorMessage: e.toString(),
      ));
    }
  }
}
