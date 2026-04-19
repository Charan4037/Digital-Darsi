import '../../../data/models/checkout_models.dart';

/// Linear progression of checkout steps. `placing` is a transient state used
/// so the UI can show a full-screen spinner while the place-order request is
/// in flight; `placed` is terminal.
enum CheckoutStep { address, shipping, payment, review, placing, placed }

/// Async status of the current step (independent of which step the user is
/// on). `loading` means a request is in flight for the step the user just
/// submitted.
enum CheckoutStatus { idle, loading, success, failure }

class CheckoutState {
  final CheckoutStep step;
  final CheckoutStatus status;
  final String? errorMessage;

  /// Address the user entered on the Address step, kept so we can echo it
  /// back on the Review step.
  final CheckoutAddressData? address;

  final List<ShippingMethod> shippingMethods;
  final ShippingMethod? selectedShipping;

  final List<PaymentMethod> paymentMethods;
  final PaymentMethod? selectedPayment;

  final PlacedOrder? placedOrder;

  const CheckoutState({
    this.step = CheckoutStep.address,
    this.status = CheckoutStatus.idle,
    this.errorMessage,
    this.address,
    this.shippingMethods = const [],
    this.selectedShipping,
    this.paymentMethods = const [],
    this.selectedPayment,
    this.placedOrder,
  });

  bool get isLoading => status == CheckoutStatus.loading;

  CheckoutState copyWith({
    CheckoutStep? step,
    CheckoutStatus? status,
    String? errorMessage,
    bool clearError = false,
    CheckoutAddressData? address,
    List<ShippingMethod>? shippingMethods,
    ShippingMethod? selectedShipping,
    bool clearSelectedShipping = false,
    List<PaymentMethod>? paymentMethods,
    PaymentMethod? selectedPayment,
    bool clearSelectedPayment = false,
    PlacedOrder? placedOrder,
  }) {
    return CheckoutState(
      step: step ?? this.step,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      address: address ?? this.address,
      shippingMethods: shippingMethods ?? this.shippingMethods,
      selectedShipping: clearSelectedShipping
          ? null
          : (selectedShipping ?? this.selectedShipping),
      paymentMethods: paymentMethods ?? this.paymentMethods,
      selectedPayment: clearSelectedPayment
          ? null
          : (selectedPayment ?? this.selectedPayment),
      placedOrder: placedOrder ?? this.placedOrder,
    );
  }
}
