import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/cart_model.dart';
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
      emit(state.copyWith(
        status: CartStatus.success,
        cart: cart ?? state.cart,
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
      } else if (state.cart == null) {
        merged = incoming;
      } else {
        final combined = <CartItemModel>[
          ...state.cart!.items,
          ...incoming.items,
        ];
        merged = state.cart!.copyWithItems(combined);
      }
      emit(state.copyWith(
        status: CartStatus.success,
        cart: merged ?? state.cart,
        clearAddingProduct: true,
        lastActionMessage: result.message,
      ));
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
    final updated = current.items
        .map((i) => i.id == event.cartItemId
            ? i.copyWith(quantity: event.quantity)
            : i)
        .toList();
    emit(state.copyWith(
      status: CartStatus.success,
      cart: current.copyWithItems(updated),
    ));
  }

  Future<void> _onRemoved(
    CartItemRemoved event,
    Emitter<CartState> emit,
  ) async {
    final current = state.cart;
    if (current == null) return;
    final remaining =
        current.items.where((i) => i.id != event.cartItemId).toList();
    emit(state.copyWith(
      status: CartStatus.success,
      cart: current.copyWithItems(remaining),
    ));
  }

  Future<void> _onCleared(CartCleared event, Emitter<CartState> emit) async {
    final current = state.cart;
    if (current == null) return;
    emit(state.copyWith(
      status: CartStatus.success,
      cart: current.copyWithItems(const []),
    ));
  }
}
