import 'package:flutter/material.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/vendor_models.dart';
import 'vendor_order_detail_screen.dart';

class VendorOrdersScreen extends StatefulWidget {
  const VendorOrdersScreen({super.key});

  @override
  State<VendorOrdersScreen> createState() => _VendorOrdersScreenState();
}

class _VendorOrdersScreenState extends State<VendorOrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  static const _tabs = ['All', 'Pending', 'Processing', 'Shipped', 'Completed'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<VendorOrder> _filtered(String tab) {
    if (tab == 'All') return kVendorOrders;
    return kVendorOrders.where((o) {
      switch (tab) {
        case 'Pending':    return o.status == VendorOrderStatus.pending;
        case 'Processing': return o.status == VendorOrderStatus.processing;
        case 'Shipped':    return o.status == VendorOrderStatus.shipped;
        case 'Completed':  return o.status == VendorOrderStatus.completed;
        default:           return true;
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text(
          'Orders',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: kEmerald,
            unselectedLabelColor: kMuted,
            indicatorColor: kEmerald,
            indicatorWeight: 2.5,
            labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            tabs: _tabs.map((t) => Tab(text: t)).toList(),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: _tabs.map((tab) {
          final orders = _filtered(tab);
          if (orders.isEmpty) {
            return _EmptyOrders(label: tab.toLowerCase());
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            itemCount: orders.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (ctx, i) => _OrderCard(
              order: orders[i],
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(
                  builder: (_) => VendorOrderDetailScreen(order: orders[i]),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final VendorOrder order;
  final VoidCallback onTap;
  const _OrderCard({required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kCardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  order.incrementId,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
                const Spacer(),
                _StatusBadge(status: order.status),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: kCardBorder),
            const SizedBox(height: 10),
            _Row(icon: Icons.person_outline_rounded, text: order.customerName),
            const SizedBox(height: 6),
            _Row(icon: Icons.location_on_outlined, text: order.deliveryAddress, maxLines: 1),
            const SizedBox(height: 6),
            _Row(icon: Icons.calendar_today_outlined, text: _formatDate(order.placedAt)),
            const SizedBox(height: 12),
            Row(
              children: [
                _PillInfo(label: '${order.itemsCount} items', icon: Icons.shopping_bag_outlined),
                const SizedBox(width: 8),
                _PillInfo(label: order.paymentMethod, icon: Icons.payment_rounded),
                const Spacer(),
                Text(
                  formatInr(order.grandTotal),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: kInk,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$m';
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String text;
  final int maxLines;
  const _Row({required this.icon, required this.text, this.maxLines = 2});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: kEyebrow),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: kMuted, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

class _PillInfo extends StatelessWidget {
  final String label;
  final IconData icon;
  const _PillInfo({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: kPillBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: kMuted),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted)),
        ],
      ),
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
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  Color _color() {
    switch (status) {
      case VendorOrderStatus.pending: return const Color(0xFFF59E0B);
      case VendorOrderStatus.processing: return const Color(0xFF6366F1);
      case VendorOrderStatus.shipped: return const Color(0xFF0EA5E9);
      case VendorOrderStatus.completed: return kEmerald;
      case VendorOrderStatus.cancelled: return const Color(0xFFE85C4B);
    }
  }
}

class _EmptyOrders extends StatelessWidget {
  final String label;
  const _EmptyOrders({required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long_rounded, size: 64, color: kEyebrow.withValues(alpha: 0.4)),
          const SizedBox(height: 16),
          Text(
            'No $label orders',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kMuted),
          ),
          const SizedBox(height: 6),
          Text(
            'Orders will appear here once placed.',
            style: TextStyle(fontSize: 13, color: kEyebrow),
          ),
        ],
      ),
    );
  }
}
