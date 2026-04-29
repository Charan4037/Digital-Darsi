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
            ));
        },
        builder: (context, state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context, state),
              Expanded(child: _buildBody(context, state)),
              if (!state.isEmpty) _buildSummary(context, state.cart!),
            ],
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
    return Padding(
      padding: EdgeInsets.fromLTRB(canPop ? 4 : 16, 16, 16, 8),
      child: Row(
        children: [
          if (canPop)
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded,
                  color: AppColors.textColor),
            ),
          const Expanded(
            child: Text(
              'My Cart',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.textColor,
              ),
            ),
          ),
          if (!state.isEmpty)
            TextButton.icon(
              onPressed: state.isMutating
                  ? null
                  : () => _confirmClear(context),
              icon: const Icon(Icons.delete_sweep_outlined,
                  color: AppColors.errorColor, size: 20),
              label: const Text(
                'Clear',
                style: TextStyle(color: AppColors.errorColor),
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
        tileHeight: 108,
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
      return const _EmptyCartView();
    }

    final items = state.cart!.items;
    return RefreshIndicator(
      onRefresh: () async {
        context.read<CartBloc>().add(const CartLoadRequested());
      },
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = items[index];
          return _CartItemTile(
            item: item,
            isBusy: state.mutatingItemId == item.id,
          );
        },
      ),
    );
  }

  Widget _buildSummary(BuildContext context, CartModel cart) {
    final total = cart.formattedGrandTotal ?? '\u20B9${cart.grandTotal.toStringAsFixed(0)}';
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Total (${cart.itemsCount} ${cart.itemsCount == 1 ? 'item' : 'items'})',
                  style: const TextStyle(
                    fontSize: 16,
                    color: AppColors.secondaryTextColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                total,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: () => _openCheckout(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Proceed to Checkout',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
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

class _CartItemTile extends StatelessWidget {
  final CartItemModel item;
  final bool isBusy;

  const _CartItemTile({required this.item, required this.isBusy});

  @override
  Widget build(BuildContext context) {
    final priceText = item.formattedPrice ??
        '\u20B9${item.price.toStringAsFixed(0)}';
    return Container(
      padding: const EdgeInsets.all(12),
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
          _buildThumb(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textColor,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  priceText,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryColor,
                  ),
                ),
                const SizedBox(height: 8),
                _QuantityStepper(item: item, disabled: isBusy),
              ],
            ),
          ),
          isBusy
              ? const SizedBox(
                  width: 40,
                  height: 40,
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: AppColors.errorColor, size: 22),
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 64,
        height: 64,
        child: url != null
            ? CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(
                  color: AppColors.primaryColor.withValues(alpha: 0.08),
                ),
                errorWidget: (_, __, ___) => Container(
                  color: AppColors.primaryColor.withValues(alpha: 0.08),
                  child: const Icon(Icons.image_not_supported_outlined,
                      color: AppColors.primaryColor),
                ),
              )
            : Container(
                color: AppColors.primaryColor.withValues(alpha: 0.08),
                child: const Icon(Icons.shopping_bag_outlined,
                    color: AppColors.primaryColor),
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
        border: Border.all(color: AppColors.borderColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _stepButton(
            icon: Icons.remove,
            onTap: disabled ? null : () => _change(context, -1),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              '${item.quantity}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textColor,
              ),
            ),
          ),
          _stepButton(
            icon: Icons.add,
            onTap: disabled ? null : () => _change(context, 1),
          ),
        ],
      ),
    );
  }

  Widget _stepButton({required IconData icon, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(
          icon,
          size: 16,
          color: onTap == null
              ? AppColors.secondaryTextColor
              : AppColors.textColor,
        ),
      ),
    );
  }
}

class _EmptyCartView extends StatelessWidget {
  const _EmptyCartView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.shopping_cart_outlined,
            size: 72,
            color: AppColors.primaryColor.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          const Text(
            'Your cart is empty',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.textColor,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Add items to get started',
            style: TextStyle(color: AppColors.secondaryTextColor),
          ),
        ],
      ),
    );
  }
}

