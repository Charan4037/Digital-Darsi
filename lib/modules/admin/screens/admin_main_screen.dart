import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart' show kCardBorder, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_stats_refresh_signal.dart';
import 'admin_dashboard_screen.dart';
import 'admin_vendors_screen.dart';
import 'admin_orders_screen.dart';
import 'admin_products_screen.dart';

class AdminMainScreen extends StatefulWidget {
  final int initialIndex;
  const AdminMainScreen({super.key, this.initialIndex = 0});

  @override
  State<AdminMainScreen> createState() => _AdminMainScreenState();
}

class _AdminMainScreenState extends State<AdminMainScreen> {
  late int _currentIndex;
  final _dashboardKey = GlobalKey<AdminDashboardScreenState>();

  static const _dashboardTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  void _switchTab(int index) {
    setState(() => _currentIndex = index);
    // The Dashboard tab sits in an IndexedStack below — it's never disposed
    // or re-initState'd on tab switch, so this is the one place that can
    // notice "a mutation happened elsewhere, the stats might be stale" and
    // tell it to refresh. See AdminStatsRefreshSignal.
    if (index == _dashboardTabIndex && AdminStatsRefreshSignal.consumeDirty()) {
      _dashboardKey.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Only the Dashboard tab is allowed to pop back to Profile; on any
      // other tab, back should return to Dashboard first.
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_currentIndex != 0) {
          _switchTab(0);
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: [
            AdminDashboardScreen(key: _dashboardKey, onSwitchTab: _switchTab),
            const AdminVendorsScreen(),
            const AdminOrdersScreen(),
            const AdminProductsScreen(),
          ],
        ),
        bottomNavigationBar: _AdminBottomNav(
          currentIndex: _currentIndex,
          onTap: _switchTab,
        ),
      ),
    );
  }
}

class _AdminBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  const _AdminBottomNav({required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const items = [
      _NavItem(icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard_rounded, label: 'Dashboard'),
      _NavItem(icon: Icons.storefront_outlined, activeIcon: Icons.storefront_rounded, label: 'Vendors'),
      _NavItem(icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long_rounded, label: 'Orders'),
      _NavItem(icon: Icons.inventory_2_outlined, activeIcon: Icons.inventory_2_rounded, label: 'Products'),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: kCardBorder, width: 0.8)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: items.asMap().entries.map((e) {
              final index = e.key;
              final item = e.value;
              final isActive = index == currentIndex;
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(index),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isActive ? item.activeIcon : item.icon,
                        size: 22,
                        color: isActive ? kAdminPrimary : kEyebrow,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: isActive ? FontWeight.w800 : FontWeight.w500,
                          color: isActive ? kAdminPrimary : kEyebrow,
                        ),
                      ),
                      const SizedBox(height: 2),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: isActive ? 18 : 0,
                        height: 3,
                        decoration: BoxDecoration(
                          color: kAdminPrimary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem({required this.icon, required this.activeIcon, required this.label});
}
