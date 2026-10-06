import 'package:flutter/foundation.dart';

import '../../../data/models/cart_model.dart';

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

  /// Variant attributes the user chose at the moment of add (e.g. Weight=50g).
  /// Carried separately because Bagisto's add-to-cart response often omits
  /// `additional.attributes` — without this hint the cart row wouldn't be able
  /// to tell the user *which* SKU/variant they're about to order.
  final List<CartItemOption> selectedOptions;

  /// SKU of the variant being added, when known. Mirrors the same need: the
  /// API may not echo it back, but the picker definitely knows it.
  final String? sku;

  const CartItemAdded({
    required this.productId,
    this.quantity = 1,
    this.selectedOptions = const [],
    this.sku,
  });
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

/// Dispatched once an order has been placed and nothing is left in the cart.
/// The server deactivates that cart, so this bloc must drop its own cached
/// cart token and in-memory cart — the checkout's API client clearing its
/// token doesn't reach this bloc's separate client.
class CartOrderPlaced extends CartEvent {
  const CartOrderPlaced();
}

/// Saves the customer's chosen preorder delivery date + time slot for one
/// distinct preorder group (rule) — see ApiService.savePreorderSelection /
/// CheckoutService.SavePreorderSelectionAsync on the API side. A cart can
/// have several groups, each needing its own selection, so [ruleId] scopes
/// this to one of them.
class CartPreorderSlotSelected extends CartEvent {
  final int ruleId;
  final DateTime deliveryDate;
  final int slotId;
  const CartPreorderSlotSelected({required this.ruleId, required this.deliveryDate, required this.slotId});
}
