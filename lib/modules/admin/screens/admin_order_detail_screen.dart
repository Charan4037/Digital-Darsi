import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kInk, kCardBorder, kEyebrow, kPillBg;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';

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
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Update Status',
      message: 'Change order status to "${newStatus.label}"?',
      confirmLabel: 'Update',
    );
    if (!confirmed || !mounted) return;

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
        backgroundColor: kDanger,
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
      appBar: adminAppBar(
        order?.incrementId ?? 'Order',
        actions: order == null
            ? null
            : [
                Padding(
                  padding: const EdgeInsets.only(right: AdminSpace.lg),
                  child: Center(child: StatusPill(label: order.status.label, color: order.status.color)),
                ),
              ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _error != null
              ? AdminErrorState(message: _error!, onRetry: _load)
              : order == null
                  ? const SizedBox.shrink()
                  : RefreshIndicator(
                      color: kAdminPrimary,
                      onRefresh: _load,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(AdminSpace.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildStatusTimeline(order),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Vendor', _buildVendorCard(order)),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Customer', _buildCustomerCard(order)),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Order Items', _buildItems(order)),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Payment Summary', _buildPaymentSummary(order)),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Delivery Address', _buildAddress(order)),
                            const SizedBox(height: AdminSpace.xl),
                            if (order.status != AdminOrderStatus.completed && order.status != AdminOrderStatus.cancelled)
                              _buildUpdateStatusButton(order),
                            const SizedBox(height: AdminSpace.sm),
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
        AdminSectionLabel(title),
        const SizedBox(height: AdminSpace.sm),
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

    return AdminCard(
      child: cancelled
          ? Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: kDanger.withValues(alpha: 0.1), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const Icon(Icons.cancel_rounded, color: kDanger, size: 20),
                ),
                const SizedBox(width: 12),
                const Text('Order Cancelled', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kDanger)),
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
    return AdminCard(
      padding: const EdgeInsets.all(14),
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
          Expanded(child: Text(order.vendorName, style: AdminText.title)),
        ],
      ),
    );
  }

  Widget _buildCustomerCard(AdminOrder order) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: kWarning.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: const Icon(Icons.person_rounded, size: 20, color: kWarning),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(order.customerName, style: AdminText.title),
              const SizedBox(height: 2),
              Text(order.customerPhone, style: AdminText.subtitle),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItems(AdminOrder order) {
    return AdminCard(
      padding: EdgeInsets.zero,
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
                    Expanded(child: Text(item.name, style: AdminText.body.copyWith(fontWeight: FontWeight.w700))),
                    Text('x${item.qty}', style: AdminText.caption),
                    const SizedBox(width: 12),
                    Text('₹${(item.price * item.qty).toStringAsFixed(0)}', style: AdminText.title),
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
    return AdminCard(
      padding: const EdgeInsets.all(14),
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
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_on_rounded, color: kAdminPrimary, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(order.deliveryAddress, style: AdminText.body)),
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

    return AdminFilledButton(
      label: 'Mark as ${nextStatus.label}',
      icon: Icons.check_circle_rounded,
      loading: _updating,
      onPressed: () => _updateStatus(nextStatus),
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
        Text(label, style: bold ? AdminText.body.copyWith(fontWeight: FontWeight.w700) : AdminText.subtitle),
        Text(value, style: bold ? AdminText.price : AdminText.body.copyWith(color: kInk, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
