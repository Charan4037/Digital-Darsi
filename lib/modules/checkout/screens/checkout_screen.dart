import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/cart_model.dart';
import '../../../data/models/checkout_models.dart';
import '../../../data/models/order_history_model.dart';
import '../../../data/storage/order_history_storage.dart';
import '../../../utils/theme/app_colors.dart';
import '../../cart/bloc/cart_bloc.dart';
import '../../cart/bloc/cart_event.dart';
import '../bloc/checkout_bloc.dart';
import '../bloc/checkout_event.dart';
import '../bloc/checkout_state.dart';
import 'order_success_screen.dart';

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
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundColor,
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
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content: Text(state.errorMessage!),
                  backgroundColor: AppColors.errorColor,
                ));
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

    final entry = OrderHistoryEntry(
      incrementId: placed.incrementId ?? placed.id?.toString() ?? '—',
      orderId: placed.id,
      placedAt: DateTime.now(),
      status: 'pending',
      grandTotal: cart?.grandTotal ?? 0,
      formattedGrandTotal: cart?.formattedGrandTotal,
      subTotal: cart?.subTotal ?? 0,
      formattedSubTotal: cart?.formattedSubTotal,
      taxTotal: cart?.taxTotal ?? 0,
      discountAmount: cart?.discountAmount ?? 0,
      itemsCount: cart?.itemsCount ?? items.length,
      items: items,
      address: addr,
      shippingMethodTitle: state.selectedShipping?.title,
      paymentMethodTitle: state.selectedPayment?.title,
    );

    // Intentional fire-and-forget — the screen has already navigated away
    // by the time this future resolves.
    OrderHistoryStorage.add(entry);
  }

  Widget _buildStepBody(BuildContext context, CheckoutState state) {
    switch (state.step) {
      case CheckoutStep.address:
        return _AddressStep(initial: state.address, isLoading: state.isLoading);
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
// Step 1 — Address form
// =============================================================================

class _AddressStep extends StatefulWidget {
  final CheckoutAddressData? initial;
  final bool isLoading;
  const _AddressStep({required this.initial, required this.isLoading});

  @override
  State<_AddressStep> createState() => _AddressStepState();
}

class _AddressStepState extends State<_AddressStep> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _city;
  late final TextEditingController _state;
  late final TextEditingController _country;
  late final TextEditingController _postcode;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _firstName = TextEditingController(text: i?.firstName ?? '');
    _lastName = TextEditingController(text: i?.lastName ?? '');
    _email = TextEditingController(text: i?.email ?? '');
    _phone = TextEditingController(text: i?.phone ?? '');
    _address = TextEditingController(text: i?.address ?? '');
    _city = TextEditingController(text: i?.city ?? '');
    _state = TextEditingController(text: i?.state ?? '');
    _country = TextEditingController(text: i?.country ?? 'IN');
    _postcode = TextEditingController(text: i?.postcode ?? '');
  }

  @override
  void dispose() {
    for (final c in [
      _firstName,
      _lastName,
      _email,
      _phone,
      _address,
      _city,
      _state,
      _country,
      _postcode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final data = CheckoutAddressData(
      firstName: _firstName.text.trim(),
      lastName: _lastName.text.trim(),
      email: _email.text.trim(),
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      city: _city.text.trim(),
      state: _state.text.trim(),
      country: _country.text.trim(),
      postcode: _postcode.text.trim(),
    );
    context.read<CheckoutBloc>().add(CheckoutAddressSubmitted(data));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                const _SectionTitle('Shipping Address'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _field(_firstName, 'First name', required: true),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _field(_lastName, 'Last name', required: true),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _field(_email, 'Email',
                    keyboardType: TextInputType.emailAddress, required: true),
                const SizedBox(height: 12),
                _field(_phone, 'Phone',
                    keyboardType: TextInputType.phone, required: true),
                const SizedBox(height: 12),
                _field(_address, 'Address', required: true, maxLines: 2),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _field(_city, 'City', required: true)),
                    const SizedBox(width: 12),
                    Expanded(
                      child:
                          _field(_postcode, 'Postcode', required: true),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _field(_state, 'State', required: true)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _field(_country, 'Country',
                          helper: 'ISO code, e.g. IN', required: true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        _ContinueBar(
          label: 'Continue to Shipping',
          isLoading: widget.isLoading,
          onPressed: _submit,
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    int maxLines = 1,
    bool required = false,
    String? helper,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: const TextStyle(color: AppColors.textColor, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        labelStyle: const TextStyle(color: AppColors.secondaryTextColor),
        filled: true,
        fillColor: AppColors.surfaceColor,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: AppColors.primaryColor, width: 1.5),
        ),
      ),
      validator: required
          ? (v) => (v == null || v.trim().isEmpty) ? '$label is required' : null
          : null,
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
                      subtitle: m.carrierTitle ?? m.description,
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
                      title: m.title,
                      subtitle: m.description,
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

class _ReviewStep extends StatelessWidget {
  final CheckoutState state;
  const _ReviewStep({required this.state});

  @override
  Widget build(BuildContext context) {
    // We pull the cart from CartBloc here — it's the source of truth for
    // totals — rather than duplicating it into CheckoutState.
    final cartState = context.watch<CartBloc>().state;
    final cart = cartState.cart;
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
                  lines: [state.selectedPayment!.title],
                ),
              if (cart != null) _OrderSummary(cart: cart),
            ],
          ),
        ),
        _ContinueBar(
          label: 'Place Order',
          isLoading: state.isLoading,
          onBack: () => context
              .read<CheckoutBloc>()
              .add(const CheckoutBackStepRequested()),
          onPressed: () => context
              .read<CheckoutBloc>()
              .add(const CheckoutPlaceOrderRequested()),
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
  final String? trailing;

  const _SelectableTile({
    required this.selected,
    required this.onTap,
    required this.title,
    this.subtitle,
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
                    color: AppColors.secondaryTextColor,
                    fontWeight: FontWeight.w600,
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
  const _OrderSummary({required this.cart});

  String _fmt(double v, String? formatted) =>
      formatted ?? '\u20B9${v.toStringAsFixed(0)}';

  @override
  Widget build(BuildContext context) {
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
          const Divider(height: 20, color: AppColors.dividerColor),
          _row(
            'Total',
            _fmt(cart.grandTotal, cart.formattedGrandTotal),
            bold: true,
          ),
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
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              color: bold
                  ? AppColors.textColor
                  : AppColors.secondaryTextColor,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 18 : 14,
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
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
