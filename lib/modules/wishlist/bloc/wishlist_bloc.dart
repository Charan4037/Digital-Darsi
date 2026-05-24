import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/api/api_service.dart';
import 'wishlist_event.dart';
import 'wishlist_state.dart';

class WishlistBloc extends Bloc<WishlistEvent, WishlistState> {
  final ApiService _api;

  WishlistBloc({ApiService? api})
      : _api = api ?? ApiService(),
        super(const WishlistState()) {
    on<WishlistLoadRequested>(_onLoad);
    on<WishlistToggleRequested>(_onToggle);
  }

  Future<void> _onLoad(
    WishlistLoadRequested event,
    Emitter<WishlistState> emit,
  ) async {
    emit(state.copyWith(status: WishlistStatus.loading, clearError: true));
    try {
      final items = await _api.getWishlist();
      emit(state.copyWith(status: WishlistStatus.success, items: items));
    } catch (e) {
      emit(state.copyWith(
        status: WishlistStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onToggle(
    WishlistToggleRequested event,
    Emitter<WishlistState> emit,
  ) async {
    emit(state.copyWith(togglingProductId: event.productId, clearError: true));
    try {
      final existing = state.findByProductId(event.productId);
      if (existing != null) {
        await _api.removeFromWishlist(existing.id);
        final updated =
            state.items.where((i) => i.id != existing.id).toList();
        emit(state.copyWith(
          items: updated,
          clearToggling: true,
          lastActionMessage: 'Removed from wishlist',
        ));
      } else {
        await _api.addToWishlist(event.productId);
        // Reload to get the full product details for the new wishlist row.
        final items = await _api.getWishlist();
        emit(state.copyWith(
          items: items,
          clearToggling: true,
          lastActionMessage: 'Added to wishlist',
        ));
      }
    } catch (e) {
      emit(state.copyWith(
        clearToggling: true,
        errorMessage: e.toString(),
      ));
    }
  }
}
