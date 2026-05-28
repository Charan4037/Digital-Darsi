import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/order_history_model.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;
import 'rate_order_screen.dart';

/// Full details for a single order. When the order was loaded from the API
/// list endpoint its items list is empty (the list API omits items for
/// performance). In that case we fire a single detail fetch on init so items
/// appear as soon as they arrive from the server.
class OrderDetailScreen extends StatefulWidget {
  final OrderHistoryEntry order;
  const OrderDetailScreen({super.key, required this.order});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late OrderHistoryEntry _order;
  bool _loadingItems = false;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    // If the order has no items (API list response omits them) and we know the
    // orderId, fetch the full detail so items are shown.
    if (_order.items.isEmpty && _order.orderId != null) {
      _fetchFullDetail();
    }
  }

  Future<void> _fetchFullDetail() async {
    setState(() => _loadingItems = true);
    try {
      final full = await ApiService().getCustomerOrderDetail(_order.orderId!);
      if (full != null && mounted) {
        setState(() {
          _order = OrderHistoryEntry(
            incrementId: _order.incrementId,
            orderId: _order.orderId,
            placedAt: _order.placedAt,
            status: _order.status,
            grandTotal: _order.grandTotal,
            formattedGrandTotal: _order.formattedGrandTotal,
            subTotal: _order.subTotal,
            formattedSubTotal: _order.formattedSubTotal,
            taxTotal: _order.taxTotal,
            discountAmount: _order.discountAmount,
            itemsCount: _order.itemsCount,
            items: full.items,
            address: _order.address ?? full.address,
            shippingMethodTitle:
                _order.shippingMethodTitle ?? full.shippingMethodTitle,
            paymentMethodTitle:
                _order.paymentMethodTitle ?? full.paymentMethodTitle,
          );
        });
      }
    } finally {
      if (mounted) setState(() => _loadingItems = false);
    }
  }

  String _fmtDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '$day/$m/${d.year}  $hh:$mm';
  }

  String _money(double v, String? formatted) =>
      formatted ?? '₹${v.toStringAsFixed(0)}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'Order Details',
          style: TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            _headerCard(),
            const SizedBox(height: 12),
            _sectionTitle('Items'),
            const SizedBox(height: 8),
            if (_loadingItems)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_order.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No item details available.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
              )
            else
              ..._order.items.map((i) => _itemTile(i)),
            const SizedBox(height: 12),
            if (_order.address != null) ...[
              _sectionTitle('Delivery Address'),
              const SizedBox(height: 8),
              _addressCard(_order.address!),
              const SizedBox(height: 12),
            ],
            _sectionTitle('Shipping & Payment'),
            const SizedBox(height: 8),
            _kvCard([
              _kv(
                icon: Icons.local_shipping_outlined,
                label: 'Shipping',
                value: _order.shippingMethodTitle ?? '—',
              ),
              _kv(
                icon: Icons.payment_outlined,
                label: 'Payment',
                value: _order.paymentMethodTitle ?? '—',
              ),
            ]),
            const SizedBox(height: 12),
            _sectionTitle('Order Summary'),
            const SizedBox(height: 8),
            _summaryCard(),
            if (_isCompleted && _order.items.isNotEmpty && !_loadingItems) ...[
              const SizedBox(height: 20),
              _RateProductsButton(
                onTap: () async {
                  final rated = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => RateOrderScreen(order: _order),
                    ),
                  );
                  if (rated == true && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Reviews submitted! Thank you.'),
                        backgroundColor: AppColors.successColor,
                      ),
                    );
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _isCompleted {
    final s = _order.status.toLowerCase();
    return s == 'completed' || s == 'complete' || s == 'delivered';
  }

  Widget _headerCard() {
    return Container(
      padding: const EdgeInsets.all(16),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Order ID',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryTextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '#${_order.incrementId}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textColor,
                      ),
                    ),
                  ],
                ),
              ),
              _statusPill(_order.status),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 14,
                color: AppColors.secondaryTextColor,
              ),
              const SizedBox(width: 4),
              Text(
                'Placed on ${_fmtDate(_order.placedAt)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.secondaryTextColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusPill(String status) {
    final (bg, fg) = switch (status.toLowerCase()) {
      'completed' || 'complete' => (
          AppColors.successColor.withValues(alpha: 0.12),
          AppColors.successColor,
        ),
      'canceled' || 'cancelled' => (
          AppColors.errorColor.withValues(alpha: 0.12),
          AppColors.errorColor,
        ),
      _ => (
          AppColors.secondaryColor.withValues(alpha: 0.18),
          AppColors.secondaryColor,
        ),
    };
    final label = status.isEmpty
        ? 'Pending'
        : '${status[0].toUpperCase()}${status.substring(1)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: AppColors.textColor,
      ),
    );
  }

  Widget _itemTile(OrderHistoryItem item) {
    final price = item.formattedTotal ??
        item.formattedPrice ??
        '₹${item.total.toStringAsFixed(0)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 60,
              height: 60,
              child: item.imageUrl != null
                  ? CachedNetworkImage(
                      imageUrl: item.imageUrl!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        color:
                            AppColors.primaryColor.withValues(alpha: 0.08),
                      ),
                      errorWidget: (_, __, ___) => Container(
                        color:
                            AppColors.primaryColor.withValues(alpha: 0.08),
                        child: const Icon(
                          Icons.image_not_supported_outlined,
                          color: AppColors.primaryColor,
                        ),
                      ),
                    )
                  : Container(
                      color: AppColors.primaryColor.withValues(alpha: 0.08),
                      child: const Icon(
                        Icons.shopping_bag_outlined,
                        color: AppColors.primaryColor,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textColor,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  'Qty: ${item.quantity}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
              ],
            ),
          ),
          Text(
            price,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _addressCard(OrderHistoryAddress a) {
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
            child: const Icon(
              Icons.location_on_outlined,
              color: AppColors.primaryColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.fullName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  a.address,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textColor,
                  ),
                ),
                Text(
                  '${a.city}, ${a.state} ${a.postcode}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textColor,
                  ),
                ),
                Text(
                  a.country,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  a.phone,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
                if (a.email.isNotEmpty)
                  Text(
                    a.email,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryTextColor,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kvCard(List<Widget> rows) {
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
      child: Column(children: rows),
    );
  }

  Widget _kv({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primaryColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: AppColors.primaryColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryTextColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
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

  Widget _summaryCard() {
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
          _summaryRow(
              'Subtotal', _money(_order.subTotal, _order.formattedSubTotal)),
          if (_order.taxTotal > 0)
            _summaryRow('Tax', _money(_order.taxTotal, null)),
          if (_order.discountAmount > 0)
            _summaryRow(
              'Discount',
              '- ${_money(_order.discountAmount, null)}',
            ),
          const Divider(height: 20, color: AppColors.dividerColor),
          _summaryRow(
            'Total',
            _money(_order.grandTotal, _order.formattedGrandTotal),
            bold: true,
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false}) {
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

class _RateProductsButton extends StatelessWidget {
  final VoidCallback onTap;
  const _RateProductsButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primaryColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          alignment: Alignment.center,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.star_rate_rounded, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text(
                'Rate Your Products',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
