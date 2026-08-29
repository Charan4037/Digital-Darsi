import 'dart:async' show unawaited;
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/models/saved_address_model.dart';
import '../../../data/services/push_notification_service.dart';
import 'checkout_event.dart';
import 'checkout_state.dart';

/// Drives the 4-step checkout flow: address → shipping → payment → review →
/// placed. Each submit-event calls one or two APIs on [ApiService], and on
/// success advances [CheckoutState.step] to the next stage. Errors emit
/// [CheckoutStatus.failure] with a message but keep the user on the current
/// step so they can retry.
class CheckoutBloc extends Bloc<CheckoutEvent, CheckoutState> {
  final ApiService _api;

  /// True for the preorder-only phase of a two-phase checkout — preorder
  /// items are always paid online (no COD choice), so this bloc skips the
  /// Payment step entirely and, on placing, calls
  /// ApiService.placePreorderOrders instead of ApiService.placeOrder. A
  /// fresh CheckoutBloc/CheckoutScreen with preorderMode: false then
  /// handles whatever regular items remain, exactly like today's flow.
  final bool preorderMode;

  CheckoutBloc({ApiService? api, this.preorderMode = false})
      : _api = api ?? ApiService(),
        super(const CheckoutState()) {
    on<CheckoutStarted>(_onStarted);
    on<CheckoutAddressSubmitted>(_onAddressSubmitted);
    on<CheckoutSavedAddressSelected>(_onSavedAddressSelected);
    on<CheckoutSavedAddressSubmitted>(_onSavedAddressSubmitted);
    on<CheckoutAddNewAddressRequested>(_onAddNewAddressRequested);
    on<CheckoutPickSavedAddressRequested>(_onPickSavedAddressRequested);
    on<CheckoutShippingSelected>(_onShippingSelected);
    on<CheckoutShippingSubmitted>(_onShippingSubmitted);
    on<CheckoutPaymentSelected>(_onPaymentSelected);
    on<CheckoutPaymentSubmitted>(_onPaymentSubmitted);
    on<CheckoutPlaceOrderRequested>(_onPlaceOrder);
    on<CheckoutBackStepRequested>(_onBackStep);
  }

  Future<void> _onStarted(
    CheckoutStarted event,
    Emitter<CheckoutState> emit,
  ) async {
    // Reset to a fresh address step and load the saved-address book in the
    // background. We don't block UX on it — the user can start typing into
    // the form immediately if the list takes too long.
    //
    // The auth check is what decides whether the "save for next time" toggle
    // is offered: a signed-in first-time buyer has an empty address book but
    // MUST still be able to save their first address (otherwise the picker
    // can never populate). Guests can't write to the auth-only address book.
    final isAuthenticated = await AuthStorage.instance.hasValidAccessToken() ||
        await AuthStorage.instance.hasRefreshToken();
    emit(CheckoutState(
      addressMode: AddressMode.loading,
      isAuthenticated: isAuthenticated,
    ));
    try {
      final saved =
          isAuthenticated ? await _api.getSavedAddresses() : const <SavedAddress>[];
      if (saved.isEmpty) {
        // Guest, empty address book, or backend not reachable — drop straight
        // to the form so the user can still check out.
        emit(state.copyWith(
          addressMode: AddressMode.form,
          savedAddresses: const [],
          clearSelectedSavedAddress: true,
        ));
        return;
      }
      // Pre-select the default (or the first one as a fallback) so the
      // "Continue" button is enabled the moment the picker renders.
      final preferred = saved.firstWhere(
        (a) => a.isDefault,
        orElse: () => saved.first,
      );
      emit(state.copyWith(
        addressMode: AddressMode.picker,
        savedAddresses: saved,
        selectedSavedAddress: preferred,
      ));
    } catch (e) {
      // Falling back to the form keeps checkout usable even if the address
      // book endpoint is misbehaving.
      debugPrint('[CheckoutBloc] saved-addresses load failed: $e');
      emit(state.copyWith(
        addressMode: AddressMode.form,
        savedAddresses: const [],
        clearSelectedSavedAddress: true,
      ));
    }
  }

  Future<void> _onAddressSubmitted(
    CheckoutAddressSubmitted event,
    Emitter<CheckoutState> emit,
  ) async {
    emit(state.copyWith(status: CheckoutStatus.loading, clearError: true));
    try {
      // Save into the customer address book FIRST when requested, so a later
      // failure on the cart side still leaves the user with the entry
      // persisted for next time. We don't fail the checkout if the address-
      // book save fails — that's a "nice to have" relative to placing the
      // order; we just warn in logs.
      List<SavedAddress> updatedSaved = state.savedAddresses;
      if (event.saveForNextTime) {
        try {
          final saved = await _api.createSavedAddress(
            SavedAddressInput(
              firstName: event.data.firstName,
              lastName: event.data.lastName,
              email: event.data.email,
              phone: event.data.phone,
              address: event.data.address,
              city: event.data.city,
              state: event.data.state,
              country: event.data.country,
              postcode: event.data.postcode,
              defaultAddress: event.setAsDefault,
            ),
          );
          updatedSaved = [saved, ...state.savedAddresses];
        } catch (e) {
          debugPrint('[CheckoutBloc] address-book save skipped: $e');
        }
      }

      await _api.saveCheckoutAddress(event.data);
      // The backend rotates the cart/session token on checkoutAddress. Re-register
      // the guest FCM token with the new session token now (force=true bypasses the
      // "already registered this FCM token" cache). Without this, checkoutOrder
      // sends the new session token but guest_device_tokens only has the old one.
      unawaited(PushNotificationService.instance.registerWithBackend(force: true));

      if (preorderMode) {
        // No shipping-speed choice for preorder items — delivery already
        // happens at the slot the customer picked, not "within 2 hrs" — so
        // skip straight to Review (see CheckoutService.ComputeGroupOrderTotalsAsync
        // on the API side, which never charges a preorder group for shipping).
        emit(state.copyWith(
          status: CheckoutStatus.success,
          step: CheckoutStep.review,
          address: event.data,
          savedAddresses: updatedSaved,
        ));
        return;
      }

      // Rates depend on the saved destination, so fetch them right away and
      // pre-select the first one (matches the reference app's auto-select).
      final methods = await _api.getShippingMethods();
      emit(state.copyWith(
        status: CheckoutStatus.success,
        step: CheckoutStep.shipping,
        address: event.data,
        savedAddresses: updatedSaved,
        shippingMethods: methods,
        selectedShipping: methods.isNotEmpty ? methods.first : null,
        clearSelectedShipping: methods.isEmpty,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: CheckoutStatus.failure,
        errorMessage: _clean(e),
      ));
    }
  }

  void _onSavedAddressSelected(
    CheckoutSavedAddressSelected event,
    Emitter<CheckoutState> emit,
  ) {
    emit(state.copyWith(
      selectedSavedAddress: event.address,
      clearError: true,
    ));
  }

  Future<void> _onSavedAddressSubmitted(
    CheckoutSavedAddressSubmitted event,
    Emitter<CheckoutState> emit,
  ) async {
    // Same downstream effect as a fresh-form submit — we just don't need to
    // write anything back to the address book.
    final data = event.address.toCheckoutAddressData();
    emit(state.copyWith(
      status: CheckoutStatus.loading,
      selectedSavedAddress: event.address,
      clearError: true,
    ));
    try {
      await _api.saveCheckoutAddress(data);
      unawaited(PushNotificationService.instance.registerWithBackend(force: true));

      if (preorderMode) {
        // No shipping-speed choice for preorder items — see the matching
        // branch in _onAddressSubmitted.
        emit(state.copyWith(
          status: CheckoutStatus.success,
          step: CheckoutStep.review,
          address: data,
        ));
        return;
      }

      final methods = await _api.getShippingMethods();
      emit(state.copyWith(
        status: CheckoutStatus.success,
        step: CheckoutStep.shipping,
        address: data,
        shippingMethods: methods,
        selectedShipping: methods.isNotEmpty ? methods.first : null,
        clearSelectedShipping: methods.isEmpty,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: CheckoutStatus.failure,
        errorMessage: _clean(e),
      ));
    }
  }

  void _onAddNewAddressRequested(
    CheckoutAddNewAddressRequested event,
    Emitter<CheckoutState> emit,
  ) {
    emit(state.copyWith(
      addressMode: AddressMode.form,
      status: CheckoutStatus.idle,
      clearError: true,
    ));
  }

  void _onPickSavedAddressRequested(
    CheckoutPickSavedAddressRequested event,
    Emitter<CheckoutState> emit,
  ) {
    if (state.savedAddresses.isEmpty) return;
    emit(state.copyWith(
      addressMode: AddressMode.picker,
      status: CheckoutStatus.idle,
      clearError: true,
    ));
  }

  void _onShippingSelected(
    CheckoutShippingSelected event,
    Emitter<CheckoutState> emit,
  ) {
    emit(state.copyWith(selectedShipping: event.method, clearError: true));
  }

  Future<void> _onShippingSubmitted(
    CheckoutShippingSubmitted event,
    Emitter<CheckoutState> emit,
  ) async {
    final method = state.selectedShipping;
    if (method == null) {
      emit(state.copyWith(
        status: CheckoutStatus.failure,
        errorMessage: 'Please select a shipping method',
      ));
      return;
    }
    emit(state.copyWith(status: CheckoutStatus.loading, clearError: true));
    try {
      await _api.saveShippingMethod(method.code);
      if (preorderMode) {
        // No payment-method choice for preorder items — always online —
        // so skip straight to Review instead of the Payment step.
        emit(state.copyWith(status: CheckoutStatus.success, step: CheckoutStep.review));
        return;
      }
      final methods = await _api.getPaymentMethods();
      emit(state.copyWith(
        status: CheckoutStatus.success,
        step: CheckoutStep.payment,
        paymentMethods: methods,
        selectedPayment: methods.isNotEmpty ? methods.first : null,
        clearSelectedPayment: methods.isEmpty,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: CheckoutStatus.failure,
        errorMessage: _clean(e),
      ));
    }
  }

  void _onPaymentSelected(
    CheckoutPaymentSelected event,
    Emitter<CheckoutState> emit,
  ) {
    emit(state.copyWith(selectedPayment: event.method, clearError: true));
  }

  Future<void> _onPaymentSubmitted(
    CheckoutPaymentSubmitted event,
    Emitter<CheckoutState> emit,
  ) async {
    final method = state.selectedPayment;
    if (method == null) {
      emit(state.copyWith(
        status: CheckoutStatus.failure,
        errorMessage: 'Please select a payment method',
      ));
      return;
    }
    emit(state.copyWith(status: CheckoutStatus.loading, clearError: true));
    try {
      await _api.savePaymentMethod(method.method);
      emit(state.copyWith(
        status: CheckoutStatus.success,
        step: CheckoutStep.review,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: CheckoutStatus.failure,
        errorMessage: _clean(e),
      ));
    }
  }

  Future<void> _onPlaceOrder(
    CheckoutPlaceOrderRequested event,
    Emitter<CheckoutState> emit,
  ) async {
    emit(state.copyWith(
      step: CheckoutStep.placing,
      status: CheckoutStatus.loading,
      clearError: true,
    ));
    try {
      final orders = preorderMode
          ? await _api.placePreorderOrders(razorpayPayment: event.razorpayPayment!)
          : await _api.placeOrder(razorpayPayment: event.razorpayPayment);
      emit(state.copyWith(
        step: CheckoutStep.placed,
        status: CheckoutStatus.success,
        placedOrders: orders,
      ));
    } catch (e) {
      // Fall back to review so the user can retry — placing is transient.
      emit(state.copyWith(
        step: CheckoutStep.review,
        status: CheckoutStatus.failure,
        errorMessage: _clean(e),
      ));
    }
  }

  void _onBackStep(
    CheckoutBackStepRequested event,
    Emitter<CheckoutState> emit,
  ) {
    final back = switch (state.step) {
      CheckoutStep.shipping => CheckoutStep.address,
      CheckoutStep.payment => CheckoutStep.shipping,
      // No Shipping or Payment step in preorder mode — Review follows
      // Address directly (see _onAddressSubmitted/_onSavedAddressSubmitted).
      CheckoutStep.review => preorderMode ? CheckoutStep.address : CheckoutStep.payment,
      _ => state.step,
    };
    emit(state.copyWith(
      step: back,
      status: CheckoutStatus.idle,
      clearError: true,
    ));
  }

  /// Strip the "Exception: " prefix Flutter adds when you `throw Exception(...)`.
  String _clean(Object e) {
    final s = e.toString();
    const prefix = 'Exception: ';
    return s.startsWith(prefix) ? s.substring(prefix.length) : s;
  }
}
