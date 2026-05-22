import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../data/models/cart_model.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../checkout/screens/checkout_screen.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kEmeraldDark, kPageBg, kInk, kCardBorder, kEyebrow,
        kMuted, kPillBg, kBlueAccent;
import '../bloc/cart_bloc.dart';
import '../bloc/cart_event.dart';
import '../bloc/cart_state.dart';

/// Fallback shown above items the backend doesn't tag with a vendor — keeps
/// the grouped layout visually consistent regardless of payload completeness.
const String _kUnknownStoreLabel = 'Digital Darsi';

class CartScreen extends StatefulWidget {
  const CartScreen({Key? key}) : super(key: key);

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      body: BlocConsumer<CartBloc, CartState>(
        listenWhen: (prev, curr) =>
            prev.errorMessage != curr.errorMessage && curr.errorMessage != null,
        listener: (context, state) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text(state.errorMessage ?? 'Something went wrong'),
              backgroundColor: AppColors.errorColor,
              behavior: SnackBarBehavior.floating,
            ));
        },
        builder: (context, state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context, state),
              Expanded(child: _buildBody(context, state)),
              if (!state.isEmpty) _buildBottomBar(context, state.cart!),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context, CartState state) {
    final canPop = Navigator.of(context).canPop();
    final count = state.itemCount;
    return Container(
      decoration: const BoxDecoration(
        color: kEmerald,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
          child: Column(
            children: [
              Row(
                children: [
                  if (canPop)
                    _HeaderIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                    )
                  else
                    const SizedBox(width: 42, height: 42),
                  const Expanded(
                    child: Center(
                      child: Text(
                        'MY BAG',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3.0,
                        ),
                      ),
                    ),
                  ),
                  if (!state.isEmpty)
                    _HeaderIconButton(
                      icon: Icons.delete_sweep_outlined,
                      onTap: state.isMutating
                          ? null
                          : () => _confirmClear(context),
                    )
                  else
                    const SizedBox(width: 42, height: 42),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                state.isEmpty
                    ? 'No items yet'
                    : '$count ${count == 1 ? 'item' : 'items'} ready for checkout',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, CartState state) {
    if (state.status == CartStatus.loading && state.cart == null) {
      return const ListTileShimmer(
        itemCount: 4,
        padding: EdgeInsets.fromLTRB(16, 18, 16, 16),
        tileHeight: 120,
      );
    }
    if (state.status == CartStatus.failure && state.cart == null) {
      return ErrorStateView(
        message: state.errorMessage ?? 'Something went wrong',
        onRetry: () =>
            context.read<CartBloc>().add(const CartLoadRequested()),
      );
    }
    if (state.isEmpty) {
      return _EmptyCartView(
        onShop: Navigator.of(context).canPop()
            ? () => Navigator.of(context).maybePop()
            : null,
      );
    }

    final groups = _groupByStore(state.cart!.items);
    return RefreshIndicator(
      color: kEmerald,
      onRefresh: () async {
        context.read<CartBloc>().add(const CartLoadRequested());
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        children: [
          for (var i = 0; i < groups.length; i++) ...[
            if (groups.length > 1 ||
                groups[i].storeName != _kUnknownStoreLabel) ...[
              if (i > 0) const SizedBox(height: 6),
              _StoreHeading(
                  name: groups[i].storeName, count: groups[i].items.length),
              const SizedBox(height: 10),
            ],
            for (final item in groups[i].items)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _BagItemCard(
                  item: item,
                  isBusy: state.mutatingItemId == item.id,
                ),
              ),
          ],
          const SizedBox(height: 6),
          _SavingsStrip(cart: state.cart!),
          const SizedBox(height: 14),
          _BillSummaryCard(cart: state.cart!),
        ],
      ),
    );
  }

  List<_CartGroup> _groupByStore(List<CartItemModel> items) {
    final byStore = <String, List<CartItemModel>>{};
    final order = <String>[];
    for (final item in items) {
      final key = (item.storeName == null || item.storeName!.isEmpty)
          ? _kUnknownStoreLabel
          : item.storeName!;
      if (!byStore.containsKey(key)) {
        byStore[key] = [];
        order.add(key);
      }
      byStore[key]!.add(item);
    }
    return [
      for (final k in order) _CartGroup(storeName: k, items: byStore[k]!),
    ];
  }

  Widget _buildBottomBar(BuildContext context, CartModel cart) {
    final grandTotal =
        cart.formattedGrandTotal ?? '₹${cart.grandTotal.toStringAsFixed(0)}';
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'GRAND TOTAL',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: kEyebrow,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        grandTotal,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                          letterSpacing: -0.5,
                          height: 1.05,
                        ),
                      ),
                    ),
                    const Text(
                      'Inclusive of all taxes',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: kEyebrow,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 6,
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => _openCheckout(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kEmerald,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Flexible(
                          child: Text(
                            'CHECKOUT',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.6,
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 17),
                      ],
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

  void _openCheckout(BuildContext context) {
    final cartBloc = context.read<CartBloc>();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cartBloc,
          child: const CheckoutScreen(),
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final bloc = context.read<CartBloc>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Clear bag?'),
        content: const Text('All items will be removed from your bag.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorColor),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      bloc.add(const CartCleared());
    }
  }
}

class _CartGroup {
  final String storeName;
  final List<CartItemModel> items;
  const _CartGroup({required this.storeName, required this.items});
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _HeaderIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: onTap == null ? 0.10 : 0.18),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(
            icon,
            size: 19,
            color: Colors.white.withValues(alpha: onTap == null ? 0.55 : 1.0),
          ),
        ),
      ),
    );
  }
}

class _StoreHeading extends StatelessWidget {
  final String name;
  final int count;
  const _StoreHeading({required this.name, required this.count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: kEmerald.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.storefront_rounded,
                size: 15, color: kEmeraldDark),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: kInk,
                letterSpacing: 1.4,
              ),
            ),
          ),
          Text(
            '$count ${count == 1 ? 'item' : 'items'}',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: kEyebrow,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _BagItemCard extends StatelessWidget {
  final CartItemModel item;
  final bool isBusy;

  const _BagItemCard({required this.item, required this.isBusy});

  @override
  Widget build(BuildContext context) {
    final priceText = item.formattedPrice ??
        '₹${item.price.toStringAsFixed(0)}';
    final lineTotalText = item.formattedTotal ??
        '₹${item.total.toStringAsFixed(0)}';
    final mrpText = item.formattedOriginalPrice;
    final hasMrp = mrpText != null && (item.originalPrice ?? 0) > item.price;
    final double savings =
        hasMrp ? (item.originalPrice! - item.price) * item.quantity : 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kCardBorder, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildThumb(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: kInk,
                          letterSpacing: -0.2,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    isBusy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: kEyebrow,
                            ),
                          )
                        : InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => context
                                .read<CartBloc>()
                                .add(CartItemRemoved(item.id)),
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: const BoxDecoration(
                                color: kPillBg,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded,
                                  size: 14, color: kMuted),
                            ),
                          ),
                  ],
                ),
                if (item.selectedOptions.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: item.selectedOptions
                        .map((opt) => _VariantChip(option: opt))
                        .toList(),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                priceText,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: kInk,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              if (hasMrp)
                                Text(
                                  mrpText,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: kEyebrow,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: kEyebrow,
                                  ),
                                ),
                            ],
                          ),
                          if (savings > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Save ₹${savings.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: kEmeraldDark,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    _QuantityStepper(item: item, disabled: isBusy),
                  ],
                ),
                if (item.quantity > 1) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Line · $lineTotalText',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: kEyebrow,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThumb() {
    final url = item.baseImageUrl;
    return Container(
      width: 84,
      height: 84,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: kPageBg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: url != null
            ? CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.contain,
                placeholder: (_, __) => Container(color: kPillBg),
                errorWidget: (_, __, ___) => Container(
                  color: kPillBg,
                  alignment: Alignment.center,
                  child: const Icon(Icons.image_not_supported_outlined,
                      color: Color(0xFFCBD5E1), size: 24),
                ),
              )
            : Container(
                color: kPillBg,
                alignment: Alignment.center,
                child: const Icon(Icons.shopping_bag_outlined,
                    color: Color(0xFFCBD5E1), size: 24),
              ),
      ),
    );
  }
}

class _VariantChip extends StatelessWidget {
  final CartItemOption option;
  const _VariantChip({required this.option});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: kPillBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: kMuted,
            letterSpacing: 0.4,
          ),
          children: [
            TextSpan(text: '${option.label.toUpperCase()} · '),
            TextSpan(
              text: option.value.toUpperCase(),
              style: const TextStyle(
                color: kInk,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  final CartItemModel item;
  final bool disabled;

  const _QuantityStepper({required this.item, required this.disabled});

  void _change(BuildContext context, int delta) {
    final next = item.quantity + delta;
    if (next < 1) {
      context.read<CartBloc>().add(CartItemRemoved(item.id));
      return;
    }
    context
        .read<CartBloc>()
        .add(CartItemQuantityChanged(cartItemId: item.id, quantity: next));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: kEmerald,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: disabled ? null : () => _change(context, -1),
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Icon(
                Icons.remove_rounded,
                size: 16,
                color: disabled
                    ? Colors.white.withValues(alpha: 0.4)
                    : Colors.white,
              ),
            ),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 24),
            alignment: Alignment.center,
            child: Text(
              '${item.quantity}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
          InkWell(
            onTap: disabled ? null : () => _change(context, 1),
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Icon(
                Icons.add_rounded,
                size: 16,
                color: disabled
                    ? Colors.white.withValues(alpha: 0.4)
                    : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SavingsStrip extends StatelessWidget {
  final CartModel cart;
  const _SavingsStrip({required this.cart});

  @override
  Widget build(BuildContext context) {
    double mrpSavings = 0;
    for (final i in cart.items) {
      final mrp = i.originalPrice;
      if (mrp != null && mrp > i.price) {
        mrpSavings += (mrp - i.price) * i.quantity;
      }
    }
    final totalSavings = mrpSavings + cart.discountAmount;
    if (totalSavings <= 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: kEmerald.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: kEmerald.withValues(alpha: 0.25), width: 0.8),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
              color: kEmerald,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.savings_rounded,
                color: Colors.white, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'YOU\'RE SAVING ₹${totalSavings.toStringAsFixed(0)} ON THIS ORDER',
              style: const TextStyle(
                fontSize: 11.5,
                color: kEmeraldDark,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BillSummaryCard extends StatelessWidget {
  final CartModel cart;
  const _BillSummaryCard({required this.cart});

  @override
  Widget build(BuildContext context) {
    final subTotal =
        cart.formattedSubTotal ?? '₹${cart.subTotal.toStringAsFixed(0)}';
    final grandTotal =
        cart.formattedGrandTotal ?? '₹${cart.grandTotal.toStringAsFixed(0)}';
    final hasTax = cart.taxTotal > 0;
    final hasDiscount = cart.discountAmount > 0;

    double itemDiscount = 0;
    for (final i in cart.items) {
      final mrp = i.originalPrice;
      if (mrp != null && mrp > i.price) {
        itemDiscount += (mrp - i.price) * i.quantity;
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kCardBorder, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'BILL SUMMARY',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: kBlueAccent,
              letterSpacing: 2.0,
            ),
          ),
          const SizedBox(height: 14),
          _BillRow(
            label:
                'Item total (${cart.itemsCount} ${cart.itemsCount == 1 ? 'item' : 'items'})',
            value: subTotal,
          ),
          if (itemDiscount > 0) ...[
            const SizedBox(height: 10),
            _BillRow(
              label: 'Item discount',
              value: '− ₹${itemDiscount.toStringAsFixed(0)}',
              valueColor: kEmeraldDark,
            ),
          ],
          if (hasDiscount) ...[
            const SizedBox(height: 10),
            _BillRow(
              label: cart.couponCode != null && cart.couponCode!.isNotEmpty
                  ? 'Coupon (${cart.couponCode})'
                  : 'Coupon discount',
              value:
                  '− ${cart.formattedDiscountAmount ?? '₹${cart.discountAmount.toStringAsFixed(0)}'}',
              valueColor: kEmeraldDark,
            ),
          ],
          if (hasTax) ...[
            const SizedBox(height: 10),
            _BillRow(
              label: 'Taxes & charges',
              value: cart.formattedTaxTotal ??
                  '₹${cart.taxTotal.toStringAsFixed(0)}',
            ),
          ],
          const SizedBox(height: 10),
          const _BillRow(
            label: 'Delivery',
            value: 'Calculated at checkout',
            valueColor: kEyebrow,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: DashedDivider(),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Expanded(
                child: Text(
                  'TO PAY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: kEyebrow,
                    letterSpacing: 1.6,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  grandTotal,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: kInk,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ],
          ),
          if (itemDiscount + cart.discountAmount > 0) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: kEmerald.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'YOU SAVE ₹${(itemDiscount + cart.discountAmount).toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: kEmeraldDark,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BillRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _BillRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: kMuted,
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            color: valueColor ?? kInk,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.1,
          ),
        ),
      ],
    );
  }
}

/// Evenly-spaced dashes between line items and the grand total.
class DashedDivider extends StatelessWidget {
  const DashedDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const dashWidth = 4.0;
        const dashGap = 4.0;
        final count = (constraints.maxWidth / (dashWidth + dashGap)).floor();
        return Row(
          children: List.generate(count, (_) {
            return Container(
              width: dashWidth,
              height: 1.2,
              margin: const EdgeInsets.only(right: dashGap),
              color: const Color(0xFFE2E8F0),
            );
          }),
        );
      },
    );
  }
}

class _EmptyCartView extends StatelessWidget {
  final VoidCallback? onShop;

  const _EmptyCartView({this.onShop});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: kEmerald.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(40),
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 52,
                color: kEmeraldDark,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'YOUR BAG IS EMPTY',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: kInk,
                letterSpacing: 2.0,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Looks like you haven\'t added anything yet.\nExplore our stores to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: kMuted,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
            if (onShop != null) ...[
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: onShop,
                  icon: const Icon(Icons.storefront_rounded, size: 17),
                  label: const Text(
                    'CONTINUE SHOPPING',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.4,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kEmerald,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
