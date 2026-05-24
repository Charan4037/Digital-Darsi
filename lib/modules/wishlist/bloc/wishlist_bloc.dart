import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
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
    // Skip the network round-trip when there's no session — the user hasn't
    // logged in yet so the wishlist will always be empty.
    final hasSession = await AuthStorage.instance.hasRefreshToken();
    if (!hasSession) {
      emit(state.copyWith(status: WishlistStatus.success, items: const []));
      return;
    }
    emit(state.copyWith(status: WishlistStatus.loading, clearError: true));
    try {
      final items = await _api.getWishlist();
      emit(state.copyWith(status: WishlistStatus.success, items: items));
    } catch (e) {
      emit(state.copyWith(
        status: WishlistStatus.failure,
        errorMessage: _cleanError(e),
      ));
    }
  }

  Future<void> _onToggle(
    WishlistToggleRequested event,
    Emitter<WishlistState> emit,
  ) async {
    // Guard: check for a valid session before touching the network.
    // The wishlist endpoint requires auth — no token means guaranteed 401.
    final hasSession = await AuthStorage.instance.hasRefreshToken();
    if (!hasSession) {
      emit(state.copyWith(
        errorMessage: 'Please sign in to save items to your wishlist',
      ));
      return;
    }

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
        errorMessage: _cleanError(e),
      ));
    }
  }

  // Dart's Exception.toString() prepends "Exception: " which looks ugly
  // in a snackbar. Strip it so the user sees a clean message.
  static String _cleanError(Object e) {
    final raw = e.toString();
    if (raw.startsWith('Exception: ')) return raw.substring(11);
    return raw;
  }
}
