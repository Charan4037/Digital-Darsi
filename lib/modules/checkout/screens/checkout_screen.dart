import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/cart_model.dart';
import '../../../data/models/checkout_models.dart';
import '../../../data/models/order_history_model.dart';
import '../../../data/models/saved_address_model.dart';
import '../../../data/storage/order_history_storage.dart';
import '../../../utils/core/core.dart';
import '../../../utils/payment/razorpay_service.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;
import '../../addresses/widgets/address_form.dart';
import '../../cart/bloc/cart_bloc.dart';
import '../../cart/bloc/cart_event.dart';
import '../bloc/checkout_bloc.dart';
import '../bloc/checkout_event.dart';
import '../bloc/checkout_state.dart';
import 'order_success_screen.dart';

/// Backend identifier Bagisto uses for the "money transfer" payment module.
/// We treat it as the online-payment slot and route it through Razorpay.
const String _kOnlinePaymentMethod = 'moneytransfer';

/// Display overrides: the backend returns "Money Transfer" as the method
/// title but we surface it to the user as "Pay Online" and route the flow
/// through Razorpay on Place Order.
String _paymentDisplayTitle(PaymentMethod m) =>
    m.method == _kOnlinePaymentMethod ? 'Pay Online' : m.title;

String? _paymentDisplaySubtitle(PaymentMethod m) =>
    m.method == _kOnlinePaymentMethod
        ? 'Credit/Debit card, UPI, Netbanking, Wallets'
        : m.description;

bool _isOnlinePayment(PaymentMethod? m) =>
    m != null && m.method == _kOnlinePaymentMethod;

/// Single-screen checkout with 4 internal sub-steps (Address → Shipping →
/// Payment → Review). Kept in one screen rather than 4 so the stepper stays
/// visible at the top and we don't have to thread the bloc through a route
/// stack.
///
/// This screen reads the current cart from [CartBloc] (provided by the
/// parent) and owns a [CheckoutBloc] it creates here. On successful order
/// placement it navigates to [OrderSuccessScreen] and clears the cart.
class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CheckoutBloc()..add(const CheckoutStarted()),
      child: const _CheckoutView(),
    );
  }
}

class _CheckoutView extends StatelessWidget {
  const _CheckoutView();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final bloc = context.read<CheckoutBloc>();
        if (bloc.state.step == CheckoutStep.address) {
          Navigator.of(context).pop();
        } else {
          bloc.add(const CheckoutBackStepRequested());
        }
      },
      child: Scaffold(
      backgroundColor: kPageBg,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'Checkout',
          style: TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: BlocConsumer<CheckoutBloc, CheckoutState>(
          listenWhen: (prev, curr) =>
              prev.step != curr.step ||
              (prev.errorMessage != curr.errorMessage &&
                  curr.errorMessage != null),
          listener: (context, state) {
            if (state.errorMessage != null &&
                state.status == CheckoutStatus.failure) {
              if (CoreUtils.isServiceAreaError(state.errorMessage!)) {
                CoreUtils.showServiceAreaDialog(context, state.errorMessage!);
              } else {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text(state.errorMessage!),
                    backgroundColor: AppColors.errorColor,
                  ));
              }
            }
            if (state.step == CheckoutStep.placed &&
                state.placedOrder != null) {
              // Snapshot the order into local history BEFORE clearing the
              // cart — once CartCleared fires, state.cart items are gone.
              // BagistoApi has no guest-facing order lookup endpoint, so the
              // My Orders screen reads exclusively from this local store.
              final cartState = context.read<CartBloc>().state;
              _saveOrderToHistory(state, cartState.cart);

              context.read<CartBloc>().add(const CartCleared());
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) =>
                      OrderSuccessScreen(order: state.placedOrder!),
                ),
              );
            }
          },
          builder: (context, state) {
            return Column(
              children: [
                _StepIndicator(step: state.step),
                Expanded(child: _buildStepBody(context, state)),
              ],
            );
          },
        ),
      ),
    ),
    );
  }

  /// Builds an [OrderHistoryEntry] from everything we know about the just-
  /// placed order and writes it to [OrderHistoryStorage]. Fire-and-forget —
  /// if persistence fails the order still succeeded, so we don't surface an
  /// error to the user.
  void _saveOrderToHistory(CheckoutState state, CartModel? cart) {
    final placed = state.placedOrder;
    if (placed == null) return;

    final items = (cart?.items ?? const <CartItemModel>[])
        .map((i) => OrderHistoryItem(
              id: i.id,
              productId: i.productId,
              name: i.name,
              quantity: i.quantity,
              price: i.price,
              formattedPrice: i.formattedPrice,
              total: i.total,
              formattedTotal: i.formattedTotal,
              imageUrl: i.baseImageUrl,
            ))
        .toList();

    final addr = state.address == null
        ? null
        : OrderHistoryAddress(
            fullName: state.address!.fullName,
            address: state.address!.address,
            city: state.address!.city,
            state: state.address!.state,
            country: state.address!.country,
            postcode: state.address!.postcode,
            phone: state.address!.phone,
            email: state.address!.email,
          );

    final double shippingPrice = state.selectedShipping?.price ?? 0;
    final double grandTotalWithShipping =
        (cart?.grandTotal ?? 0) + shippingPrice;

    final entry = OrderHistoryEntry(
      incrementId: placed.incrementId ?? placed.id?.toString() ?? '—',
      orderId: placed.id,
      placedAt: DateTime.now(),
      status: 'pending',
      grandTotal: grandTotalWithShipping,
      formattedGrandTotal:
          '₹${grandTotalWithShipping.toStringAsFixed(0)}',
      subTotal: cart?.subTotal ?? 0,
      formattedSubTotal: cart?.formattedSubTotal,
      taxTotal: cart?.taxTotal ?? 0,
      discountAmount: cart?.discountAmount ?? 0,
      itemsCount: cart?.itemsCount ?? items.length,
      items: items,
      address: addr,
      shippingMethodTitle: state.selectedShipping?.title,
      paymentMethodTitle: state.selectedPayment == null
          ? null
          : _paymentDisplayTitle(state.selectedPayment!),
      paymentMethodCode: state.selectedPayment?.method,
    );

    // Intentional fire-and-forget — the screen has already navigated away
    // by the time this future resolves.
    OrderHistoryStorage.add(entry);
  }

  Widget _buildStepBody(BuildContext context, CheckoutState state) {
    switch (state.step) {
      case CheckoutStep.address:
        return _AddressStep(state: state);
      case CheckoutStep.shipping:
        return _ShippingStep(state: state);
      case CheckoutStep.payment:
        return _PaymentStep(state: state);
      case CheckoutStep.review:
        return _ReviewStep(state: state);
      case CheckoutStep.placing:
        return const _PlacingOverlay();
      case CheckoutStep.placed:
        // Transient — the listener above navigates away. Show a spinner so
        // the frame between "placed" and navigation isn't blank.
        return const Center(child: CircularProgressIndicator());
    }
  }
}

// =============================================================================
// Step indicator — 4 numbered dots at the top of the screen
// =============================================================================

class _StepIndicator extends StatelessWidget {
  final CheckoutStep step;
  const _StepIndicator({required this.step});

  static const _labels = ['Address', 'Shipping', 'Payment', 'Review'];

  int get _index {
    switch (step) {
      case CheckoutStep.address:
        return 0;
      case CheckoutStep.shipping:
        return 1;
      case CheckoutStep.payment:
        return 2;
      case CheckoutStep.review:
      case CheckoutStep.placing:
      case CheckoutStep.placed:
        return 3;
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _index;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        children: List.generate(_labels.length * 2 - 1, (i) {
          if (i.isOdd) {
            final leftDone = (i ~/ 2) < current;
            return Expanded(
              child: Container(
                height: 2,
                color: leftDone
                    ? AppColors.primaryColor
                    : AppColors.borderColor,
              ),
            );
          }
          final idx = i ~/ 2;
          final done = idx < current;
          final active = idx == current;
          final color = (done || active)
              ? AppColors.primaryColor
              : AppColors.borderColor;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: (done || active) ? color : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 2),
                ),
                alignment: Alignment.center,
                child: done
                    ? const Icon(Icons.check, size: 16, color: Colors.white)
                    : Text(
                        '${idx + 1}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: active
                              ? Colors.white
                              : AppColors.secondaryTextColor,
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                _labels[idx],
                style: TextStyle(
                  fontSize: 11,
                  color: active
                      ? AppColors.textColor
                      : AppColors.secondaryTextColor,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

// =============================================================================
// Step 1 — Address (saved-address picker OR inline form, depending on whether
// the user has any saved addresses)
// =============================================================================

class _AddressStep extends StatelessWidget {
  final CheckoutState state;
  const _AddressStep({required this.state});

  @override
  Widget build(BuildContext context) {
    switch (state.addressMode) {
      case AddressMode.loading:
        return const Center(
          child: CircularProgressIndicator(color: AppColors.primaryColor),
        );
      case AddressMode.picker:
        return _SavedAddressPicker(state: state);
      case AddressMode.form:
        return _AddressFormStep(state: state);
    }
  }
}

/// Saved-address picker shown when the user already has at least one entry
/// in their address book. Tapping a tile selects it (radio); tapping
/// "Add new address" switches the step into form mode.
class _SavedAddressPicker extends StatelessWidget {
  final CheckoutState state;
  const _SavedAddressPicker({required this.state});

  @override
  Widget build(BuildContext context) {
    final addresses = state.savedAddresses;
    final selected = state.selectedSavedAddress;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              const _SectionTitle('Choose Delivery Address'),
              const SizedBox(height: 12),
              for (final a in addresses) ...[
                _SavedAddressTile(
                  address: a,
                  selected: selected?.id == a.id,
                  // Tapping a tile (or the radio) just changes the highlight.
                  // The user explicitly confirms with the Continue bar — same
                  // pattern the shipping/payment steps use.
                  onTap: () => context
                      .read<CheckoutBloc>()
                      .add(CheckoutSavedAddressSelected(a)),
                ),
                const SizedBox(height: 12),
              ],
              _AddNewAddressTile(
                onTap: () => context
                    .read<CheckoutBloc>()
                    .add(const CheckoutAddNewAddressRequested()),
              ),
            ],
          ),
        ),
        _ContinueBar(
          label: 'Continue to Shipping',
          isLoading: state.isLoading,
          onPressed: selected == null
              ? null
              : () => context
                  .read<CheckoutBloc>()
                  .add(CheckoutSavedAddressSubmitted(selected)),
        ),
      ],
    );
  }
}

class _SavedAddressTile extends StatelessWidget {
  final SavedAddress address;
  final bool selected;
  final VoidCallback onTap;

  const _SavedAddressTile({
    required this.address,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primaryColor : AppColors.borderColor,
            width: selected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected
                  ? AppColors.primaryColor
                  : AppColors.tertiaryTextColor,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          address.fullName.isEmpty
                              ? 'Saved address'
                              : address.fullName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textColor,
                          ),
                        ),
                      ),
                      if (address.isDefault)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color:
                                AppColors.primaryColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'Default',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryColor,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    address.address,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryTextColor,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address.singleLine,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.secondaryTextColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address.phone,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.secondaryTextColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddNewAddressTile extends StatelessWidget {
  final VoidCallback onTap;
  const _AddNewAddressTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppColors.borderColor,
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.primaryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.add,
                color: AppColors.primaryColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Add a new address',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textColor,
                ),
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios,
              size: 14,
              color: AppColors.secondaryTextColor,
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline address form — shown when the user is a guest, has no saved
/// addresses, or chose "Add new" from the picker. Submits via
/// [CheckoutAddressSubmitted], optionally asking the bloc to persist the
/// entry to the customer's address book.
class _AddressFormStep extends StatelessWidget {
  final CheckoutState state;
  const _AddressFormStep({required this.state});

  /// When the user has saved addresses already, we offer a "Back to saved
  /// addresses" link at the top so the form isn't a dead end.
  bool get _canReturnToPicker => state.savedAddresses.isNotEmpty;

  /// Offer the "save for next time" toggle to any signed-in shopper — including
  /// a first-time buyer with an empty address book. Guests can't write to the
  /// auth-only address book, so they don't see it.
  bool get _showSaveOption => state.isAuthenticated;

  @override
  Widget build(BuildContext context) {
    // Slightly different submit label depending on whether the form is the
    // only path (no saved addresses) or an "add new" branch off the picker.
    final submitLabel = _canReturnToPicker
        ? 'Use this address & continue'
        : 'Continue to Shipping';
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + keyboardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_canReturnToPicker)
            TextButton.icon(
              onPressed: () => context
                  .read<CheckoutBloc>()
                  .add(const CheckoutPickSavedAddressRequested()),
              icon: const Icon(
                Icons.arrow_back,
                size: 18,
                color: AppColors.primaryColor,
              ),
              label: const Text(
                'Back to saved addresses',
                style: TextStyle(
                  color: AppColors.primaryColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          const _SectionTitle('Shipping Address'),
          const SizedBox(height: 12),
          AddressFormWidget(
            initial: null,
            submitLabel: submitLabel,
            showSaveCheckbox: _showSaveOption,
            initialSaveForNextTime: true,
            isLoading: state.isLoading,
            onSubmit: (input, {
              required saveForNextTime,
              required setAsDefault,
            }) {
              final data = CheckoutAddressData(
                firstName: input.firstName,
                lastName: input.lastName,
                email: input.email,
                phone: input.phone,
                address: input.address,
                city: input.city,
                state: input.state,
                country: input.country,
                postcode: input.postcode,
              );
              context.read<CheckoutBloc>().add(
                    CheckoutAddressSubmitted(
                      data,
                      // Guests can't write to the auth-only address book, so
                      // gate the save-back on real auth state, not on whether
                      // the book already has entries.
                      saveForNextTime:
                          state.isAuthenticated && saveForNextTime,
                      setAsDefault: state.isAuthenticated && setAsDefault,
                    ),
                  );
            },
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Step 2 — Shipping method picker
// =============================================================================

class _ShippingStep extends StatelessWidget {
  final CheckoutState state;
  const _ShippingStep({required this.state});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: state.shippingMethods.isEmpty
              ? const _EmptyNotice(
                  icon: Icons.local_shipping_outlined,
                  title: 'No shipping methods available',
                  subtitle:
                      'Please check your address and try again.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: state.shippingMethods.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return const Padding(
                        padding: EdgeInsets.only(bottom: 4),
                        child: _SectionTitle('Choose Shipping'),
                      );
                    }
                    final m = state.shippingMethods[index - 1];
                    final selected = state.selectedShipping?.code == m.code;
                    return _SelectableTile(
                      selected: selected,
                      onTap: () => context
                          .read<CheckoutBloc>()
                          .add(CheckoutShippingSelected(m)),
                      title: m.title,
                      eta: m.etaLabel,
                      trailing: m.displayPrice,
                    );
                  },
                ),
        ),
        _ContinueBar(
          label: 'Continue to Payment',
          isLoading: state.isLoading,
          onBack: () => context
              .read<CheckoutBloc>()
              .add(const CheckoutBackStepRequested()),
          onPressed: state.selectedShipping == null
              ? null
              : () => context
                  .read<CheckoutBloc>()
                  .add(const CheckoutShippingSubmitted()),
        ),
      ],
    );
  }
}

// =============================================================================
// Step 3 — Payment method picker
// =============================================================================

class _PaymentStep extends StatelessWidget {
  final CheckoutState state;
  const _PaymentStep({required this.state});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: state.paymentMethods.isEmpty
              ? const _EmptyNotice(
                  icon: Icons.payment_outlined,
                  title: 'No payment methods available',
                  subtitle:
                      'Your store has no enabled payment methods — please contact support.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: state.paymentMethods.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return const Padding(
                        padding: EdgeInsets.only(bottom: 4),
                        child: _SectionTitle('Choose Payment Method'),
                      );
                    }
                    final m = state.paymentMethods[index - 1];
                    final selected =
                        state.selectedPayment?.method == m.method;
                    return _SelectableTile(
                      selected: selected,
                      onTap: () => context
                          .read<CheckoutBloc>()
                          .add(CheckoutPaymentSelected(m)),
                      title: _paymentDisplayTitle(m),
                      subtitle: _paymentDisplaySubtitle(m),
                    );
                  },
                ),
        ),
        _ContinueBar(
          label: 'Review Order',
          isLoading: state.isLoading,
          onBack: () => context
              .read<CheckoutBloc>()
              .add(const CheckoutBackStepRequested()),
          onPressed: state.selectedPayment == null
              ? null
              : () => context
                  .read<CheckoutBloc>()
                  .add(const CheckoutPaymentSubmitted()),
        ),
      ],
    );
  }
}

// =============================================================================
// Step 4 — Review & place order
// =============================================================================

class _ReviewStep extends StatefulWidget {
  final CheckoutState state;
  const _ReviewStep({required this.state});

  @override
  State<_ReviewStep> createState() => _ReviewStepState();
}

class _ReviewStepState extends State<_ReviewStep> {
  /// Local flag for the window between opening Razorpay and receiving its
  /// callback. The bloc's own loading state doesn't cover this gap since the
  /// gateway runs outside our async code.
  bool _gatewayInFlight = false;

  final ApiService _api = ApiService();

  /// Orchestrates the full online-payment flow:
  ///   1. Fetch the gateway config (public key) from the backend.
  ///   2. Ask the backend to create a Razorpay Order for this cart.
  ///   3. Open the Razorpay sheet with the server-issued order id.
  ///   4. On success, ask the backend to verify the signature.
  ///   5. Only then dispatch [CheckoutPlaceOrderRequested] with the payment
  ///      ids so the order is linked to the transaction.
  ///
  /// If any of the optional backend endpoints (config / create-order / verify)
  /// return 404 we fall back gracefully — see inline comments — so the app
  /// remains functional during the backend rollout. Production must have all
  /// three wired; fallbacks log a warning.
  ///
  /// COD / offline methods skip the gateway entirely and call place-order
  /// directly.
  Future<void> _onPlaceOrder() async {
    final cartState = context.read<CartBloc>().state;
    final cart = cartState.cart;
    final state = widget.state;

    if (!_isOnlinePayment(state.selectedPayment) || cart == null) {
      context
          .read<CheckoutBloc>()
          .add(const CheckoutPlaceOrderRequested());
      return;
    }

    // Include the selected shipping fee in the Razorpay charge. Cart totals
    // are recomputed locally (see CartBloc), so cart.grandTotal does not yet
    // include shipping — we add it here.
    final double shippingPrice = state.selectedShipping?.price ?? 0;
    final double payableTotal = cart.grandTotal + shippingPrice;

    if (payableTotal <= 0) {
      _showError('Cart total is zero — nothing to charge.');
      return;
    }

    setState(() => _gatewayInFlight = true);
    try {
      // Step 1 — fetch the public key. The backend owns the test↔live toggle
      // and whether online payment is enabled at all; flipping either is a
      // DB change, not an app release. No local fallback key — if the
      // backend says online payment isn't usable, we refuse to proceed
      // rather than silently opening the gateway with a stale test key.
      final config = await _api.getPaymentGatewayConfig();
      final razorpayCfg = config?.razorpay;
      if (razorpayCfg?.isUsable != true) {
        if (!mounted) return;
        _showError('Online payment is currently unavailable. Please choose Cash on Delivery.');
        return;
      }

      // Step 2 — let the backend create the Razorpay Order. The order_id it
      // returns is what makes server-side signature verification possible —
      // without it there is no verified payment, so we refuse to proceed.
      RazorpayOrder? serverOrder;
      try {
        serverOrder = await _api.createRazorpayOrder(
          amount: payableTotal,
          cartId: cart.id,
          currency: razorpayCfg?.currency ?? 'INR',
        );
      } catch (e) {
        if (!mounted) return;
        _showError('Could not start payment: ${_clean(e)}');
        return;
      }
      if (serverOrder == null) {
        if (!mounted) return;
        _showError('Online payment is temporarily unavailable — try Cash on Delivery or again shortly.');
        return;
      }

      // The backend may echo a different keyId in the order response (useful
      // when the key is tied to the account that owns the order). Prefer it.
      final effectiveKey = serverOrder.keyId.isNotEmpty ? serverOrder.keyId : razorpayCfg!.keyId;

      // Step 3 — pop the gateway.
      final service = RazorpayService();
      RazorpayResult result;
      try {
        result = await service.pay(
          keyId: effectiveKey,
          amount: serverOrder.amountInRupees,
          currency: serverOrder.currency,
          razorpayOrderId: serverOrder.orderId,
          orderDescription:
              'Order for ${cart.itemsCount} item${cart.itemsCount == 1 ? '' : 's'}',
          name: state.address?.fullName ?? 'Customer',
          email: state.address?.email ?? '',
          contact: state.address?.phone ?? '',
        );
      } finally {
        service.dispose();
      }

      if (!mounted) return;
      if (!result.ok) {
        if (!result.isCancelled) {
          _showError('Payment failed: ${result.message ?? 'unknown'}');
        }
        return;
      }

      final details = RazorpayPaymentDetails(
        paymentId: result.paymentId ?? '',
        orderId: result.orderId ?? serverOrder.orderId,
        signature: result.signature,
      );

      // Step 4 — signature verification. This is a fast-fail UX check only —
      // CheckoutPlaceOrderRequested below re-verifies the same signature
      // server-side regardless, so a missing/failed check here must block,
      // never silently proceed.
      final verified = await _api.verifyRazorpayPayment(details);
      if (!mounted) return;
      if (verified != true) {
        _showError('Payment verification failed. Please contact support if you were charged.');
        return;
      }

      // Step 5 — place the order with the razorpay ids attached.
      if (!mounted) return;
      context.read<CheckoutBloc>().add(
            CheckoutPlaceOrderRequested(razorpayPayment: details),
          );
    } finally {
      if (mounted) setState(() => _gatewayInFlight = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: AppColors.errorColor,
      ));
  }

  String _clean(Object e) {
    final s = e.toString();
    const prefix = 'Exception: ';
    return s.startsWith(prefix) ? s.substring(prefix.length) : s;
  }

  @override
  Widget build(BuildContext context) {
    // We pull the cart from CartBloc here — it's the source of truth for
    // totals — rather than duplicating it into CheckoutState.
    final cartState = context.watch<CartBloc>().state;
    final cart = cartState.cart;
    final state = widget.state;
    final isOnline = _isOnlinePayment(state.selectedPayment);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              const _SectionTitle('Review Order'),
              const SizedBox(height: 12),
              if (state.address != null)
                _ReviewCard(
                  title: 'Delivery Address',
                  icon: Icons.location_on_outlined,
                  lines: [
                    state.address!.fullName,
                    state.address!.address,
                    '${state.address!.city}, ${state.address!.state} ${state.address!.postcode}',
                    state.address!.country,
                    state.address!.phone,
                    if (state.address!.email.isNotEmpty) state.address!.email,
                  ],
                ),
              if (state.selectedShipping != null)
                _ReviewCard(
                  title: 'Shipping',
                  icon: Icons.local_shipping_outlined,
                  lines: [
                    state.selectedShipping!.title,
                    state.selectedShipping!.displayPrice,
                  ],
                ),
              if (state.selectedPayment != null)
                _ReviewCard(
                  title: 'Payment',
                  icon: Icons.payment_outlined,
                  lines: [_paymentDisplayTitle(state.selectedPayment!)],
                ),
              if (cart != null)
                _OrderSummary(cart: cart, shipping: state.selectedShipping),
            ],
          ),
        ),
        _ContinueBar(
          label: isOnline ? 'Pay & Place Order' : 'Place Order',
          isLoading: state.isLoading || _gatewayInFlight,
          onBack: () => context
              .read<CheckoutBloc>()
              .add(const CheckoutBackStepRequested()),
          onPressed: _onPlaceOrder,
        ),
      ],
    );
  }
}

class _PlacingOverlay extends StatelessWidget {
  const _PlacingOverlay();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          CircularProgressIndicator(color: AppColors.primaryColor),
          SizedBox(height: 16),
          Text(
            'Placing your order...',
            style: TextStyle(
              fontSize: 16,
              color: AppColors.textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Shared building blocks
// =============================================================================

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: AppColors.textColor,
      ),
    );
  }
}

class _SelectableTile extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final String title;
  final String? subtitle;
  final String? eta;
  final String? trailing;

  const _SelectableTile({
    required this.selected,
    required this.onTap,
    required this.title,
    this.subtitle,
    this.eta,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color:
                selected ? AppColors.primaryColor : AppColors.borderColor,
            width: selected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected
                  ? AppColors.primaryColor
                  : AppColors.tertiaryTextColor,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textColor,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.secondaryTextColor,
                      ),
                    ),
                  ],
                  if (eta != null && eta!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.successColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: AppColors.successColor,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            eta!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.successColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Text(
                trailing!,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<String> lines;

  const _ReviewCard({
    required this.title,
    required this.icon,
    required this.lines,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primaryColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: AppColors.primaryColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                ...lines.map(
                  (l) => Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      l,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderSummary extends StatelessWidget {
  final CartModel cart;
  final ShippingMethod? shipping;
  const _OrderSummary({required this.cart, this.shipping});

  String _fmt(double v, String? formatted) =>
      formatted ?? '\u20B9${v.toStringAsFixed(0)}';

  @override
  Widget build(BuildContext context) {
    final double shippingPrice = shipping?.price ?? 0;
    final double total = cart.grandTotal + shippingPrice;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _row('Subtotal', _fmt(cart.subTotal, cart.formattedSubTotal)),
          if (cart.taxTotal > 0)
            _row('Tax', _fmt(cart.taxTotal, cart.formattedTaxTotal)),
          if (cart.discountAmount > 0)
            _row(
              'Discount',
              '- ${_fmt(cart.discountAmount, cart.formattedDiscountAmount)}',
            ),
          for (final charge in cart.extraCharges)
            _row(charge.name, _fmt(charge.amount, null)),
          if (shipping != null)
            _row(
              shipping!.title.isEmpty ? 'Shipping' : 'Shipping (${shipping!.title})',
              shippingPrice > 0 ? _fmt(shippingPrice, null) : 'Free',
            ),
          const Divider(height: 20, color: AppColors.dividerColor),
          _row('Total', _fmt(total, null), bold: true),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 16 : 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textColor,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 18 : 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyNotice extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _EmptyNotice({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 64, color: AppColors.tertiaryTextColor),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textColor,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                color: AppColors.secondaryTextColor,
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom action bar — mirrors the cart screen's sticky summary. Optionally
/// shows a "Back" button on the left for steps 2-4.
class _ContinueBar extends StatelessWidget {
  final String label;
  final bool isLoading;
  final VoidCallback? onPressed;
  final VoidCallback? onBack;

  const _ContinueBar({
    required this.label,
    required this.isLoading,
    required this.onPressed,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          if (onBack != null) ...[
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: isLoading ? null : onBack,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textColor,
                  side: const BorderSide(color: AppColors.borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: const Text('Back'),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: (isLoading || onPressed == null) ? null : onPressed,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      AppColors.primaryColor.withValues(alpha: 0.4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        label,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
