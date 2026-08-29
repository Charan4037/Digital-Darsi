import 'package:flutter/material.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/vendor_models.dart';

class VendorOrderDetailScreen extends StatefulWidget {
  final VendorOrder order;
  const VendorOrderDetailScreen({super.key, required this.order});

  @override
  State<VendorOrderDetailScreen> createState() =>
      _VendorOrderDetailScreenState();
}

class _VendorOrderDetailScreenState extends State<VendorOrderDetailScreen> {
  late VendorOrderStatus _currentStatus;

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.order.status;
  }

  VendorOrderStatus? _nextStatus() {
    switch (_currentStatus) {
      case VendorOrderStatus.pending:
        return VendorOrderStatus.processing;
      case VendorOrderStatus.processing:
        return VendorOrderStatus.shipped;
      case VendorOrderStatus.shipped:
        return VendorOrderStatus.completed;
      default:
        return null;
    }
  }

  String _nextStatusLabel() {
    switch (_currentStatus) {
      case VendorOrderStatus.pending:
        return 'Mark as Processing';
      case VendorOrderStatus.processing:
        return 'Mark as Shipped';
      case VendorOrderStatus.shipped:
        return 'Mark as Completed';
      default:
        return '';
    }
  }

  void _advanceStatus() {
    final next = _nextStatus();
    if (next == null) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Update Order Status',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text('Change status to "${next.statusLabel}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: kEmerald,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              setState(() => _currentStatus = next);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Order marked as ${next.statusLabel}'),
                  backgroundColor: kEmerald,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              );
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  void _cancelOrder() {
    if (_currentStatus == VendorOrderStatus.completed ||
        _currentStatus == VendorOrderStatus.cancelled)
      return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Cancel Order',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Are you sure you want to cancel this order? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('No'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE85C4B),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              setState(() => _currentStatus = VendorOrderStatus.cancelled);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Order cancelled'),
                  backgroundColor: const Color(0xFFE85C4B),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              );
            },
            child: const Text('Cancel Order'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: kInk),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              o.incrementId,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: kInk,
              ),
            ),
            Text(
              _formatDate(o.placedAt),
              style: const TextStyle(
                fontSize: 11,
                color: kMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _StatusBadge(status: _currentStatus),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          children: [
            // Status timeline
            _buildStatusTimeline(),
            const SizedBox(height: 16),

            // Customer info
            _buildSection(
              title: 'Customer',
              child: Column(
                children: [
                  _InfoRow(
                    icon: Icons.person_outline_rounded,
                    label: 'Name',
                    value: o.customerName,
                  ),
                  const SizedBox(height: 10),
                  _InfoRow(
                    icon: Icons.phone_outlined,
                    label: 'Phone',
                    value: o.customerPhone,
                  ),
                  const SizedBox(height: 10),
                  _InfoRow(
                    icon: Icons.location_on_outlined,
                    label: 'Delivery Address',
                    value: o.deliveryAddress,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Order items
            _buildSection(
              title: 'Items (${o.itemsCount})',
              child: Column(
                children: o.items.asMap().entries.map((e) {
                  final isLast = e.key == o.items.length - 1;
                  return Column(
                    children: [
                      _ItemRow(item: e.value),
                      if (!isLast)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Divider(height: 1, color: kCardBorder),
                        ),
                    ],
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // Payment & Shipping
            _buildSection(
              title: 'Payment & Shipping',
              child: Column(
                children: [
                  _InfoRow(
                    icon: Icons.payment_rounded,
                    label: 'Payment Method',
                    value: o.paymentMethod,
                  ),
                  const SizedBox(height: 10),
                  _InfoRow(
                    icon: Icons.local_shipping_rounded,
                    label: 'Shipping Method',
                    value: o.shippingMethod,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Price breakdown
            _buildSection(
              title: 'Bill Summary',
              child: Column(
                children: [
                  _BillRow(
                    label: 'Items Total',
                    value: formatInr(o.grandTotal),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(height: 1, color: kCardBorder),
                  ),
                  _BillRow(
                    label: 'Grand Total',
                    value: formatInr(o.grandTotal),
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Action buttons
            if (_nextStatus() != null)
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _advanceStatus,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kEmerald,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _nextStatusLabel(),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            if (_currentStatus != VendorOrderStatus.completed &&
                _currentStatus != VendorOrderStatus.cancelled) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 52,
                child: OutlinedButton(
                  onPressed: _cancelOrder,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE85C4B),
                    side: const BorderSide(color: Color(0xFFE85C4B)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Cancel Order',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusTimeline() {
    final steps = [
      VendorOrderStatus.pending,
      VendorOrderStatus.processing,
      VendorOrderStatus.shipped,
      VendorOrderStatus.completed,
    ];
    final currentIndex = steps.indexOf(_currentStatus);
    final isCancelled = _currentStatus == VendorOrderStatus.cancelled;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kCardBorder),
      ),
      child: isCancelled
          ? Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE85C4B).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.cancel_rounded,
                    color: Color(0xFFE85C4B),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Order Cancelled',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFE85C4B),
                  ),
                ),
              ],
            )
          : Row(
              children: steps.asMap().entries.map((e) {
                final isDone = e.key <= currentIndex;
                final isActive = e.key == currentIndex;
                final isLast = e.key == steps.length - 1;
                return Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: isDone ? kEmerald : kPillBg,
                                shape: BoxShape.circle,
                                border: isActive
                                    ? Border.all(color: kEmerald, width: 2)
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: isDone
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              e.value.statusLabel,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: isActive
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: isDone ? kEmerald : kEyebrow,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isLast)
                        Expanded(
                          child: Container(
                            height: 2,
                            margin: const EdgeInsets.only(bottom: 18),
                            color: e.key < currentIndex
                                ? kEmerald
                                : kCardBorder,
                          ),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _buildSection({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: kEyebrow,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    const months = [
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
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$m';
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: kPillBg,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: kMuted),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  color: kEyebrow,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: kInk,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  final VendorOrderItem item;
  const _ItemRow({required this.item});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: kPillBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: kCardBorder),
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.inventory_2_outlined,
            size: 22,
            color: kEyebrow,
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
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: kInk,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                'Qty: ${item.qty}',
                style: const TextStyle(fontSize: 11, color: kMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatInr(item.price * item.qty),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: kInk,
          ),
        ),
      ],
    );
  }
}

class _BillRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  const _BillRow({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: kInk,
          )
        : const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: kMuted,
          );
    return Row(
      children: [
        Text(label, style: style),
        const Spacer(),
        Text(value, style: style),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final VendorOrderStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _color();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        status.statusLabel,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Color _color() {
    switch (status) {
      case VendorOrderStatus.pending:
        return const Color(0xFFF59E0B);
      case VendorOrderStatus.processing:
        return const Color(0xFF6366F1);
      case VendorOrderStatus.shipped:
        return const Color(0xFF0EA5E9);
      case VendorOrderStatus.completed:
        return kEmerald;
      case VendorOrderStatus.cancelled:
        return const Color(0xFFE85C4B);
    }
  }
}
