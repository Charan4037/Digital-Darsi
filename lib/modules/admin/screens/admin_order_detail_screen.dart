import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';

class AdminOrderDetailScreen extends StatefulWidget {
  final AdminOrder order;
  const AdminOrderDetailScreen({super.key, required this.order});

  @override
  State<AdminOrderDetailScreen> createState() => _AdminOrderDetailScreenState();
}

class _AdminOrderDetailScreenState extends State<AdminOrderDetailScreen> {
  late AdminOrder _order;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
  }

  void _updateStatus(AdminOrderStatus newStatus) async {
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
    if (confirmed == true && mounted) {
      setState(() => _order.status = newStatus);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Status updated to ${newStatus.label}'),
        backgroundColor: kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Text(_order.incrementId, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: _order.status.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
            child: Text(_order.status.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _order.status.color)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatusTimeline(),
            const SizedBox(height: 16),
            _buildSection('Vendor', _buildVendorCard()),
            const SizedBox(height: 14),
            _buildSection('Customer', _buildCustomerCard()),
            const SizedBox(height: 14),
            _buildSection('Order Items', _buildItems()),
            const SizedBox(height: 14),
            _buildSection('Payment Summary', _buildPaymentSummary()),
            const SizedBox(height: 14),
            _buildSection('Delivery Address', _buildAddress()),
            const SizedBox(height: 20),
            if (_order.status != AdminOrderStatus.completed && _order.status != AdminOrderStatus.cancelled)
              _buildUpdateStatusButton(),
            const SizedBox(height: 8),
          ],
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

  Widget _buildStatusTimeline() {
    final steps = [
      AdminOrderStatus.pending,
      AdminOrderStatus.processing,
      AdminOrderStatus.shipped,
      AdminOrderStatus.completed,
    ];
    final cancelled = _order.status == AdminOrderStatus.cancelled;
    final currentIdx = cancelled ? -1 : steps.indexOf(_order.status);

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

  Widget _buildVendorCard() {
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
          Expanded(child: Text(_order.vendorName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk))),
        ],
      ),
    );
  }

  Widget _buildCustomerCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                  Text(_order.customerName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk)),
                  const SizedBox(height: 2),
                  Text(_order.customerPhone, style: const TextStyle(fontSize: 12, color: kMuted)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItems() {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Column(
        children: _order.items.asMap().entries.map((e) {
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

  Widget _buildPaymentSummary() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Column(
        children: [
          _SummaryRow(label: 'Payment Method', value: _order.paymentMethod),
          const SizedBox(height: 8),
          const Divider(height: 1, color: kCardBorder),
          const SizedBox(height: 8),
          _SummaryRow(label: 'Grand Total', value: '₹${_order.grandTotal.toStringAsFixed(0)}', bold: true),
        ],
      ),
    );
  }

  Widget _buildAddress() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_on_rounded, color: kAdminPrimary, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(_order.deliveryAddress, style: const TextStyle(fontSize: 13, color: kInk, height: 1.5))),
        ],
      ),
    );
  }

  Widget _buildUpdateStatusButton() {
    final nextStatus = {
      AdminOrderStatus.pending: AdminOrderStatus.processing,
      AdminOrderStatus.processing: AdminOrderStatus.shipped,
      AdminOrderStatus.shipped: AdminOrderStatus.completed,
    }[_order.status];

    if (nextStatus == null) return const SizedBox.shrink();

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: () => _updateStatus(nextStatus),
        icon: const Icon(Icons.check_circle_rounded),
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
