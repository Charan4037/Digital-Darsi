import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted;
import '../models/admin_models.dart';
import 'admin_banners_screen.dart';
import 'admin_categories_screen.dart';
import 'admin_customers_screen.dart';
import 'admin_order_detail_screen.dart';
import 'admin_transactions_screen.dart';
import 'admin_vendor_detail_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  final void Function(int tabIndex)? onSwitchTab;
  const AdminDashboardScreen({super.key, this.onSwitchTab});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _api = AdminApiService();
  AdminDashboardData? _data;
  bool _loading = true;
  String? _error;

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
      final data = await _api.getDashboard();
      if (!mounted) return;
      setState(() {
        _data = data;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
            : _error != null
                ? _ErrorState(message: _error!, onRetry: _load)
                : _buildContent(_data!),
      ),
    );
  }

  Widget _buildContent(AdminDashboardData data) {
    return RefreshIndicator(
      color: kAdminPrimary,
      onRefresh: _load,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        slivers: [
          _buildAppBar(),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                const SizedBox(height: 16),
                _buildAdminCard(data.stats),
                const SizedBox(height: 20),
                _buildSectionLabel('Platform Overview'),
                const SizedBox(height: 12),
                _buildStatsGrid(data.stats),
                const SizedBox(height: 20),
                _buildSectionLabel('Quick Actions'),
                const SizedBox(height: 12),
                _buildQuickActions(context),
                const SizedBox(height: 20),
                _buildSectionLabel('Recent Vendors'),
                const SizedBox(height: 12),
                _buildRecentVendors(context, data.recentVendors),
                const SizedBox(height: 20),
                _buildSectionLabel('Recent Orders'),
                const SizedBox(height: 12),
                _buildRecentOrders(context, data.recentOrders),
                const SizedBox(height: 32),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  SliverAppBar _buildAppBar() {
    return SliverAppBar(
      backgroundColor: kPageBg,
      elevation: 0,
      pinned: true,
      automaticallyImplyLeading: false,
      title: const Text(
        'Admin Panel',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk),
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 16),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: kAdminPrimary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: kAdminPrimary, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              const Text(
                'Super Admin',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kAdminPrimary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAdminCard(AdminStats stats) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4338CA), Color(0xFF6366F1)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: kAdminPrimary.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.admin_panel_settings_rounded, size: 28, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Digital Darsi Admin',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.people_rounded, size: 13, color: Colors.white70),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${stats.activeVendors}/${stats.totalVendors} vendors active  ·  ${stats.totalCustomers} customers',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white70),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Text(
      label,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk),
    );
  }

  Widget _buildStatsGrid(AdminStats stats) {
    final tiles = [
      _StatData(icon: Icons.storefront_rounded, label: 'Vendors', value: '${stats.totalVendors}', sub: '${stats.activeVendors} active', color: kAdminPrimary),
      _StatData(icon: Icons.receipt_long_rounded, label: 'Orders', value: '${stats.totalOrders}', sub: '${stats.pendingOrders} pending', color: const Color(0xFFF59E0B)),
      _StatData(icon: Icons.account_balance_wallet_rounded, label: 'This Month', value: '₹${_fmt(stats.monthRevenue)}', sub: 'Revenue', color: const Color(0xFF10B981)),
      _StatData(icon: Icons.bar_chart_rounded, label: 'Total Revenue', value: '₹${_fmt(stats.totalRevenue)}', sub: 'All time', color: const Color(0xFFE85C4B)),
    ];

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _StatCard(data: tiles[0])),
              const SizedBox(width: 12),
              Expanded(child: _StatCard(data: tiles[1])),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _StatCard(data: tiles[2])),
              const SizedBox(width: 12),
              Expanded(child: _StatCard(data: tiles[3])),
            ],
          ),
        ),
      ],
    );
  }

  String _fmt(double amount) {
    if (amount >= 100000) return '${(amount / 100000).toStringAsFixed(1)}L';
    if (amount >= 1000) return '${(amount / 1000).toStringAsFixed(1)}K';
    return amount.toStringAsFixed(0);
  }

  Widget _buildQuickActions(BuildContext context) {
    final actions = [
      _ActionData(icon: Icons.storefront_rounded, label: 'Vendors', color: kAdminPrimary, onTap: () => widget.onSwitchTab?.call(1)),
      _ActionData(icon: Icons.category_rounded, label: 'Categories', color: const Color(0xFF10B981), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminCategoriesScreen()))),
      _ActionData(icon: Icons.people_rounded, label: 'Customers', color: const Color(0xFFF59E0B), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminCustomersScreen()))),
      _ActionData(icon: Icons.account_balance_rounded, label: 'Transactions', color: const Color(0xFFE85C4B), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminTransactionsScreen()))),
      _ActionData(icon: Icons.view_carousel_rounded, label: 'Banners', color: const Color(0xFF6366F1), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminBannersScreen()))),
    ];

    final rows = <Widget>[];
    for (var i = 0; i < actions.length; i += 2) {
      final hasSecond = i + 1 < actions.length;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 10));
      rows.add(Row(
        children: [
          Expanded(child: _QuickActionTile(action: actions[i])),
          const SizedBox(width: 12),
          Expanded(child: hasSecond ? _QuickActionTile(action: actions[i + 1]) : const SizedBox.shrink()),
        ],
      ));
    }

    return Column(children: rows);
  }

  Widget _buildRecentVendors(BuildContext context, List<AdminRecentVendor> vendors) {
    if (vendors.isEmpty) {
      return const _InlineEmpty(label: 'No vendors yet');
    }
    return Column(
      children: [
        ...vendors.map((v) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(builder: (_) => AdminVendorDetailScreen(vendorId: v.id)),
                ),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kCardBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: kAdminPrimary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.storefront_rounded, size: 20, color: kAdminPrimary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(v.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
                            const SizedBox(height: 2),
                            Text('${v.products} products · ${v.orders} orders · ₹${_fmt(v.revenue)}', style: const TextStyle(fontSize: 11, color: kMuted)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: v.active ? const Color(0xFF10B981).withValues(alpha: 0.1) : const Color(0xFFE85C4B).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          v.active ? 'Active' : 'Inactive',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: v.active ? const Color(0xFF10B981) : const Color(0xFFE85C4B)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )),
        TextButton(
          onPressed: () => widget.onSwitchTab?.call(1),
          child: const Text('View All Vendors', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kAdminPrimary)),
        ),
      ],
    );
  }

  Widget _buildRecentOrders(BuildContext context, List<AdminRecentOrder> orders) {
    if (orders.isEmpty) {
      return const _InlineEmpty(label: 'No orders yet');
    }
    return Column(
      children: [
        ...orders.map((o) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(builder: (_) => AdminOrderDetailScreen(orderId: o.id)),
                ),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kCardBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(o.incrementId, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(color: o.status.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                                  child: Text(o.status.label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: o.status.color)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text('${o.customerName}  ·  ${o.vendorName}', style: const TextStyle(fontSize: 11, color: kMuted)),
                          ],
                        ),
                      ),
                      Text('₹${o.grandTotal.toStringAsFixed(0)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: kInk)),
                    ],
                  ),
                ),
              ),
            )),
        TextButton(
          onPressed: () => widget.onSwitchTab?.call(2),
          child: const Text('View All Orders', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kAdminPrimary)),
        ),
      ],
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  final String label;
  const _InlineEmpty({required this.label});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kCardBorder),
        ),
        child: Text(label, style: const TextStyle(fontSize: 13, color: kMuted)),
      );
}

class _StatData {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;
  const _StatData({required this.icon, required this.label, required this.value, required this.sub, required this.color});
}

class _StatCard extends StatelessWidget {
  final _StatData data;
  const _StatCard({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kCardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: data.color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(data.icon, size: 19, color: data.color),
          ),
          const SizedBox(height: 10),
          Text(data.value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
          const SizedBox(height: 2),
          Text(data.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 2),
          Text(data.sub, style: const TextStyle(fontSize: 11, color: kMuted)),
        ],
      ),
    );
  }
}

class _ActionData {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionData({required this.icon, required this.label, required this.color, required this.onTap});
}

class _QuickActionTile extends StatelessWidget {
  final _ActionData action;
  const _QuickActionTile({required this.action});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: action.onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kCardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: action.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(action.icon, size: 18, color: action.color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(action.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: kEyebrow),
          ],
        ),
      ),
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
