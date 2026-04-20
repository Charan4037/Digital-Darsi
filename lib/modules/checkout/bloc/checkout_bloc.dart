import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/api/api_service.dart';
import 'checkout_event.dart';
import 'checkout_state.dart';

/// Drives the 4-step checkout flow: address → shipping → payment → review →
/// placed. Each submit-event calls one or two APIs on [ApiService], and on
/// success advances [CheckoutState.step] to the next stage. Errors emit
/// [CheckoutStatus.failure] with a message but keep the user on the current
/// step so they can retry.
class CheckoutBloc extends Bloc<CheckoutEvent, CheckoutState> {
  final ApiService _api;

  CheckoutBloc({ApiService? api})
      : _api = api ?? ApiService(),
        super(const CheckoutState()) {
    on<CheckoutStarted>(_onStarted);
    on<CheckoutAddressSubmitted>(_onAddressSubmitted);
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
    emit(const CheckoutState());
  }

  Future<void> _onAddressSubmitted(
    CheckoutAddressSubmitted event,
    Emitter<CheckoutState> emit,
  ) async {
    emit(state.copyWith(status: CheckoutStatus.loading, clearError: true));
    try {
      await _api.saveCheckoutAddress(event.data);
      // Rates depend on the saved destination, so fetch them right away and
      // pre-select the first one (matches the reference app's auto-select).
      final methods = await _api.getShippingMethods();
      emit(state.copyWith(
        status: CheckoutStatus.success,
        step: CheckoutStep.shipping,
        address: event.data,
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
      final order =
          await _api.placeOrder(razorpayPayment: event.razorpayPayment);
      emit(state.copyWith(
        step: CheckoutStep.placed,
        status: CheckoutStatus.success,
        placedOrder: order,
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
      CheckoutStep.review => CheckoutStep.payment,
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
