import 'package:flutter/foundation.dart';

@immutable
abstract class WishlistEvent {
  const WishlistEvent();
}

class WishlistLoadRequested extends WishlistEvent {
  const WishlistLoadRequested();
}

/// Toggle a product's saved state: adds if absent, removes if present.
class WishlistToggleRequested extends WishlistEvent {
  final int productId;
  const WishlistToggleRequested(this.productId);
}
