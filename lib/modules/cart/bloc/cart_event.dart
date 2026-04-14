import 'package:flutter/foundation.dart';

@immutable
abstract class CartEvent {
  const CartEvent();
}

class CartLoadRequested extends CartEvent {
  const CartLoadRequested();
}

class CartItemAdded extends CartEvent {
  final int productId;
  final int quantity;
  const CartItemAdded({required this.productId, this.quantity = 1});
}

class CartItemQuantityChanged extends CartEvent {
  final int cartItemId;
  final int quantity;
  const CartItemQuantityChanged({
    required this.cartItemId,
    required this.quantity,
  });
}

class CartItemRemoved extends CartEvent {
  final int cartItemId;
  const CartItemRemoved(this.cartItemId);
}

class CartCleared extends CartEvent {
  const CartCleared();
}
