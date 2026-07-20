import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/vendor_models.dart';
import 'vendor_add_edit_category_screen.dart';
import 'vendor_add_edit_product_screen.dart';
import 'vendor_categories_screen.dart';
import 'vendor_dashboard_screen.dart';
import 'vendor_order_detail_screen.dart';
import 'vendor_orders_screen.dart';
import 'vendor_products_screen.dart';
import 'vendor_transactions_screen.dart';

/// Developer preview page — tap any screen to open it with mock data.
/// Wire this up temporarily in main.dart as the home or push it from
/// any screen for testing. Remove before production.
class VendorPreviewScreen extends StatelessWidget {
  const VendorPreviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vendor Screens Preview',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: kInk),
            ),
            Text(
              'Tap any screen to preview with mock data',
              style: TextStyle(fontSize: 11, color: kEyebrow, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          // ── Mock Data Summary ────────────────────────────────────────────
          _MockDataSummaryCard(),
          const SizedBox(height: 20),

          // ── Screens ─────────────────────────────────────────────────────
          _SectionHeader(title: 'Main Screens'),
          const SizedBox(height: 10),

          _PreviewTile(
            icon: Icons.dashboard_rounded,
            color: const Color(0xFF059669),
            title: 'Vendor Dashboard',
            subtitle: 'Stats overview, quick actions, recent orders',
            onTap: () => _push(context, const VendorDashboardScreen()),
          ),
          _PreviewTile(
            icon: Icons.receipt_long_rounded,
            color: const Color(0xFFF59E0B),
            title: 'Orders',
            subtitle: '${kVendorOrders.length} orders · All / Pending / Processing / Shipped / Completed tabs',
            onTap: () => _push(context, const VendorOrdersScreen()),
          ),
          _PreviewTile(
            icon: Icons.account_balance_wallet_rounded,
            color: const Color(0xFF6366F1),
            title: 'Transactions',
            subtitle: '${kVendorTransactions.length} transactions · Earnings summary + history',
            onTap: () => _push(context, const VendorTransactionsScreen()),
          ),
          _PreviewTile(
            icon: Icons.inventory_2_rounded,
            color: const Color(0xFF0EA5E9),
            title: 'Products',
            subtitle: '${kVendorProducts.length} products · Search, filter, edit, delete',
            onTap: () => _push(context, const VendorProductsScreen()),
          ),
          _PreviewTile(
            icon: Icons.category_rounded,
            color: const Color(0xFFE85C4B),
            title: 'Categories',
            subtitle: '${kVendorCategories.length} categories · Toggle active, edit, delete',
            onTap: () => _push(context, const VendorCategoriesScreen()),
          ),

          const SizedBox(height: 20),
          _SectionHeader(title: 'Detail / Form Screens'),
          const SizedBox(height: 10),

          _PreviewTile(
            icon: Icons.receipt_rounded,
            color: const Color(0xFFF59E0B),
            title: 'Order Detail',
            subtitle: 'Status timeline · Items · Advance / Cancel order',
            badge: kVendorOrders.first.incrementId,
            onTap: () => _push(context, VendorOrderDetailScreen(order: kVendorOrders.first)),
          ),
          _PreviewTile(
            icon: Icons.receipt_rounded,
            color: kEmerald,
            title: 'Order Detail — Completed',
            subtitle: 'Completed order with full item breakdown',
            badge: kVendorOrders[3].incrementId,
            onTap: () => _push(context, VendorOrderDetailScreen(order: kVendorOrders[3])),
          ),
          _PreviewTile(
            icon: Icons.add_box_rounded,
            color: const Color(0xFF6366F1),
            title: 'Add Product Form',
            subtitle: 'Empty form — name, SKU, price, category, stock',
            onTap: () => _push(context, const VendorAddEditProductScreen()),
          ),
          _PreviewTile(
            icon: Icons.edit_rounded,
            color: const Color(0xFF0EA5E9),
            title: 'Edit Product Form',
            subtitle: 'Pre-filled with "${kVendorProducts.first.name}"',
            onTap: () => _push(context, VendorAddEditProductScreen(product: kVendorProducts.first)),
          ),
          _PreviewTile(
            icon: Icons.add_circle_rounded,
            color: const Color(0xFFE85C4B),
            title: 'Add Category Form',
            subtitle: 'Empty form — name, slug (auto-generated), active toggle',
            onTap: () => _push(context, const VendorAddEditCategoryScreen()),
          ),
          _PreviewTile(
            icon: Icons.edit_note_rounded,
            color: const Color(0xFF059669),
            title: 'Edit Category Form',
            subtitle: 'Pre-filled with "${kVendorCategories.first.name}"',
            onTap: () => _push(context, VendorAddEditCategoryScreen(category: kVendorCategories.first)),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}

class _MockDataSummaryCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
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
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: kEmerald.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.data_object_rounded, size: 16, color: kEmerald),
              ),
              const SizedBox(width: 10),
              const Text(
                'Mock Data Loaded',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: kEmerald.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('Static', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kEmerald)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: kCardBorder),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _DataChip(icon: Icons.inventory_2_rounded, label: '${kVendorProducts.length} Products', color: const Color(0xFF0EA5E9)),
              _DataChip(icon: Icons.receipt_long_rounded, label: '${kVendorOrders.length} Orders', color: const Color(0xFFF59E0B)),
              _DataChip(icon: Icons.account_balance_wallet_rounded, label: '${kVendorTransactions.length} Transactions', color: const Color(0xFF6366F1)),
              _DataChip(icon: Icons.category_rounded, label: '${kVendorCategories.length} Categories', color: const Color(0xFFE85C4B)),
              _DataChip(icon: Icons.bar_chart_rounded, label: '₹${(kVendorStats.totalRevenue / 1000).toStringAsFixed(0)}K Revenue', color: kEmerald),
            ],
          ),
        ],
      ),
    );
  }
}

class _DataChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _DataChip({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kEyebrow, letterSpacing: 0.8),
    );
  }
}

class _PreviewTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String? badge;
  final VoidCallback onTap;

  const _PreviewTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.badge,
    required this.onTap,
  });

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
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: kPillBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: kCardBorder),
                          ),
                          child: Text(badge!, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kMuted)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: kMuted, fontWeight: FontWeight.w500),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: kEyebrow),
          ],
        ),
      ),
    );
  }
}
