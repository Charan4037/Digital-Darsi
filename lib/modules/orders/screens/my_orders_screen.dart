import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/order_history_model.dart';
import '../../../data/storage/order_history_storage.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;
import 'order_detail_screen.dart';

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  late Future<List<OrderHistoryEntry>> _future;

  @override
  void initState() {
    super.initState();
    _future = _loadOrders();
  }

  Future<List<OrderHistoryEntry>> _loadOrders() async {
    final localOrders = await OrderHistoryStorage.load();

    List<OrderHistoryEntry>? apiOrders;
    try {
      apiOrders = await ApiService().getCustomerOrders();
    } catch (_) {
      return localOrders;
    }

    // Not authenticated — use local cache only
    if (apiOrders == null) return localOrders;

    // Build a lookup of local orders by orderId so we can enrich API entries
    // with item details and address that were saved at checkout time.
    final localById = <int, OrderHistoryEntry>{
      for (final o in localOrders)
        if (o.orderId != null) o.orderId!: o,
    };

    // Enrich API orders: prefer API items (which now include image_url), but
    // fall back to local items when the API returned none.
    final enriched = apiOrders.map((o) {
      final local = o.orderId != null ? localById[o.orderId] : null;
      final useLocalItems = o.items.isEmpty && local != null && local.items.isNotEmpty;
      return OrderHistoryEntry(
        incrementId: o.incrementId,
        orderId: o.orderId,
        placedAt: o.placedAt,
        status: o.status,
        grandTotal: o.grandTotal,
        formattedGrandTotal: o.formattedGrandTotal,
        subTotal: o.subTotal,
        formattedSubTotal: o.formattedSubTotal,
        taxTotal: o.taxTotal,
        discountAmount: o.discountAmount,
        itemsCount: o.itemsCount,
        items: useLocalItems ? local!.items : o.items,
        address: o.address ?? local?.address,
        shippingMethodTitle: o.shippingMethodTitle ?? local?.shippingMethodTitle,
        paymentMethodTitle: o.paymentMethodTitle ?? local?.paymentMethodTitle,
        paymentMethodCode: o.paymentMethodCode ?? local?.paymentMethodCode,
      );
    }).toList();

    // Include local-only orders that the API didn't return (e.g. guest orders
    // whose customerId wasn't linked, or orders placed on this device before
    // the account was verified).
    final apiIds = {
      for (final o in apiOrders)
        if (o.orderId != null) o.orderId!,
    };
    for (final local in localOrders) {
      if (local.orderId == null || !apiIds.contains(local.orderId)) {
        enriched.add(local);
      }
    }

    // Always show newest order first regardless of source.
    enriched.sort((a, b) => b.placedAt.compareTo(a.placedAt));
    return enriched;
  }

  void _refresh() {
    setState(() {
      _future = _loadOrders();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'My Orders',
          style: TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: FutureBuilder<List<OrderHistoryEntry>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const ListTileShimmer(
                itemCount: 5,
                tileHeight: 128,
              );
            }
            if (snapshot.hasError) {
              return ErrorStateView(
                message: 'We couldn\'t load your orders.',
                onRetry: _refresh,
              );
            }
            final orders = snapshot.data ?? const [];
            if (orders.isEmpty) return const _EmptyOrdersView();
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: orders.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) => _OrderCard(
                  order: orders[index],
                  onReturn: _refresh,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final OrderHistoryEntry order;
  final VoidCallback? onReturn;
  const _OrderCard({required this.order, this.onReturn});

  String _fmtDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    final hour12 = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
    final hh = hour12.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return 'Placed at $hh:$mm $period on $day/$m/$y';
  }

  String _fmtShortDate(DateTime d) => '${d.day}/${d.month}';

  @override
  Widget build(BuildContext context) {
    final total = order.formattedGrandTotal ?? formatInr(order.grandTotal);
    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OrderDetailScreen(order: order),
          ),
        );
        onReturn?.call();
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Order #${order.incrementId}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textColor,
                    ),
                  ),
                ),
                _StatusPill(status: order.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _fmtDate(order.placedAt),
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.secondaryTextColor,
              ),
            ),
            if (order.isPreorder) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.event_available_rounded, size: 13, color: AppColors.primaryColor),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Preorder${order.preorderDeliveryDate != null ? ' · delivery ${_fmtShortDate(order.preorderDeliveryDate!)}' : ''}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _ItemThumbs(items: order.items),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${order.itemsCount} ${order.itemsCount == 1 ? 'item' : 'items'}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryTextColor,
                    ),
                  ),
                ),
                Text(
                  total,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Stacked thumbnails of up to 3 items in the order, matching the aesthetic
/// of the cart item tiles (rounded 12, subtle surface fallback).
class _ItemThumbs extends StatelessWidget {
  final List<OrderHistoryItem> items;
  const _ItemThumbs({required this.items});

  @override
  Widget build(BuildContext context) {
    final shown = items.take(3).toList();
    if (shown.isEmpty) {
      return const SizedBox(width: 48, height: 48);
    }
    return SizedBox(
      width: 48.0 + (shown.length - 1) * 24,
      height: 48,
      child: Stack(
        children: [
          for (int i = 0; i < shown.length; i++)
            Positioned(
              left: i * 24.0,
              child: _thumb(shown[i].imageUrl),
            ),
        ],
      ),
    );
  }

  Widget _thumb(String? url) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: url != null
          ? CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(
                color: AppColors.primaryColor.withValues(alpha: 0.08),
              ),
              errorWidget: (_, __, ___) => Container(
                color: AppColors.primaryColor.withValues(alpha: 0.08),
                child: const Icon(
                  Icons.image_not_supported_outlined,
                  color: AppColors.primaryColor,
                  size: 18,
                ),
              ),
            )
          : Container(
              color: AppColors.primaryColor.withValues(alpha: 0.08),
              child: const Icon(
                Icons.shopping_bag_outlined,
                color: AppColors.primaryColor,
                size: 18,
              ),
            ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String status;
  const _StatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    const infoColor = Color(0xFF1A73E8);
    final s = status.toLowerCase();
    final (bg, fg) = switch (s) {
      'completed' || 'complete' || 'delivered' => (
          AppColors.successColor.withValues(alpha: 0.12),
          AppColors.successColor,
        ),
      'canceled' || 'cancelled' || 'refunded' || 'closed' => (
          AppColors.errorColor.withValues(alpha: 0.12),
          AppColors.errorColor,
        ),
      'pending' || '' => (
          AppColors.secondaryColor.withValues(alpha: 0.15),
          AppColors.secondaryColor,
        ),
      'processing' || 'confirmed' || 'shipped' || 'out_for_delivery' => (
          infoColor.withValues(alpha: 0.12),
          infoColor,
        ),
      _ => (
          AppColors.surfaceMutedDark,
          AppColors.secondaryTextColor,
        ),
    };
    final label = s.isEmpty
        ? 'Pending'
        : s == 'out_for_delivery'
            ? 'Out for Delivery'
            : s == 'closed'
                ? 'Refunded'
                : '${status[0].toUpperCase()}${status.substring(1)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _EmptyOrdersView extends StatelessWidget {
  const _EmptyOrdersView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 72,
              color: AppColors.primaryColor.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            const Text(
              'No orders yet',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.textColor,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Your placed orders will appear here.',
              style: TextStyle(color: AppColors.secondaryTextColor),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
