import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';

class AdminOrderDetailScreen extends StatefulWidget {
  final int orderId;
  const AdminOrderDetailScreen({super.key, required this.orderId});

  @override
  State<AdminOrderDetailScreen> createState() => _AdminOrderDetailScreenState();
}

class _AdminOrderDetailScreenState extends State<AdminOrderDetailScreen> {
  final _api = AdminApiService();
  AdminOrder? _order;
  bool _loading = true;
  String? _error;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final order = await _api.getOrder(widget.orderId);
      if (!mounted) return;
      setState(() {
        _order = order;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _updateStatus(AdminOrderStatus newStatus) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Update Status', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Change order status to "${newStatus.label}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kAdminPrimary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _updating = true);
    try {
      await _api.updateOrderStatus(widget.orderId, newStatus.apiValue);
      if (!mounted) return;
      setState(() {
        _order!.status = newStatus;
        _updating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Status updated to ${newStatus.label}'),
        backgroundColor: kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _updating = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: const Color(0xFFE85C4B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Text(order?.incrementId ?? 'Order', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: kInk)),
        actions: order == null
            ? null
            : [
                Container(
                  margin: const EdgeInsets.only(right: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: order.status.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                  child: Text(order.status.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: order.status.color)),
                ),
              ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _error != null
              ? _ErrorState(message: _error!, onRetry: _load)
              : order == null
                  ? const SizedBox.shrink()
                  : RefreshIndicator(
                      color: kAdminPrimary,
                      onRefresh: _load,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildStatusTimeline(order),
                            const SizedBox(height: 16),
                            _buildSection('Vendor', _buildVendorCard(order)),
                            const SizedBox(height: 14),
                            _buildSection('Customer', _buildCustomerCard(order)),
                            const SizedBox(height: 14),
                            _buildSection('Order Items', _buildItems(order)),
                            const SizedBox(height: 14),
                            _buildSection('Payment Summary', _buildPaymentSummary(order)),
                            const SizedBox(height: 14),
                            _buildSection('Delivery Address', _buildAddress(order)),
                            const SizedBox(height: 20),
                            if (order.status != AdminOrderStatus.completed && order.status != AdminOrderStatus.cancelled)
                              _buildUpdateStatusButton(order),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
    );
  }

  Widget _buildSection(String title, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: kEyebrow)),
        const SizedBox(height: 8),
        child,
      ],
    );
  }

  Widget _buildStatusTimeline(AdminOrder order) {
    final steps = [
      AdminOrderStatus.pending,
      AdminOrderStatus.processing,
      AdminOrderStatus.shipped,
      AdminOrderStatus.completed,
    ];
    final cancelled = order.status == AdminOrderStatus.cancelled;
    final currentIdx = cancelled ? -1 : steps.indexOf(order.status);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kCardBorder)),
      child: cancelled
          ? Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: const Color(0xFFE85C4B).withValues(alpha: 0.1), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const Icon(Icons.cancel_rounded, color: Color(0xFFE85C4B), size: 20),
                ),
                const SizedBox(width: 12),
                const Text('Order Cancelled', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFFE85C4B))),
              ],
            )
          : Row(
              children: steps.asMap().entries.map((e) {
                final idx = e.key;
                final step = e.value;
                final done = idx <= currentIdx;
                return Expanded(
                  child: Row(
                    children: [
                      Column(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: done ? kAdminPrimary : kPillBg,
                              shape: BoxShape.circle,
                              border: Border.all(color: done ? kAdminPrimary : kCardBorder),
                            ),
                            alignment: Alignment.center,
                            child: done
                                ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                                : Text('${idx + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kEyebrow)),
                          ),
                          const SizedBox(height: 4),
                          Text(step.label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: done ? kAdminPrimary : kEyebrow), textAlign: TextAlign.center),
                        ],
                      ),
                      if (idx < steps.length - 1)
                        Expanded(
                          child: Container(
                            height: 2,
                            margin: const EdgeInsets.only(bottom: 14),
                            color: idx < currentIdx ? kAdminPrimary : kCardBorder,
                          ),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _buildVendorCard(AdminOrder order) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: kAdminPrimary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: const Icon(Icons.storefront_rounded, size: 20, color: kAdminPrimary),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(order.vendorName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk))),
        ],
      ),
    );
  }

  Widget _buildCustomerCard(AdminOrder order) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: const Color(0xFFF59E0B).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: const Icon(Icons.person_rounded, size: 20, color: Color(0xFFF59E0B)),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(order.customerName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk)),
              const SizedBox(height: 2),
              Text(order.customerPhone, style: const TextStyle(fontSize: 12, color: kMuted)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItems(AdminOrder order) {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Column(
        children: order.items.asMap().entries.map((e) {
          final i = e.key;
          final item = e.value;
          return Column(
            children: [
              if (i > 0) const Divider(height: 1, color: kCardBorder),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(color: kAdminPrimary, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(item.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk))),
                    Text('x${item.qty}', style: const TextStyle(fontSize: 12, color: kEyebrow)),
                    const SizedBox(width: 12),
                    Text('₹${(item.price * item.qty).toStringAsFixed(0)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
                  ],
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildPaymentSummary(AdminOrder order) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Column(
        children: [
          _SummaryRow(label: 'Payment Method', value: order.paymentMethod),
          const SizedBox(height: 8),
          const Divider(height: 1, color: kCardBorder),
          const SizedBox(height: 8),
          _SummaryRow(label: 'Grand Total', value: '₹${order.grandTotal.toStringAsFixed(0)}', bold: true),
        ],
      ),
    );
  }

  Widget _buildAddress(AdminOrder order) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_on_rounded, color: kAdminPrimary, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(order.deliveryAddress, style: const TextStyle(fontSize: 13, color: kInk, height: 1.5))),
        ],
      ),
    );
  }

  Widget _buildUpdateStatusButton(AdminOrder order) {
    final nextStatus = {
      AdminOrderStatus.pending: AdminOrderStatus.processing,
      AdminOrderStatus.processing: AdminOrderStatus.shipped,
      AdminOrderStatus.shipped: AdminOrderStatus.completed,
    }[order.status];

    if (nextStatus == null) return const SizedBox.shrink();

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: _updating ? null : () => _updateStatus(nextStatus),
        icon: _updating
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.check_circle_rounded),
        label: Text('Mark as ${nextStatus.label}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        style: ElevatedButton.styleFrom(
          backgroundColor: kAdminPrimary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 0,
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  const _SummaryRow({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: kMuted, fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        Text(value, style: TextStyle(fontSize: 13, color: kInk, fontWeight: bold ? FontWeight.w900 : FontWeight.w600)),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFE85C4B)),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: kMuted)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(backgroundColor: kAdminPrimary, foregroundColor: Colors.white),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
