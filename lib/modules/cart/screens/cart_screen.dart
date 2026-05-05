import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../data/models/cart_model.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../checkout/screens/checkout_screen.dart';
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
    return SafeArea(
      child: BlocConsumer<CartBloc, CartState>(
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
          return Container(
            color: AppColors.backgroundColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context, state),
                Expanded(child: _buildBody(context, state)),
                if (!state.isEmpty) _buildSummary(context, state.cart!),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context, CartState state) {
    // Cart shows up two ways: as a bottom-nav tab (no back stack) and as a
    // pushed route from the catalog shortcuts. The back arrow only renders
    // in the second case so the tab view stays unchanged.
    final canPop = Navigator.of(context).canPop();
    final count = state.itemCount;
    final subtitle = state.isEmpty
        ? 'No items yet'
        : '$count ${count == 1 ? 'item' : 'items'} in your bag';
    return Padding(
      padding: EdgeInsets.fromLTRB(canPop ? 4 : 16, 14, 8, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (canPop)
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded,
                  color: AppColors.textColor),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'My Cart',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textColor,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.secondaryTextColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (!state.isEmpty)
            IconButton(
              tooltip: 'Clear cart',
              onPressed: state.isMutating ? null : () => _confirmClear(context),
              icon: const Icon(
                Icons.delete_sweep_outlined,
                color: AppColors.errorColor,
                size: 22,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, CartState state) {
    if (state.status == CartStatus.loading && state.cart == null) {
      return const ListTileShimmer(
        itemCount: 4,
        padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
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
      onRefresh: () async {
        context.read<CartBloc>().add(const CartLoadRequested());
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          for (var i = 0; i < groups.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == groups.length - 1 ? 16 : 18),
              child: _StoreGroupCard(
                storeName: groups[i].storeName,
                items: groups[i].items,
                mutatingItemId: state.mutatingItemId,
                showStoreHeader: groups.length > 1 ||
                    groups[i].storeName != _kUnknownStoreLabel,
              ),
            ),
          _SavingsStrip(cart: state.cart!),
          const SizedBox(height: 16),
          _BillSummaryCard(cart: state.cart!),
        ],
      ),
    );
  }

  /// Groups items by [CartItemModel.storeName] (falling back to a single
  /// default bucket) so a multi-store cart renders one section per vendor —
  /// the order of first appearance is preserved.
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

  /// Compact sticky checkout bar — only the grand total + the CTA. The full
  /// price breakdown lives in [_BillSummaryCard] inside the scroll area, so
  /// the bottom bar stays out of the way and matches the pattern users know
  /// from Amazon / Flipkart / Blinkit.
  Widget _buildSummary(BuildContext context, CartModel cart) {
    final grandTotal =
        cart.formattedGrandTotal ?? '₹${cart.grandTotal.toStringAsFixed(0)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryTextColor,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                // FittedBox shrinks long currency strings (e.g. ₹1,00,000)
                // to fit the column instead of triggering a render overflow
                // on narrow / large-text-scale devices.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    grandTotal,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textColor,
                      letterSpacing: -0.5,
                      height: 1.1,
                    ),
                  ),
                ),
                const Text(
                  'Inclusive of all taxes',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.tertiaryTextColor,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
                  backgroundColor: AppColors.primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Flexible(
                      child: Text(
                        'Proceed to Checkout',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    SizedBox(width: 6),
                    Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Opens the 4-step checkout flow. We hand the existing [CartBloc] down
  /// through a `BlocProvider.value` so the Review step can read cart totals
  /// (and so [CartBloc.add(CartCleared())] from the checkout flow's success
  /// listener affects the same instance the tab screen is watching).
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
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Clear cart?'),
        content: const Text('All items will be removed from your cart.'),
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

/// Card-shaped store section: store header on top, an item list below,
/// separated by hairline dividers. Visually unifies items from the same
/// vendor so a multi-store cart still feels organised.
class _StoreGroupCard extends StatelessWidget {
  final String storeName;
  final List<CartItemModel> items;
  final int? mutatingItemId;
  final bool showStoreHeader;

  const _StoreGroupCard({
    required this.storeName,
    required this.items,
    required this.mutatingItemId,
    required this.showStoreHeader,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.dividerColor.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showStoreHeader) _StoreHeader(name: storeName, count: items.length),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Divider(height: 1, color: AppColors.dividerColor),
              ),
            _CartItemTile(
              item: items[i],
              isBusy: mutatingItemId == items[i].id,
            ),
          ],
        ],
      ),
    );
  }
}

class _StoreHeader extends StatelessWidget {
  final String name;
  final int count;

  const _StoreHeader({required this.name, required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted.withValues(alpha: 0.55),
        border: Border(
          bottom: BorderSide(
            color: AppColors.dividerColor.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppColors.primaryColor,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.storefront_rounded,
              size: 16,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textColor,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$count ${count == 1 ? 'item' : 'items'}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryTextColor,
                    fontWeight: FontWeight.w500,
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

class _CartItemTile extends StatelessWidget {
  final CartItemModel item;
  final bool isBusy;

  const _CartItemTile({required this.item, required this.isBusy});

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

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildThumb(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textColor,
                    letterSpacing: -0.2,
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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
                const SizedBox(height: 8),
                // Wrap (instead of Row) so the MRP strikethrough and the
                // savings badge spill onto a second line on narrow screens
                // instead of triggering a horizontal render overflow.
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      priceText,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textColor,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (hasMrp)
                      Text(
                        mrpText,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.tertiaryTextColor,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: AppColors.tertiaryTextColor,
                        ),
                      ),
                    if (savings > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.successColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Save ₹${savings.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.successColor,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _QuantityStepper(item: item, disabled: isBusy),
                    const SizedBox(width: 8),
                    // Flexible + ellipsis — line totals like ₹12,34,500 won't
                    // shove the stepper off-screen on narrow phones.
                    Flexible(
                      child: Text(
                        lineTotalText,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textColor,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          isBusy
              ? const SizedBox(
                  width: 36,
                  height: 36,
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  tooltip: 'Remove',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.tertiaryTextColor, size: 20),
                  onPressed: () => context
                      .read<CartBloc>()
                      .add(CartItemRemoved(item.id)),
                ),
        ],
      ),
    );
  }

  Widget _buildThumb() {
    final url = item.baseImageUrl;
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: url != null
          ? CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(
                color: AppColors.surfaceMuted,
              ),
              errorWidget: (_, __, ___) => Container(
                color: AppColors.surfaceMuted,
                child: const Icon(Icons.image_not_supported_outlined,
                    color: AppColors.tertiaryTextColor, size: 22),
              ),
            )
          : Container(
              color: AppColors.surfaceMuted,
              child: const Icon(Icons.shopping_bag_outlined,
                  color: AppColors.tertiaryTextColor, size: 22),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.dividerColor),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppColors.secondaryTextColor,
            letterSpacing: -0.1,
          ),
          children: [
            TextSpan(text: '${option.label}: '),
            TextSpan(
              text: option.value,
              style: const TextStyle(
                color: AppColors.textColor,
                fontWeight: FontWeight.w700,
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
      decoration: BoxDecoration(
        color: AppColors.primaryColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _stepButton(
            icon: Icons.remove_rounded,
            onTap: disabled ? null : () => _change(context, -1),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 28),
            alignment: Alignment.center,
            child: Text(
              '${item.quantity}',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.2,
              ),
            ),
          ),
          _stepButton(
            icon: Icons.add_rounded,
            onTap: disabled ? null : () => _change(context, 1),
          ),
        ],
      ),
    );
  }

  Widget _stepButton({required IconData icon, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Icon(
          icon,
          size: 16,
          color: onTap == null
              ? Colors.white.withValues(alpha: 0.4)
              : Colors.white,
        ),
      ),
    );
  }
}

/// Slim "you saved" strip rendered below the items list — only appears when
/// there's something positive to highlight, so it stays out of the way for
/// full-price carts.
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.successColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.successColor.withValues(alpha: 0.20),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.savings_outlined,
              color: AppColors.successColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'You\'re saving ₹${totalSavings.toStringAsFixed(0)} on this order',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.successColor,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Itemised price breakdown rendered below the cart items — the canonical
/// "Bill Summary" pattern from Amazon / Flipkart / Swiggy / Zomato. Lives in
/// the scroll area so the sticky bottom bar can stay slim.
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

    // MRP-based savings — same calculation as the savings strip, surfaced
    // here as an "Item discount" line when relevant.
    double itemDiscount = 0;
    for (final i in cart.items) {
      final mrp = i.originalPrice;
      if (mrp != null && mrp > i.price) {
        itemDiscount += (mrp - i.price) * i.quantity;
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.dividerColor.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.receipt_long_rounded,
                      size: 16, color: AppColors.textColor),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Bill Summary',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textColor,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.dividerColor),
          // Rows
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              children: [
                _BillRow(
                  label:
                      'Item total (${cart.itemsCount} ${cart.itemsCount == 1 ? 'item' : 'items'})',
                  value: subTotal,
                ),
                if (itemDiscount > 0) ...[
                  const SizedBox(height: 8),
                  _BillRow(
                    label: 'Item discount',
                    value: '− ₹${itemDiscount.toStringAsFixed(0)}',
                    valueColor: AppColors.successColor,
                  ),
                ],
                if (hasDiscount) ...[
                  const SizedBox(height: 8),
                  _BillRow(
                    label: cart.couponCode != null && cart.couponCode!.isNotEmpty
                        ? 'Coupon (${cart.couponCode})'
                        : 'Coupon discount',
                    value:
                        '− ${cart.formattedDiscountAmount ?? '₹${cart.discountAmount.toStringAsFixed(0)}'}',
                    valueColor: AppColors.successColor,
                  ),
                ],
                if (hasTax) ...[
                  const SizedBox(height: 8),
                  _BillRow(
                    label: 'Taxes & charges',
                    value: cart.formattedTaxTotal ??
                        '₹${cart.taxTotal.toStringAsFixed(0)}',
                  ),
                ],
                const SizedBox(height: 8),
                _BillRow(
                  label: 'Delivery',
                  value: 'Calculated at checkout',
                  valueColor: AppColors.secondaryTextColor,
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: DashedDivider(),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'To Pay',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textColor,
                        letterSpacing: -0.3,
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
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textColor,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                if (itemDiscount + cart.discountAmount > 0) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'You save ₹${(itemDiscount + cart.discountAmount).toStringAsFixed(0)} on this order',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.successColor,
                        fontWeight: FontWeight.w700,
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
              color: AppColors.secondaryTextColor,
              fontWeight: FontWeight.w500,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            color: valueColor ?? AppColors.textColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// Bill-summary divider drawn as evenly-spaced dashes — visually separates
/// the line items from the grand total without competing with the card's own
/// border.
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
              height: 1,
              margin: const EdgeInsets.only(right: dashGap),
              color: AppColors.dividerColor,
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
                color: AppColors.surfaceMuted,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.shopping_bag_outlined,
                size: 56,
                color: AppColors.primaryColor.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Your cart is empty',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textColor,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Looks like you haven\'t added anything yet.\nExplore our stores to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.secondaryTextColor,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
            if (onShop != null) ...[
              const SizedBox(height: 20),
              SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: onShop,
                  icon: const Icon(Icons.storefront_rounded, size: 18),
                  label: const Text('Continue shopping'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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
