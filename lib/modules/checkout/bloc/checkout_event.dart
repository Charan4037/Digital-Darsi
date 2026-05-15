import '../../../data/models/checkout_models.dart';
import '../../../data/models/saved_address_model.dart';

/// Events consumed by [CheckoutBloc]. The checkout flow is a linear state
/// machine: address → shipping → payment → review → placed. Each submit event
/// fires the corresponding API call, and on success the bloc advances to the
/// next step.
abstract class CheckoutEvent {
  const CheckoutEvent();
}

/// Fired once when the checkout screen mounts. Nothing needs to be fetched
/// up-front (guest flow shows the address form immediately), but we keep this
/// event so callers can trigger a "fresh start" explicitly.
class CheckoutStarted extends CheckoutEvent {
  const CheckoutStarted();
}

/// User submitted the address form. The bloc POSTs it, then fetches shipping
/// methods (since rates depend on the destination) before advancing.
///
/// When [saveForNextTime] is true AND the user is authenticated, the bloc
/// also writes the address to the customer's address book so it shows up on
/// the next checkout. [setAsDefault] requests that the saved entry be marked
/// as the new default (ignored when [saveForNextTime] is false).
class CheckoutAddressSubmitted extends CheckoutEvent {
  final CheckoutAddressData data;
  final bool saveForNextTime;
  final bool setAsDefault;
  const CheckoutAddressSubmitted(
    this.data, {
    this.saveForNextTime = false,
    this.setAsDefault = false,
  });
}

/// User tapped a tile in the saved-address picker. Pure state update — the
/// bloc updates the highlighted selection but does NOT advance the step.
class CheckoutSavedAddressSelected extends CheckoutEvent {
  final SavedAddress address;
  const CheckoutSavedAddressSelected(this.address);
}

/// User confirmed their picked saved address by tapping "Continue". The bloc
/// submits a copy to the cart's billing/shipping rows and advances to
/// shipping — same downstream effect as [CheckoutAddressSubmitted] but no
/// save-back to the address book.
class CheckoutSavedAddressSubmitted extends CheckoutEvent {
  final SavedAddress address;
  const CheckoutSavedAddressSubmitted(this.address);
}

/// Switch the address step from the picker to the inline "add new" form.
/// Used when the user has saved addresses but wants to enter a different one
/// without leaving the checkout flow.
class CheckoutAddNewAddressRequested extends CheckoutEvent {
  const CheckoutAddNewAddressRequested();
}

/// Switch back from the inline form to the saved-address picker (the user
/// changed their mind). No effect when the user has no saved addresses.
class CheckoutPickSavedAddressRequested extends CheckoutEvent {
  const CheckoutPickSavedAddressRequested();
}

/// User tapped a shipping method in the list.
class CheckoutShippingSelected extends CheckoutEvent {
  final ShippingMethod method;
  const CheckoutShippingSelected(this.method);
}

/// User confirmed the selected shipping method. The bloc POSTs the choice,
/// then fetches payment methods before advancing.
class CheckoutShippingSubmitted extends CheckoutEvent {
  const CheckoutShippingSubmitted();
}

class CheckoutPaymentSelected extends CheckoutEvent {
  final PaymentMethod method;
  const CheckoutPaymentSelected(this.method);
}

class CheckoutPaymentSubmitted extends CheckoutEvent {
  const CheckoutPaymentSubmitted();
}

/// Final step: place the order. If [razorpayPayment] is supplied the bloc
/// forwards the payment ids to the backend so it can link the transaction to
/// the order row. For COD / offline methods this is null.
class CheckoutPlaceOrderRequested extends CheckoutEvent {
  final RazorpayPaymentDetails? razorpayPayment;
  const CheckoutPlaceOrderRequested({this.razorpayPayment});
}

/// Move back one step (e.g., from shipping back to address to fix a typo).
class CheckoutBackStepRequested extends CheckoutEvent {
  const CheckoutBackStepRequested();
}
