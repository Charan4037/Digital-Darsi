import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';
import 'admin_order_detail_screen.dart';

class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late List<AdminOrder> _orders;
  String _search = '';

  final _tabs = ['All', 'Pending', 'Processing', 'Shipped', 'Completed'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _orders = List.from(kAdminOrders);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<AdminOrder> _filteredFor(String tab) {
    var list = _orders;
    if (_search.isNotEmpty) {
      list = list.where((o) =>
          o.incrementId.toLowerCase().contains(_search.toLowerCase()) ||
          o.customerName.toLowerCase().contains(_search.toLowerCase()) ||
          o.vendorName.toLowerCase().contains(_search.toLowerCase())).toList();
    }
    if (tab == 'All') return list;
    final statusMap = {
      'Pending': AdminOrderStatus.pending,
      'Processing': AdminOrderStatus.processing,
      'Shipped': AdminOrderStatus.shipped,
      'Completed': AdminOrderStatus.completed,
    };
    return list.where((o) => o.status == statusMap[tab]).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text('All Orders', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(96),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kCardBorder)),
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    style: const TextStyle(fontSize: 14, color: kInk),
                    decoration: const InputDecoration(
                      hintText: 'Search order, customer, vendor…',
                      hintStyle: TextStyle(fontSize: 13, color: kEyebrow),
                      prefixIcon: Icon(Icons.search_rounded, color: kEyebrow, size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),
              TabBar(
                controller: _tabController,
                isScrollable: true,
                labelColor: kAdminPrimary,
                unselectedLabelColor: kEyebrow,
                labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                indicatorColor: kAdminPrimary,
                indicatorWeight: 3,
                tabs: _tabs.map((t) => Tab(text: t)).toList(),
              ),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: _tabs.map((tab) {
          final orders = _filteredFor(tab);
          if (orders.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.receipt_long_rounded, size: 56, color: kEyebrow.withValues(alpha: 0.4)),
                  const SizedBox(height: 12),
                  Text(
                    _search.isNotEmpty ? 'No orders found' : 'No ${tab == 'All' ? '' : tab.toLowerCase()} orders',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kMuted),
                  ),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            itemCount: orders.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (ctx, i) => _OrderCard(
              order: orders[i],
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(builder: (_) => AdminOrderDetailScreen(order: orders[i])),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final AdminOrder order;
  final VoidCallback onTap;
  const _OrderCard({required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kCardBorder)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(order.incrementId, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: kInk)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: order.status.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                  child: Text(order.status.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: order.status.color)),
                ),
                const Spacer(),
                Text('₹${order.grandTotal.toStringAsFixed(0)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.person_rounded, size: 13, color: kEyebrow),
                const SizedBox(width: 4),
                Expanded(child: Text(order.customerName, style: const TextStyle(fontSize: 12, color: kMuted))),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.storefront_rounded, size: 13, color: kEyebrow),
                const SizedBox(width: 4),
                Expanded(child: Text(order.vendorName, style: const TextStyle(fontSize: 12, color: kMuted))),
                const Icon(Icons.chevron_right_rounded, size: 18, color: kEyebrow),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _Pill(label: '${order.itemsCount} items'),
                const SizedBox(width: 6),
                _Pill(label: order.paymentMethod),
                const SizedBox(width: 6),
                _Pill(label: '${order.placedAt.day}/${order.placedAt.month}/${order.placedAt.year}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  const _Pill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted)),
    );
  }
}
