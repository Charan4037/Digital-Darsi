import 'package:flutter/material.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted;
import '../models/vendor_models.dart';
import 'vendor_order_detail_screen.dart';
import 'vendor_transactions_screen.dart';

class VendorDashboardScreen extends StatelessWidget {
  /// Called by quick-action tiles to switch the parent shell's tab.
  /// Index: 0=Dashboard, 1=Orders, 2=Categories, 3=Products
  final void Function(int tabIndex)? onSwitchTab;
  const VendorDashboardScreen({super.key, this.onSwitchTab});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            _buildAppBar(context),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  const SizedBox(height: 16),
                  _buildStoreCard(),
                  const SizedBox(height: 20),
                  _buildSectionLabel('Overview'),
                  const SizedBox(height: 12),
                  _buildStatsGrid(),
                  const SizedBox(height: 20),
                  _buildSectionLabel('Quick Actions'),
                  const SizedBox(height: 12),
                  _buildQuickActions(context),
                  const SizedBox(height: 20),
                  _buildSectionLabel('Recent Orders'),
                  const SizedBox(height: 12),
                  _buildRecentOrders(context),
                  const SizedBox(height: 32),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  SliverAppBar _buildAppBar(BuildContext context) {
    return SliverAppBar(
      backgroundColor: kPageBg,
      elevation: 0,
      pinned: true,
      automaticallyImplyLeading: false,
      title: const Text(
        'Vendor Dashboard',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk),
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 16),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: kEmerald.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: kEmerald, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              const Text(
                'Active',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kEmerald),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStoreCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF059669), Color(0xFF10B981)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: kEmerald.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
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
            child: const Text('🛒', style: TextStyle(fontSize: 26)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DarsiOnlineStore',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.star_rounded, size: 13, color: Colors.amber),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${kVendorStats.avgRating} · ${kVendorStats.totalReviews} reviews',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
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

  Widget _buildStatsGrid() {
    final stats = [
      _StatData(
        icon: Icons.inventory_2_rounded,
        label: 'Products',
        value: '${kVendorStats.totalProducts}',
        sub: '${kVendorStats.activeProducts} active',
        color: const Color(0xFF6366F1),
      ),
      _StatData(
        icon: Icons.receipt_long_rounded,
        label: 'Orders',
        value: '${kVendorStats.totalOrders}',
        sub: '${kVendorStats.pendingOrders} pending',
        color: const Color(0xFFF59E0B),
      ),
      _StatData(
        icon: Icons.account_balance_wallet_rounded,
        label: 'This Month',
        value: '₹${_formatAmount(kVendorStats.monthRevenue)}',
        sub: 'Revenue',
        color: kEmerald,
      ),
      _StatData(
        icon: Icons.bar_chart_rounded,
        label: 'Total Revenue',
        value: '₹${_formatAmount(kVendorStats.totalRevenue)}',
        sub: 'All time',
        color: const Color(0xFFE85C4B),
      ),
    ];

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _StatCard(data: stats[0])),
              const SizedBox(width: 12),
              Expanded(child: _StatCard(data: stats[1])),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _StatCard(data: stats[2])),
              const SizedBox(width: 12),
              Expanded(child: _StatCard(data: stats[3])),
            ],
          ),
        ),
      ],
    );
  }

  String _formatAmount(double amount) {
    if (amount >= 100000) return '${(amount / 100000).toStringAsFixed(1)}L';
    if (amount >= 1000) return '${(amount / 1000).toStringAsFixed(1)}K';
    return amount.toStringAsFixed(0);
  }

  Widget _buildQuickActions(BuildContext context) {
    final actions = [
      _QuickAction(
        icon: Icons.add_box_rounded,
        label: 'Products',
        color: const Color(0xFF6366F1),
        // Switch to Products tab
        onTap: () => onSwitchTab?.call(3),
      ),
      _QuickAction(
        icon: Icons.category_rounded,
        label: 'Categories',
        color: const Color(0xFFF59E0B),
        // Switch to Categories tab
        onTap: () => onSwitchTab?.call(2),
      ),
      _QuickAction(
        icon: Icons.receipt_rounded,
        label: 'All Orders',
        color: kEmerald,
        // Switch to Orders tab
        onTap: () => onSwitchTab?.call(1),
      ),
      _QuickAction(
        icon: Icons.account_balance_rounded,
        label: 'Transactions',
        color: const Color(0xFFE85C4B),
        // Transactions is not a tab — push over the shell
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(builder: (_) => const VendorTransactionsScreen()),
        ),
      ),
    ];

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _QuickActionTile(action: actions[0])),
            const SizedBox(width: 12),
            Expanded(child: _QuickActionTile(action: actions[1])),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _QuickActionTile(action: actions[2])),
            const SizedBox(width: 12),
            Expanded(child: _QuickActionTile(action: actions[3])),
          ],
        ),
      ],
    );
  }

  Widget _buildRecentOrders(BuildContext context) {
    final recent = kVendorOrders.take(4).toList();
    return Column(
      children: [
        ...recent.map(
          (o) => _RecentOrderTile(
            order: o,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(builder: (_) => VendorOrderDetailScreen(order: o)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            // Switch to Orders tab
            onPressed: () => onSwitchTab?.call(1),
            style: OutlinedButton.styleFrom(
              foregroundColor: kEmerald,
              side: const BorderSide(color: kEmerald),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: const Text(
              'View All Orders',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Data holder ───────────────────────────────────────────────────────────────

class _StatData {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;
  const _StatData({required this.icon, required this.label, required this.value, required this.sub, required this.color});
}

// ── Stat card ─────────────────────────────────────────────────────────────────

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
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: data.color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(data.icon, size: 17, color: data.color),
          ),
          const SizedBox(height: 10),
          Text(data.value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: kInk), overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(data.label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted), overflow: TextOverflow.ellipsis),
          Text(data.sub, style: const TextStyle(fontSize: 10, color: kEyebrow, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

// ── Quick action tile ─────────────────────────────────────────────────────────

class _QuickAction {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _QuickAction({required this.icon, required this.label, required this.color, required this.onTap});
}

class _QuickActionTile extends StatelessWidget {
  final _QuickAction action;
  const _QuickActionTile({required this.action});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: action.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kCardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: action.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(action.icon, size: 20, color: action.color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                action.label,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: kEyebrow),
          ],
        ),
      ),
    );
  }
}

// ── Recent order tile ─────────────────────────────────────────────────────────

class _RecentOrderTile extends StatelessWidget {
  final VendorOrder order;
  final VoidCallback onTap;
  const _RecentOrderTile({required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kCardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _statusColor(order.status).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(_statusIcon(order.status), size: 20, color: _statusColor(order.status)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          order.incrementId,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatInr(order.grandTotal),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: kInk),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          order.customerName,
                          style: const TextStyle(fontSize: 12, color: kMuted, fontWeight: FontWeight.w500),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusBadge(status: order.status),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(VendorOrderStatus s) {
    switch (s) {
      case VendorOrderStatus.pending:    return const Color(0xFFF59E0B);
      case VendorOrderStatus.processing: return const Color(0xFF6366F1);
      case VendorOrderStatus.shipped:    return const Color(0xFF0EA5E9);
      case VendorOrderStatus.completed:  return kEmerald;
      case VendorOrderStatus.cancelled:  return const Color(0xFFE85C4B);
    }
  }

  IconData _statusIcon(VendorOrderStatus s) {
    switch (s) {
      case VendorOrderStatus.pending:    return Icons.hourglass_empty_rounded;
      case VendorOrderStatus.processing: return Icons.sync_rounded;
      case VendorOrderStatus.shipped:    return Icons.local_shipping_rounded;
      case VendorOrderStatus.completed:  return Icons.check_circle_rounded;
      case VendorOrderStatus.cancelled:  return Icons.cancel_rounded;
    }
  }
}

class _StatusBadge extends StatelessWidget {
  final VendorOrderStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _color();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status.statusLabel,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  Color _color() {
    switch (status) {
      case VendorOrderStatus.pending:    return const Color(0xFFF59E0B);
      case VendorOrderStatus.processing: return const Color(0xFF6366F1);
      case VendorOrderStatus.shipped:    return const Color(0xFF0EA5E9);
      case VendorOrderStatus.completed:  return kEmerald;
      case VendorOrderStatus.cancelled:  return const Color(0xFFE85C4B);
    }
  }
}
