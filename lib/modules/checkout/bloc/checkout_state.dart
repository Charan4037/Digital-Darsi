import '../../../data/models/checkout_models.dart';
import '../../../data/models/saved_address_model.dart';

/// Linear progression of checkout steps. `placing` is a transient state used
/// so the UI can show a full-screen spinner while the place-order request is
/// in flight; `placed` is terminal.
enum CheckoutStep { address, shipping, payment, review, placing, placed }

/// Sub-mode of the address step. We start in [loading] while we look up the
/// customer's address book, then move to either [picker] (entries exist) or
/// [form] (no entries / guest user). The user can toggle between picker and
/// form during the step.
enum AddressMode { loading, picker, form }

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

  /// Sub-mode of the address step. Drives whether the UI shows the saved-
  /// address picker, the inline form, or a loading spinner while we fetch
  /// the address book.
  final AddressMode addressMode;

  /// Whether the shopper is signed in. Determined once on checkout start.
  /// Gates the "save this address for next time" option — guests can't write
  /// to the (auth-only) address book, but a signed-in first-time buyer must
  /// still be offered the save toggle even though their book is empty.
  final bool isAuthenticated;

  /// The customer's address book, fetched on entry to checkout. Empty for
  /// guests or when the fetch failed silently.
  final List<SavedAddress> savedAddresses;

  /// The picker's current selection. Pre-set to the default address (or the
  /// first one) when the address book loads, and updated when the user taps a
  /// different tile.
  final SavedAddress? selectedSavedAddress;

  final List<ShippingMethod> shippingMethods;
  final ShippingMethod? selectedShipping;

  final List<PaymentMethod> paymentMethods;
  final PaymentMethod? selectedPayment;

  /// The order(s) resulting from placing this checkout. Normally one entry;
  /// a cart mixing regular and preorder items produces two (see
  /// ApiService.placeOrder), since they can't share one delivery promise.
  final List<PlacedOrder> placedOrders;

  const CheckoutState({
    this.step = CheckoutStep.address,
    this.status = CheckoutStatus.idle,
    this.errorMessage,
    this.address,
    this.addressMode = AddressMode.loading,
    this.isAuthenticated = false,
    this.savedAddresses = const [],
    this.selectedSavedAddress,
    this.shippingMethods = const [],
    this.selectedShipping,
    this.paymentMethods = const [],
    this.selectedPayment,
    this.placedOrders = const [],
  });

  bool get isLoading => status == CheckoutStatus.loading;

  CheckoutState copyWith({
    CheckoutStep? step,
    CheckoutStatus? status,
    String? errorMessage,
    bool clearError = false,
    CheckoutAddressData? address,
    AddressMode? addressMode,
    bool? isAuthenticated,
    List<SavedAddress>? savedAddresses,
    SavedAddress? selectedSavedAddress,
    bool clearSelectedSavedAddress = false,
    List<ShippingMethod>? shippingMethods,
    ShippingMethod? selectedShipping,
    bool clearSelectedShipping = false,
    List<PaymentMethod>? paymentMethods,
    PaymentMethod? selectedPayment,
    bool clearSelectedPayment = false,
    List<PlacedOrder>? placedOrders,
  }) {
    return CheckoutState(
      step: step ?? this.step,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      address: address ?? this.address,
      addressMode: addressMode ?? this.addressMode,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      savedAddresses: savedAddresses ?? this.savedAddresses,
      selectedSavedAddress: clearSelectedSavedAddress
          ? null
          : (selectedSavedAddress ?? this.selectedSavedAddress),
      shippingMethods: shippingMethods ?? this.shippingMethods,
      selectedShipping: clearSelectedShipping
          ? null
          : (selectedShipping ?? this.selectedShipping),
      paymentMethods: paymentMethods ?? this.paymentMethods,
      selectedPayment: clearSelectedPayment
          ? null
          : (selectedPayment ?? this.selectedPayment),
      placedOrders: placedOrders ?? this.placedOrders,
    );
  }
}
