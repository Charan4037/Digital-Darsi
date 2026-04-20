import '../../../data/models/checkout_models.dart';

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
class CheckoutAddressSubmitted extends CheckoutEvent {
  final CheckoutAddressData data;
  const CheckoutAddressSubmitted(this.data);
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
