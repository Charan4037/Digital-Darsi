import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/cart_model.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../auth/screens/profile_completion_screen.dart';
import '../../auth/widgets/login_bottom_sheet.dart';
import '../../checkout/screens/checkout_screen.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kEmeraldDark, kPageBg, kInk, kCardBorder, kEyebrow,
        kMuted, kPillBg, kBlueAccent;
import '../bloc/cart_bloc.dart';
import '../bloc/cart_event.dart';
import '../bloc/cart_state.dart';

/// Fallback shown above items the backend doesn't tag with a vendor — keeps
/// the grouped layout visually consistent regardless of payload completeness.
const String _kUnknownStoreLabel = 'DarsiOnlineStore';

class CartScreen extends StatefulWidget {
  const CartScreen({Key? key}) : super(key: key);

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  CheckoutSettings _settings = CheckoutSettings.zero;

  @override
  void initState() {
    super.initState();
    _fetchSettings();
  }

  Future<void> _fetchSettings() async {
    try {
      final s = await ApiService().getCheckoutSettings();
      if (mounted) setState(() => _settings = s);
    } catch (_) {}
  }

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
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [kEmerald, kEmeraldDark],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Row(
            children: [
              if (canPop)
                _HeaderIconButton(
                  icon: Icons.arrow_back_rounded,
                  onTap: () => Navigator.of(context).maybePop(),
                )
              else
                const SizedBox(width: 42, height: 42),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'My Cart',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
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
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
        children: [
          for (var i = 0; i < groups.length; i++) ...[
            if (groups.length > 1 ||
                groups[i].storeName != _kUnknownStoreLabel) ...[
              if (i > 0) const SizedBox(height: 6),
              _StoreHeading(
                  name: groups[i].storeName, count: groups[i].items.length),
              const SizedBox(height: 12),
            ],
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kCardBorder, width: 0.8),
                boxShadow: [
                  BoxShadow(
                    color: kInk.withValues(alpha: 0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                children: [
                  for (var j = 0; j < groups[i].items.length; j++) ...[
                    if (j > 0)
                      const Divider(
                        height: 1,
                        color: Color(0xFFF1F5F9),
                        indent: 14,
                        endIndent: 14,
                      ),
                    _BagItemRow(
                      item: groups[i].items[j],
                      isBusy: state.mutatingItemId == groups[i].items[j].id,
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
          _SavingsStrip(cart: state.cart!),
          const SizedBox(height: 16),
          _BillSummaryCard(cart: state.cart!),
          const SizedBox(height: 4),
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
    // Minimum-order eligibility is based on item subtotal only (not extra
    // charges/shipping) — must match the same basis the backend checkout
    // guard uses, or a cart that clears the bar here can get rejected there.
    final belowMin = _settings.isBelowMinimum(cart.subTotal);
    final shortfall = _settings.shortfall(cart.subTotal);
    final progress =
        (_settings.hasMinimum ? cart.subTotal / _settings.minimumOrderValue : 1.0)
            .clamp(0.0, 1.0);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Minimum order progress row — integrated inside the white panel.
            if (belowMin) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          belowMin
                              ? Icons.shopping_bag_outlined
                              : Icons.check_circle_rounded,
                          size: 13,
                          color: belowMin
                              ? const Color(0xFFE65100)
                              : const Color(0xFF2E7D32),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            belowMin
                                ? 'Add ₹${shortfall.toStringAsFixed(0)} more · Min. order ₹${_settings.minimumOrderValue.toStringAsFixed(0)}'
                                : 'Minimum order value met!',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: belowMin
                                  ? const Color(0xFFE65100)
                                  : const Color(0xFF2E7D32),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        backgroundColor: const Color(0xFFEEEEEE),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          belowMin
                              ? const Color(0xFFE65100)
                              : const Color(0xFF2E7D32),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Divider(height: 1, color: Color(0xFFF0F0F0)),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Cart Total',
                          style: TextStyle(
                            fontSize: 10,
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
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 6,
                    child: Container(
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: belowMin
                            ? const LinearGradient(
                                colors: [Color(0xFFBDBDBD), Color(0xFF9E9E9E)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : const LinearGradient(
                                colors: [kEmerald, kEmeraldDark],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: (belowMin
                                    ? Colors.grey
                                    : kEmerald)
                                .withValues(alpha: 0.20),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _openCheckout(context),
                          child: Center(
                            child: belowMin
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.add_shopping_cart_rounded,
                                          size: 15, color: Colors.white),
                                      const SizedBox(width: 6),
                                      Text(
                                        'ADD ₹${shortfall.toStringAsFixed(0)} MORE',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.1,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  )
                                : const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'CHECKOUT',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.6,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Icon(Icons.arrow_forward_rounded,
                                          size: 17, color: Colors.white),
                                    ],
                                  ),
                          ),
                        ),
                      ),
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

  Future<void> _openCheckout(BuildContext context) async {
    // Check minimum order value before proceeding.
    if (!context.mounted) return;
    final cartTotal =
        context.read<CartBloc>().state.cart?.subTotal ?? 0.0;
    if (_settings.isBelowMinimum(cartTotal)) {
      final shortfall = _settings.shortfall(cartTotal);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.shopping_cart_outlined,
                  color: Color(0xFFE65100), size: 22),
              SizedBox(width: 10),
              Text('Minimum Order Required',
                  style: TextStyle(fontSize: 16,
                      fontWeight: FontWeight.w800)),
            ],
          ),
          content: Text(
            'The minimum order value is '
            '₹${_settings.minimumOrderValue.toStringAsFixed(0)}.\n\n'
            'Please add ₹${shortfall.toStringAsFixed(0)} more to proceed.',
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('GOT IT',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final isGuest = prefs.getBool('is_guest') ?? true;

    if (!context.mounted) return;

    if (isGuest) {
      // Capture guest cart ID before login so we can merge it after auth.
      final guestCartId = context.read<CartBloc>().state.cart?.id;

      final result = await showModalBottomSheet<LoginBottomSheetResult>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => const LoginBottomSheet(),
      );

      if (result == null) return; // user dismissed without logging in
      if (!context.mounted) return;

      // Merge the guest cart into the authenticated customer's cart so items
      // added before login are not lost.
      if (guestCartId != null) {
        try {
          await ApiService().mergeCart(guestCartId);
        } catch (e) {
          debugPrint('[Cart] guest cart merge failed: $e');
        }
        if (context.mounted) {
          context.read<CartBloc>().add(const CartLoadRequested());
        }
      }

      if (!context.mounted) return;

      if (result.needsProfileCompletion) {
        // New user — collect profile details first, then go to checkout.
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const ProfileCompletionScreen(fromCart: true),
          ),
        );
        return;
      }
      // Existing user — fall through to checkout.
    }

    if (!context.mounted) return;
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
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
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
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [kEmerald, kEmeraldDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.storefront_rounded,
                size: 15, color: Colors.white),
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
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: kPillBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$count ${count == 1 ? 'item' : 'items'}',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: kEyebrow,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BagItemRow extends StatelessWidget {
  final CartItemModel item;
  final bool isBusy;

  const _BagItemRow({required this.item, required this.isBusy});

  @override
  Widget build(BuildContext context) {
    final priceText =
        item.formattedPrice ?? '₹${item.price.toStringAsFixed(0)}';
    final lineTotalText =
        item.formattedTotal ?? '₹${item.total.toStringAsFixed(0)}';
    final mrpText = item.formattedOriginalPrice;
    final hasMrp = mrpText != null && (item.originalPrice ?? 0) > item.price;
    final double savings =
        hasMrp ? (item.originalPrice! - item.price) * item.quantity : 0;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildThumb(),
          const SizedBox(width: 14),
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
                    if (isBusy)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: kMuted,
                        ),
                      )
                    else
                      GestureDetector(
                        onTap: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20)),
                              title: const Text('Remove item?'),
                              content: Text(
                                  'Remove "${item.name}" from your bag?'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(ctx, true),
                                  style: TextButton.styleFrom(
                                      foregroundColor:
                                          AppColors.errorColor),
                                  child: const Text('Remove'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true && context.mounted) {
                            context
                                .read<CartBloc>()
                                .add(CartItemRemoved(item.id));
                          }
                        },
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: Colors.redAccent,
                        ),
                      ),
                  ],
                ),
                if (item.sku != null && item.sku!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'SKU: ${item.sku}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: kEyebrow,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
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
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      priceText,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: kInk,
                        letterSpacing: -0.5,
                      ),
                    ),
                    if (hasMrp)
                      Text(
                        mrpText,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: kEyebrow,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: kEyebrow,
                        ),
                      ),
                    if (savings > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: kEmerald.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '−₹${savings.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: kEmeraldDark,
                            fontWeight: FontWeight.w900,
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
                    if (item.quantity > 1)
                      Text(
                        'Total  $lineTotalText',
                        style: const TextStyle(
                          fontSize: 11,
                          color: kEyebrow,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    _QuantityStepper(item: item, disabled: isBusy),
                  ],
                ),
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
      width: 90,
      height: 90,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: kPageBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: kCardBorder, width: 0.8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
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
        borderRadius: BorderRadius.circular(6),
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

    // Tapping "+" while already at the cap (or "-" while already at the
    // floor) still calls through here rather than being disabled outright —
    // a silently-disabled button gives the user no explanation for why
    // nothing happened, so we show a toast instead.
    if (delta > 0 && item.maxQty != null && next > item.maxQty!) {
      _showLimitToast(context, 'You can add this item up to ${item.maxQty} only');
      return;
    }

    if (delta < 0 && next < item.minQty) {
      if (next < 1) {
        context.read<CartBloc>().add(CartItemRemoved(item.id));
        return;
      }
      _showLimitToast(context, 'You need at least ${item.minQty} of this item');
      return;
    }

    context
        .read<CartBloc>()
        .add(CartItemQuantityChanged(cartItemId: item.id, quantity: next));
  }

  void _showLimitToast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// Whether the + button is at the cap (dims it, but it stays tappable).
  bool get _isAtMaxQty => item.maxQty != null && item.quantity >= item.maxQty!;

  /// Whether the - button is at the floor (dims it, but it stays tappable).
  bool get _isAtMinQty => item.quantity <= item.minQty || item.quantity <= 1;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: disabled ? kEmerald.withValues(alpha: 0.3) : kEmerald,
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            // Stays tappable even at the floor (only truly disabled while a
            // mutation is in flight) so tapping it still surfaces the "why"
            // toast instead of doing nothing.
            onTap: disabled ? null : () => _change(context, -1),
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Icon(
                Icons.remove_rounded,
                size: 16,
                color: (disabled || _isAtMinQty)
                    ? kEmerald.withValues(alpha: 0.3)
                    : kEmerald,
              ),
            ),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 28),
            alignment: Alignment.center,
            child: Text(
              '${item.quantity}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: (disabled || _isAtMaxQty)
                    ? kEmerald.withValues(alpha: 0.4)
                    : kEmeraldDark,
              ),
            ),
          ),
          InkWell(
            // Stays tappable even at the cap (only truly disabled while a
            // mutation is in flight) so tapping it still surfaces the "why"
            // toast instead of doing nothing.
            onTap: disabled ? null : () => _change(context, 1),
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Icon(
                Icons.add_rounded,
                size: 16,
                color: (disabled || _isAtMaxQty)
                    ? kEmerald.withValues(alpha: 0.3)
                    : kEmerald,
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
      padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFD1FAE5), Color(0xFFECFDF5)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: kEmerald.withValues(alpha: 0.30), width: 0.8),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [kEmerald, kEmeraldDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.local_offer_rounded,
                color: Colors.white, size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'YAYY! YOU\'RE SAVING',
                  style: TextStyle(
                    fontSize: 10,
                    color: kEmeraldDark,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '₹${totalSavings.toStringAsFixed(0)} on this order',
                  style: const TextStyle(
                    fontSize: 14,
                    color: kEmeraldDark,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.celebration_rounded, color: kEmerald, size: 22),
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
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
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
          // Section header with accent bar
          Row(
            children: [
              Container(
                width: 3.5,
                height: 17,
                decoration: BoxDecoration(
                  color: kBlueAccent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'BILL SUMMARY',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: kBlueAccent,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _BillRow(
            label:
                'Item total (${cart.itemsCount} ${cart.itemsCount == 1 ? 'item' : 'items'})',
            value: subTotal,
          ),
          if (itemDiscount > 0) ...[
            const SizedBox(height: 12),
            _BillRow(
              label: 'Item discount',
              value: '− ₹${itemDiscount.toStringAsFixed(0)}',
              valueColor: kEmeraldDark,
            ),
          ],
          if (hasDiscount) ...[
            const SizedBox(height: 12),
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
            const SizedBox(height: 12),
            _BillRow(
              label: 'Taxes & charges',
              value: cart.formattedTaxTotal ??
                  '₹${cart.taxTotal.toStringAsFixed(0)}',
            ),
          ],
          for (final charge in cart.extraCharges) ...[
            const SizedBox(height: 12),
            _BillRow(
              label: charge.name,
              value: '₹${charge.amount.toStringAsFixed(0)}',
            ),
          ],
          const SizedBox(height: 12),
          const _BillRow(
            label: 'Delivery Charges',
            value: 'Calculated at checkout',
            valueColor: kEyebrow,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: DashedDivider(),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: Text(
                  'Cart Total',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: kInk,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                grandTotal,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: kInk,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
          if (itemDiscount + cart.discountAmount > 0) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFD1FAE5), Color(0xFFECFDF5)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: kEmerald.withValues(alpha: 0.25), width: 0.8),
                ),
                child: Text(
                  'YOU SAVE ₹${(itemDiscount + cart.discountAmount).toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: kEmeraldDark,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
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
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    kEmerald.withValues(alpha: 0.14),
                    kEmerald.withValues(alpha: 0.05),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: kEmerald.withValues(alpha: 0.15), width: 1),
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 56,
                color: kEmeraldDark,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'YOUR BAG IS EMPTY',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: kInk,
                letterSpacing: 2.0,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Looks like you haven\'t added anything yet.\nExplore our stores to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: kMuted,
                fontWeight: FontWeight.w500,
                height: 1.5,
              ),
            ),
            if (onShop != null) ...[
              const SizedBox(height: 24),
              Container(
                height: 50,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [kEmerald, kEmeraldDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: kEmerald.withValues(alpha: 0.30),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onShop,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 28),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.storefront_rounded,
                              size: 17, color: Colors.white),
                          SizedBox(width: 8),
                          Text(
                            'CONTINUE SHOPPING',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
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

