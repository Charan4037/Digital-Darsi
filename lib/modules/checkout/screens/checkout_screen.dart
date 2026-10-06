import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/cart_model.dart';
import '../../../data/models/checkout_models.dart';
import '../../../data/models/order_history_model.dart';
import '../../../data/models/saved_address_model.dart';
import '../../../data/storage/order_history_storage.dart';
import '../../../utils/core/core.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/payment/razorpay_service.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kEmerald, kEmeraldDark, kPillBg;
import '../../addresses/widgets/address_form.dart';
import '../../cart/bloc/cart_bloc.dart';
import '../../cart/bloc/cart_event.dart';
import '../../cart/widgets/preorder_slot_sheet.dart';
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

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Tomorrow, 17 Aug · 9 AM - 12 PM"-style summary of one group's chosen
/// preorder slot for the Review step's card. Empty string if nothing's
/// chosen (callers only use this once [PreorderGroup.hasSelection] is true).
String _formatPreorderReviewLine(PreorderGroup group) {
  final date = group.selectedDate;
  final slot = group.selectedSlot;
  if (date == null || slot == null) return '';
  final today = DateTime.now();
  final tomorrow = DateTime(
    today.year,
    today.month,
    today.day,
  ).add(const Duration(days: 1));
  final isTomorrow =
      date.year == tomorrow.year &&
      date.month == tomorrow.month &&
      date.day == tomorrow.day;
  final dayLabel = isTomorrow ? 'Tomorrow' : _weekdayNames[date.weekday - 1];
  return '$dayLabel, ${date.day} ${_monthNames[date.month - 1]} · ${PreorderSlotSheet.fullSlotLabel(slot)}';
}

/// The group's chosen delivery slot as one sortable [DateTime] (its date +
/// the slot's start time) — used to order preorder groups earliest-first,
/// same numbering ("PREORDER DELIVERY 1", "2", …) as the cart screen uses
/// for the same groups. Null if the group hasn't got a selection yet.
DateTime? _groupSlotDateTime(PreorderGroup group) {
  final date = group.selectedDate;
  final slot = group.selectedSlot;
  if (date == null || slot == null) return null;
  final parts = slot.startTime.split(':');
  final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 0;
  final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
  return DateTime(date.year, date.month, date.day, hour, minute);
}

/// Single-screen checkout with 4 internal sub-steps (Address → Shipping →
/// Payment → Review). Kept in one screen rather than 4 so the stepper stays
/// visible at the top and we don't have to thread the bloc through a route
/// stack.
///
/// This screen reads the current cart from [CartBloc] (provided by the
/// parent) and owns a [CheckoutBloc] it creates here. On successful order
/// placement it navigates to [OrderSuccessScreen] and clears the cart.
class CheckoutScreen extends StatelessWidget {
  /// True for the preorder-only phase of a two-phase checkout — see
  /// CheckoutBloc.preorderMode. Defaults to false (today's plain flow).
  final bool preorderMode;
  const CheckoutScreen({super.key, this.preorderMode = false});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          CheckoutBloc(preorderMode: preorderMode)
            ..add(const CheckoutStarted()),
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
            listener: (context, state) async {
              if (state.errorMessage != null &&
                  state.status == CheckoutStatus.failure) {
                if (CoreUtils.isServiceAreaError(state.errorMessage!)) {
                  CoreUtils.showServiceAreaDialog(context, state.errorMessage!);
                } else {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(state.errorMessage!),
                        backgroundColor: AppColors.errorColor,
                      ),
                    );
                }
              }
              if (state.step == CheckoutStep.placed &&
                  state.placedOrders.isNotEmpty) {
                final checkoutBloc = context.read<CheckoutBloc>();
                // Snapshot the order(s) into local history BEFORE the cart
                // changes underneath us — once CartCleared/a refresh fires,
                // state.cart no longer reflects what was just ordered.
                // BagistoApi has no guest-facing order lookup endpoint, so the
                // My Orders screen reads exclusively from this local store.
                final cartState = context.read<CartBloc>().state;
                _saveOrderToHistory(
                  state,
                  cartState.cart,
                  preorderMode: checkoutBloc.preorderMode,
                );

                // Whichever bucket (preorder or regular) was just placed,
                // the backend only removed that bucket's own items — the
                // other bucket may still be sitting in the cart waiting for
                // its own, separate checkout, since the customer can now
                // place either one first. Always re-fetch (never blindly
                // clear) to find out.
                CartModel? refreshedCart;
                try {
                  refreshedCart = await ApiService().getCart();
                } catch (_) {}
                if (!context.mounted) return;

                final hasRemainingItems =
                    refreshedCart != null && refreshedCart.items.isNotEmpty;
                if (hasRemainingItems) {
                  context.read<CartBloc>().add(const CartLoadRequested());
                } else {
                  context.read<CartBloc>().add(const CartOrderPlaced());
                }
                if (!hasRemainingItems) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) =>
                          OrderSuccessScreen(orders: state.placedOrders),
                    ),
                  );
                  return;
                }

                await _showBucketPlacedInterstitial(
                  context,
                  state.placedOrders,
                  justPlacedPreorder: checkoutBloc.preorderMode,
                );
                if (!context.mounted) return;
                // Back to the cart (already pushed below this screen —
                // see CartScreen._openCheckoutFor), not straight into a new
                // checkout for the other bucket. The remaining items are
                // paid for separately and not yet reviewed/confirmed by
                // the customer, so they should land back on the cart to
                // look them over and tap Proceed to Buy themselves when
                // ready, rather than being auto-advanced into address entry.
                Navigator.of(context).pop();
              }
            },
            builder: (context, state) {
              final preorderMode = context.read<CheckoutBloc>().preorderMode;
              return Column(
                children: [
                  _StepIndicator(step: state.step, preorderMode: preorderMode),
                  Expanded(child: _buildStepBody(context, state)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Builds one [OrderHistoryEntry] per placed order and writes them to
  /// [OrderHistoryStorage]. In preorder mode, [state.placedOrders] holds one
  /// order per preorder group — matched to [CartModel.preorderGroups]
  /// *positionally*, since the backend builds both lists by iterating the
  /// same PreorderService.ResolveForCartAsync result over the same cart
  /// contents within one checkout session. In regular mode there's exactly
  /// one order, covering whatever's left in the cart.
  ///
  /// Fire-and-forget — if persistence fails the order(s) still succeeded, so
  /// we don't surface an error to the user.
  void _saveOrderToHistory(
    CheckoutState state,
    CartModel? cart, {
    required bool preorderMode,
  }) {
    if (state.placedOrders.isEmpty) return;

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

    final groups = cart?.preorderGroups ?? const <PreorderGroup>[];
    for (int i = 0; i < state.placedOrders.length; i++) {
      final placed = state.placedOrders[i];
      final group = preorderMode && i < groups.length ? groups[i] : null;
      final groupItems = group != null
          ? (cart?.items ?? const <CartItemModel>[])
                .where((it) => group.productIds.contains(it.productId))
                .toList()
          : (cart?.items ?? const <CartItemModel>[]);

      final items = groupItems
          .map(
            (i) => OrderHistoryItem(
              id: i.id,
              productId: i.productId,
              name: i.name,
              quantity: i.quantity,
              price: i.price,
              formattedPrice: i.formattedPrice,
              total: i.total,
              formattedTotal: i.formattedTotal,
              imageUrl: i.baseImageUrl,
            ),
          )
          .toList();

      final double groupSubTotal = groupItems.fold(
        0.0,
        (sum, i) => sum + i.total,
      );
      // Prefer the backend's own authoritative grand total for this order
      // (each order is independently priced) — only fall back to a
      // client-side estimate if it's missing for some reason.
      final double grandTotal =
          placed.grandTotal?.toDouble() ??
          (groupSubTotal + (state.selectedShipping?.price ?? 0));

      final slot = group?.selectedSlot;
      final entry = OrderHistoryEntry(
        incrementId: placed.incrementId ?? placed.id?.toString() ?? '—',
        orderId: placed.id,
        placedAt: DateTime.now(),
        status: 'pending',
        grandTotal: grandTotal,
        formattedGrandTotal: formatInr(grandTotal),
        subTotal: groupSubTotal,
        formattedSubTotal: formatInr(groupSubTotal),
        taxTotal: 0,
        discountAmount: 0,
        itemsCount: items.length,
        items: items,
        address: addr,
        shippingMethodTitle: state.selectedShipping?.title,
        paymentMethodTitle: preorderMode
            ? 'Pay Online'
            : (state.selectedPayment == null
                  ? null
                  : _paymentDisplayTitle(state.selectedPayment!)),
        paymentMethodCode: preorderMode
            ? 'moneytransfer'
            : state.selectedPayment?.method,
        isPreorder: placed.isPreorder,
        preorderDeliveryDate: group?.selectedDate,
        preorderSlotLabel: slot != null
            ? PreorderSlotSheet.fullSlotLabel(slot)
            : null,
      );

      // Intentional fire-and-forget — the screen has already navigated away
      // by the time this future resolves.
      OrderHistoryStorage.add(entry);
    }
  }

  /// Brief acknowledgment shown when one bucket of a mixed cart's checkout
  /// finishes while the other bucket still has items waiting — the
  /// customer can place either bucket first now (see CartScreen's two
  /// independent "Proceed to Buy" panels), so this reads symmetrically in
  /// both directions instead of assuming preorder always ran first.
  Future<void> _showBucketPlacedInterstitial(
    BuildContext context,
    List<PlacedOrder> orders, {
    required bool justPlacedPreorder,
  }) {
    final title = justPlacedPreorder
        ? (orders.length > 1 ? 'Preorders placed!' : 'Preorder placed!')
        : 'Order placed!';
    final body = justPlacedPreorder
        ? 'Your regular items are still in your cart — take a look and please proceed to checkout to complete the order. They\'ll be placed as a separate order.'
        : 'Your preorder items are still in your cart — take a look and please proceed to checkout to complete the order. They\'ll be placed as a separate order.';
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.successColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.successColor,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textColor,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                body,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.secondaryTextColor,
                  height: 1.45,
                ),
              ),
              // Same order-id card the final OrderSuccessScreen shows — a
              // customer landing here has just as genuinely placed an
              // order as one landing on that screen, and should see the
              // same confirmation reference, not a bare acknowledgment.
              if (orders.isNotEmpty) ...[
                const SizedBox(height: 16),
                ...orders.map(
                  (o) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OrderIdCard(order: o),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Continue',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
  final bool preorderMode;
  const _StepIndicator({required this.step, this.preorderMode = false});

  static const _labels = ['Address', 'Shipping', 'Payment', 'Review'];
  // No Shipping (delivery is already fixed by the chosen slot, not a speed
  // tier) or Payment (always online) step in preorder mode — see
  // CheckoutBloc.preorderMode / _onAddressSubmitted.
  static const _preorderLabels = ['Address', 'Review'];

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
        return preorderMode ? 1 : 3;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Both a circles-and-connector row and a per-step segmented track put
    // real visual weight into empty space between steps — with only 2 steps
    // (preorder mode) that space dominates the row and reads as "stuff stuck
    // in the corners" either way. A single "Step X of N" line over one
    // continuous progress bar carries the same information without ever
    // needing to distribute per-step chrome across the row, so it looks
    // right at 2 steps and at 4.
    final labels = preorderMode ? _preorderLabels : _labels;
    final current = _index;
    final total = labels.length;
    final progress = (current + 1) / total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'STEP ${current + 1} OF $total',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AppColors.secondaryTextColor,
                ),
              ),
              Text(
                labels[current],
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: AppColors.borderColor,
              valueColor: const AlwaysStoppedAnimation(AppColors.primaryColor),
            ),
          ),
        ],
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
    // Preorder mode skips Shipping/Payment entirely and goes straight to
    // Review (see CheckoutBloc.preorderMode) — the button copy should match.
    final preorderMode = context.read<CheckoutBloc>().preorderMode;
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
                  onTap: () => context.read<CheckoutBloc>().add(
                    CheckoutSavedAddressSelected(a),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _AddNewAddressTile(
                onTap: () => context.read<CheckoutBloc>().add(
                  const CheckoutAddNewAddressRequested(),
                ),
              ),
            ],
          ),
        ),
        _ContinueBar(
          label: preorderMode ? 'Continue to Review' : 'Continue to Shipping',
          isLoading: state.isLoading,
          onPressed: selected == null
              ? null
              : () => context.read<CheckoutBloc>().add(
                  CheckoutSavedAddressSubmitted(selected),
                ),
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
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryColor.withValues(
                              alpha: 0.08,
                            ),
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
    // Preorder mode skips Shipping/Payment entirely and goes straight to
    // Review (see CheckoutBloc.preorderMode) — the button copy should match.
    final preorderMode = context.read<CheckoutBloc>().preorderMode;
    final submitLabel = _canReturnToPicker
        ? 'Use this address & continue'
        : (preorderMode ? 'Continue to Review' : 'Continue to Shipping');
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + keyboardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_canReturnToPicker) ...[
            TextButton.icon(
              onPressed: () => context.read<CheckoutBloc>().add(
                const CheckoutPickSavedAddressRequested(),
              ),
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
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(height: 12),
          ],
          const _SectionTitle('Shipping Address'),
          const SizedBox(height: 12),
          AddressFormWidget(
            initial: null,
            submitLabel: submitLabel,
            showSaveCheckbox: _showSaveOption,
            initialSaveForNextTime: true,
            isLoading: state.isLoading,
            onSubmit:
                (input, {required saveForNextTime, required setAsDefault}) {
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
                      saveForNextTime: state.isAuthenticated && saveForNextTime,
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
                  subtitle: 'Please check your address and try again.',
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
                      onTap: () => context.read<CheckoutBloc>().add(
                        CheckoutShippingSelected(m),
                      ),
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
          onBack: () => context.read<CheckoutBloc>().add(
            const CheckoutBackStepRequested(),
          ),
          onPressed: state.selectedShipping == null
              ? null
              : () => context.read<CheckoutBloc>().add(
                  const CheckoutShippingSubmitted(),
                ),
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
                    final selected = state.selectedPayment?.method == m.method;
                    return _SelectableTile(
                      selected: selected,
                      onTap: () => context.read<CheckoutBloc>().add(
                        CheckoutPaymentSelected(m),
                      ),
                      title: _paymentDisplayTitle(m),
                      subtitle: _paymentDisplaySubtitle(m),
                    );
                  },
                ),
        ),
        _ContinueBar(
          label: 'Review Order',
          isLoading: state.isLoading,
          onBack: () => context.read<CheckoutBloc>().add(
            const CheckoutBackStepRequested(),
          ),
          onPressed: state.selectedPayment == null
              ? null
              : () => context.read<CheckoutBloc>().add(
                  const CheckoutPaymentSubmitted(),
                ),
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

  /// Re-entrancy guard against a fast double-tap on "Pay & Place Order"
  /// firing _onPlaceOrder twice before the button's `isLoading` state (set
  /// via setState/bloc, which only takes effect on the next frame) actually
  /// disables it. Set synchronously as the very first statement in
  /// _onPlaceOrder — not through setState — so it blocks a re-entrant call
  /// immediately, with no dependency on rebuild timing.
  bool _placingOrder = false;

  final ApiService _api = ApiService();

  /// The authoritative preorder charge from the backend (tax + coupon
  /// discount included) — see ApiService.getPreorderTotal. A naive
  /// client-side sum of item prices can silently diverge from the amount
  /// CreateRazorpayOrderAsync actually charges, so the Review step must show
  /// (and pay) this figure once it's loaded, not its own estimate. Null
  /// while loading or if the fetch failed — the Pay button stays disabled
  /// in preorder mode until this resolves, so we never charge an amount the
  /// customer wasn't shown.
  PreorderTotal? _preorderTotal;
  bool _totalLoading = false;
  String? _totalError;

  /// The regular-mode counterpart of [_preorderTotal] — see
  /// ApiService.getRegularItemsTotal. A mixed cart's own combined totals
  /// (CartModel.subTotal/grandTotal/extraCharges) may still include
  /// preorder items still waiting on their own, separate checkout, so this
  /// bucket-scoped figure is what the Review step must show (and pay), not
  /// the cart's raw totals. Null while loading or if the fetch failed — the
  /// place-order button stays disabled in regular mode until this resolves,
  /// same reasoning as [_preorderTotal].
  RegularItemsTotal? _regularItemsTotal;
  bool _regularTotalLoading = false;
  String? _regularTotalError;

  @override
  void initState() {
    super.initState();
    if (context.read<CheckoutBloc>().preorderMode) {
      _loadPreorderTotal();
    } else {
      _loadRegularItemsTotal();
    }
  }

  Future<void> _loadPreorderTotal() async {
    setState(() {
      _totalLoading = true;
      _totalError = null;
    });
    final total = await _api.getPreorderTotal();
    if (!mounted) return;
    setState(() {
      _totalLoading = false;
      _preorderTotal = total;
      _totalError = total == null ? 'Could not confirm the total.' : null;
    });
  }

  Future<void> _loadRegularItemsTotal() async {
    setState(() {
      _regularTotalLoading = true;
      _regularTotalError = null;
    });
    final total = await _api.getRegularItemsTotal();
    if (!mounted) return;
    setState(() {
      _regularTotalLoading = false;
      _regularItemsTotal = total;
      _regularTotalError = total == null
          ? 'Could not confirm the total.'
          : null;
    });
  }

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
    if (_placingOrder) return;
    _placingOrder = true;
    try {
      await _placeOrder();
    } finally {
      _placingOrder = false;
    }
  }

  Future<void> _placeOrder() async {
    final cartState = context.read<CartBloc>().state;
    final cart = cartState.cart;
    final state = widget.state;
    final preorderMode = context.read<CheckoutBloc>().preorderMode;

    // Preorder items are always paid online — there's no COD path to fall
    // back to, so this branch only ever applies to the regular phase.
    if (!preorderMode &&
        (!_isOnlinePayment(state.selectedPayment) || cart == null)) {
      context.read<CheckoutBloc>().add(const CheckoutPlaceOrderRequested());
      return;
    }
    if (cart == null) return;

    // Both modes charge the server-confirmed total — _preorderTotal for the
    // preorder bucket (see ApiService.getPreorderTotal), _regularItemsTotal
    // for the regular bucket (see ApiService.getRegularItemsTotal), already
    // shipping-inclusive. Neither ever falls back to the cart's own
    // combined totals (cart.grandTotal) — a mixed cart's whole-cart figures
    // can still include the OTHER bucket's items, which are not being
    // bought in this transaction. What CreateRazorpayOrderAsync
    // independently recomputes server-side always matches what's shown
    // here, so what the customer sees, agrees to, and gets charged stay
    // identical. The button is disabled until the relevant total resolves
    // (see build()), so reaching here with it still null shouldn't happen —
    // this is a defensive backstop, not the primary guard.
    if (preorderMode && _preorderTotal == null) {
      _showError('Still confirming the total — please wait a moment.');
      return;
    }
    if (!preorderMode && _regularItemsTotal == null) {
      _showError('Still confirming the total — please wait a moment.');
      return;
    }
    final double payableTotal = preorderMode
        ? _preorderTotal!.grandTotal
        : _regularItemsTotal!.grandTotal;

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
        _showError(
          'Online payment is currently unavailable. Please choose Cash on Delivery.',
        );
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
          preorderOnly: preorderMode,
        );
      } catch (e) {
        if (!mounted) return;
        _showError('Could not start payment: ${_clean(e)}');
        return;
      }
      if (serverOrder == null) {
        if (!mounted) return;
        _showError(
          'Online payment is temporarily unavailable — try Cash on Delivery or again shortly.',
        );
        return;
      }

      // The backend may echo a different keyId in the order response (useful
      // when the key is tied to the account that owns the order). Prefer it.
      final effectiveKey = serverOrder.keyId.isNotEmpty
          ? serverOrder.keyId
          : razorpayCfg!.keyId;

      // Step 3 — pop the gateway.
      final service = RazorpayService();
      RazorpayResult result;
      try {
        result = await service.pay(
          keyId: effectiveKey,
          amount: serverOrder.amountInRupees,
          currency: serverOrder.currency,
          razorpayOrderId: serverOrder.orderId,
          orderDescription: preorderMode
              ? 'Order for ${cart.itemsCount} item${cart.itemsCount == 1 ? '' : 's'}'
              : 'Order for ${_regularItemsTotal?.itemCount ?? cart.itemsCount} item${(_regularItemsTotal?.itemCount ?? cart.itemsCount) == 1 ? '' : 's'}',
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

      // The payment sheet can sit open for a long time, and the sockets pooled
      // before it may be dead by now. Drop them so verify and place-order open
      // fresh connections instead of failing on a stale one.
      _api.resetHttpClients();

      // Step 4 — fast-fail signature check. Only an explicit `false` from the
      // server blocks here. A null (network drop / timeout after retries) means
      // we don't know yet — the customer has already paid, so we still place
      // the order; PlaceOrderAsync re-verifies the same signature server-side
      // and rejects anything invalid, so this never creates an unpaid order.
      final verified = await _api.verifyRazorpayPayment(details);
      if (!mounted) return;
      if (verified == false) {
        _showError(
          'Payment verification failed. Please contact support if you were charged.',
        );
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
      ..showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.errorColor),
      );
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
    final preorderMode = context.read<CheckoutBloc>().preorderMode;
    // Preorder items are always paid online — there's no selectedPayment to
    // check in preorder mode (the Payment step is skipped entirely).
    final isOnline = preorderMode || _isOnlinePayment(state.selectedPayment);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              _SectionTitle(preorderMode ? 'Review Preorder' : 'Review Order'),
              const SizedBox(height: 12),
              if (preorderMode && cart != null && cart.hasAllPreorderSelections)
                _PreorderItemsCard(cart: cart),
              if (preorderMode &&
                  cart != null &&
                  cart.items.any((i) => i.isPreorder) &&
                  cart.items.any((i) => !i.isPreorder))
                const _MixedOrderNotice(),
              if (!preorderMode &&
                  cart != null &&
                  cart.items.any((i) => !i.isPreorder))
                _RegularItemsCard(cart: cart),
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
              if (preorderMode)
                const _ReviewCard(
                  title: 'Payment',
                  icon: Icons.payment_outlined,
                  lines: ['Pay Online (required for preorder items)'],
                )
              else if (state.selectedPayment != null)
                _ReviewCard(
                  title: 'Payment',
                  icon: Icons.payment_outlined,
                  lines: [_paymentDisplayTitle(state.selectedPayment!)],
                ),
              if (preorderMode)
                _PreorderTotalCard(
                  total: _preorderTotal,
                  loading: _totalLoading,
                  error: _totalError,
                  onRetry: _loadPreorderTotal,
                )
              else
                _RegularTotalCard(
                  total: _regularItemsTotal,
                  loading: _regularTotalLoading,
                  error: _regularTotalError,
                  onRetry: _loadRegularItemsTotal,
                ),
            ],
          ),
        ),
        _ContinueBar(
          label: isOnline ? 'Pay & Place Order' : 'Place Order',
          isLoading:
              state.isLoading ||
              _gatewayInFlight ||
              _totalLoading ||
              _regularTotalLoading,
          onBack: () => context.read<CheckoutBloc>().add(
            const CheckoutBackStepRequested(),
          ),
          // Neither mode can safely place/charge until its server-confirmed
          // total has loaded — see _preorderTotal / _regularItemsTotal.
          onPressed:
              (preorderMode && _preorderTotal == null) ||
                  (!preorderMode && _regularItemsTotal == null)
              ? null
              : _onPlaceOrder,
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
                        horizontal: 8,
                        vertical: 3,
                      ),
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

/// Shown on the Review step when a cart mixes regular and preorder items —
/// they can't share one delivery promise, so checkout will place two orders.
class _MixedOrderNotice extends StatelessWidget {
  const _MixedOrderNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kEmerald.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kEmerald.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.call_split_rounded, color: kEmeraldDark, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You\'re paying for your preorder items now. Your regular '
              'items ship on a different schedule, so they\'ll be a '
              'separate checkout right after this.',
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.textColor.withValues(alpha: 0.85),
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One standalone card per preorder group — its own header, items, and
/// delivery slot — rather than several groups packed into one shared card
/// separated only by an internal divider. With 2+ groups a shared card read
/// as one undifferentiated block; a genuine card boundary per group (own
/// background, border, shadow, spacing) is what actually says "these are
/// separate deliveries," matching the same per-group cards the cart screen
/// already uses for these same groups.
class _PreorderItemsCard extends StatelessWidget {
  final CartModel cart;

  const _PreorderItemsCard({required this.cart});

  @override
  Widget build(BuildContext context) {
    // Earliest-slot-first — same order/numbering the cart screen uses for
    // these same groups, so "PREORDER DELIVERY 1" means the same group on
    // both screens rather than whatever order the backend happened to list
    // rules in.
    final groups = [...cart.preorderGroups]
      ..sort((a, b) {
        final dateA = _groupSlotDateTime(a);
        final dateB = _groupSlotDateTime(b);
        if (dateA == null && dateB == null) return a.ruleId.compareTo(b.ruleId);
        if (dateA == null) return 1;
        if (dateB == null) return -1;
        return dateA.compareTo(dateB);
      });
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          for (var i = 0; i < groups.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _preorderGroupCard(
              i,
              groups[i],
              cart.items
                  .where((it) => groups[i].productIds.contains(it.productId))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _preorderGroupCard(
    int i,
    PreorderGroup group,
    List<CartItemModel> groupItems,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kEmerald.withValues(alpha: 0.35), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              color: kEmerald.withValues(alpha: 0.10),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: kEmerald,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PREORDER DELIVERY ${i + 1}',
                      style: const TextStyle(
                        fontSize: 12,
                        letterSpacing: 0.4,
                        color: kEmeraldDark,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: kPillBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${groupItems.length} ${groupItems.length == 1 ? 'item' : 'items'}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.secondaryTextColor,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.event_available_outlined,
                    size: 15,
                    color: kEmeraldDark,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _formatPreorderReviewLine(group),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.dividerColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var k = 0; k < groupItems.length; k++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            // Name and "× qty" used to be one string
                            // truncated as a whole — a long name could
                            // ellipsize the quantity away entirely. Only
                            // the name shrinks now; "${k+1}." and "× qty"
                            // are separate Text widgets so they're always
                            // fully visible.
                            child: Row(
                              children: [
                                Text(
                                  '${k + 1}. ',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: kEmeraldDark,
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    groupItems[k].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textColor,
                                    ),
                                  ),
                                ),
                                Text(
                                  ' × ${groupItems[k].quantity}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            groupItems[k].formattedTotal ??
                                formatInr(groupItems[k].total),
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textColor,
                            ),
                          ),
                        ],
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

/// Line-item breakdown for a regular (non-preorder) order — mirrors
/// [_PreorderItemsCard]'s layout so cart contents show up on review
/// regardless of checkout mode, instead of jumping straight to totals.
class _RegularItemsCard extends StatelessWidget {
  final CartModel cart;

  const _RegularItemsCard({required this.cart});

  @override
  Widget build(BuildContext context) {
    // A mixed cart may still have preorder items sitting untouched here —
    // this card must only ever list what this (regular) checkout will
    // actually place, never the whole cart.
    final items = cart.items.where((i) => !i.isPreorder).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kEmerald.withValues(alpha: 0.3), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.shopping_bag_outlined,
                color: kEmeraldDark,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'ITEMS',
                  style: TextStyle(
                    fontSize: 12,
                    letterSpacing: 0.4,
                    color: kEmeraldDark,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: kPillBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${items.length} ${items.length == 1 ? 'item' : 'items'}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.secondaryTextColor,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.dividerColor),
          const SizedBox(height: 10),
          for (var k = 0; k < items.length; k++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Text(
                          '${k + 1}. ',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: kEmeraldDark,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            items[k].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textColor,
                            ),
                          ),
                        ),
                        Text(
                          ' × ${items[k].quantity}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    items[k].formattedTotal ?? formatInr(items[k].total),
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.textColor,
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
        border: Border.all(color: kEmerald.withValues(alpha: 0.3), width: 1),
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
              color: kEmerald.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: kEmeraldDark, size: 18),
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

/// Preorder-mode's summary card. Unlike [_OrderSummary] (which reads the
/// cart's own pre-computed subtotal/tax/extra-charges — all whole-cart
/// aggregates), there's no cart-level total scoped to just the preorder
/// items stored on the client cart model. [total] is fetched from
/// GET /api/shop/preorder/total (ApiService.getPreorderTotal) — the same
/// tax-and-discount-inclusive figure CreateRazorpayOrderAsync will actually
/// charge — so what's shown here always matches what gets paid; there is no
/// separate "estimate" that can diverge from the real charge.
///
/// Full breakdown (subtotal, tax, discount, extra charges, total) — the
/// same shape [_OrderSummary] uses for the regular checkout, so both modes
/// read consistently; only the source of the numbers differs (this one
/// comes from the server-confirmed [PreorderTotal], not the local cart).
class _PreorderTotalCard extends StatelessWidget {
  final PreorderTotal? total;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  const _PreorderTotalCard({
    required this.total,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: bold ? 16 : 14,
                fontWeight: FontWeight.bold,
                color: AppColors.textColor,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 18 : 14,
              fontWeight: FontWeight.bold,
              color: bold ? kEmeraldDark : AppColors.textColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = total;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kEmerald.withValues(alpha: 0.3), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: kEmerald,
                  ),
                ),
              ),
            )
          else if (error != null) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total to pay',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textColor,
                  ),
                ),
                const Text(
                  '—',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    error!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.errorColor,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Retry',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: kEmeraldDark,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (t != null) ...[
            _row('Subtotal', formatInr(t.subTotal)),
            if (t.taxAmount > 0) _row('Tax', formatInr(t.taxAmount)),
            if (t.discountAmount > 0)
              _row('Discount', '- ${formatInr(t.discountAmount)}'),
            for (final charge in t.extraCharges)
              _row(
                charge.name,
                charge.formattedAmount ?? formatInr(charge.amount),
              ),
            const Divider(height: 20, color: AppColors.dividerColor),
            _row(
              'Total to pay',
              t.formattedGrandTotal ?? formatInr(t.grandTotal),
              bold: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// The regular-mode counterpart of [_PreorderTotalCard] — same
/// loading/error/retry shape, but for [RegularItemsTotal] (which, unlike
/// the preorder total, carries its own shipping line since regular orders
/// do get a shipping-speed charge). Replaces the old _OrderSummary, which
/// read straight from CartModel's own combined totals — no longer safe
/// once a mixed cart can still have preorder items sitting untouched
/// alongside the regular items actually being bought in this checkout.
class _RegularTotalCard extends StatelessWidget {
  final RegularItemsTotal? total;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  const _RegularTotalCard({
    required this.total,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: bold ? 16 : 14,
                fontWeight: FontWeight.bold,
                color: AppColors.textColor,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 18 : 14,
              fontWeight: FontWeight.bold,
              color: bold ? kEmeraldDark : AppColors.textColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = total;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kEmerald.withValues(alpha: 0.3), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: kEmerald,
                  ),
                ),
              ),
            )
          else if (error != null) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textColor,
                  ),
                ),
                const Text(
                  '—',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    error!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.errorColor,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Retry',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: kEmeraldDark,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (t != null) ...[
            _row('Subtotal', formatInr(t.subTotal)),
            if (t.taxAmount > 0) _row('Tax', formatInr(t.taxAmount)),
            if (t.discountAmount > 0)
              _row('Discount', '- ${formatInr(t.discountAmount)}'),
            for (final charge in t.extraCharges)
              _row(
                charge.name,
                charge.formattedAmount ?? formatInr(charge.amount),
              ),
            _row(
              (t.shippingTitle == null || t.shippingTitle!.isEmpty)
                  ? 'Shipping'
                  : 'Shipping (${t.shippingTitle})',
              t.shippingAmount > 0 ? formatInr(t.shippingAmount) : 'Free',
            ),
            const Divider(height: 20, color: AppColors.dividerColor),
            _row(
              'Total',
              t.formattedGrandTotal ?? formatInr(t.grandTotal),
              bold: true,
            ),
          ],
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
                  disabledBackgroundColor: AppColors.primaryColor.withValues(
                    alpha: 0.4,
                  ),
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
