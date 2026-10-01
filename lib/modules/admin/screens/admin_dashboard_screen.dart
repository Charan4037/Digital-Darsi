import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart' show kCardBorder, kInk, kEyebrow, kMuted;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import 'admin_banners_screen.dart';
import 'admin_roadblock_screen.dart';
import 'admin_app_update_screen.dart';
import 'admin_areas_screen.dart';
import 'admin_service_areas_screen.dart';
import 'admin_extra_charges_screen.dart';
import 'admin_delivery_types_screen.dart';
import 'admin_payment_settings_screen.dart';
import 'admin_preorder_screen.dart';
import 'admin_min_order_screen.dart';
import 'admin_area_selection_settings_screen.dart';
import 'admin_categories_screen.dart';
import 'admin_customers_screen.dart';
import 'admin_order_detail_screen.dart';
import 'admin_refund_settings_screen.dart';
import 'admin_refunds_screen.dart';
import 'admin_roles_screen.dart';
import 'admin_transactions_screen.dart';
import 'admin_vendor_detail_screen.dart';
import 'admin_product_import_export_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  final void Function(int tabIndex)? onSwitchTab;
  const AdminDashboardScreen({super.key, this.onSwitchTab});

  @override
  State<AdminDashboardScreen> createState() => AdminDashboardScreenState();
}

// Public (not the usual leading-underscore State class) so AdminMainScreen
// can hold a GlobalKey<AdminDashboardScreenState> and call reload() on it
// directly — this tab lives in an IndexedStack (see AdminMainScreen) and is
// never disposed/re-initState'd on tab switch, so nothing else would ever
// tell it to refresh its stats after a mutation made on another tab (e.g.
// adding or toggling a vendor) — see AdminStatsRefreshSignal.
class AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _api = AdminApiService();
  AdminDashboardData? _data;
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: every Quick Actions tile stays hidden until the server
  // confirms this admin can read that feature — an empty map means every
  // `_canRead(...)` lookup below returns false, so nothing shows while the
  // permissions call is in flight or if it errors out.
  Map<String, ({bool canRead, bool canWrite})> _permissions = {};

  bool _canRead(String featureKey) => _permissions[featureKey]?.canRead ?? false;

  // Falls back to "Admin" for the X-Admin-Key bypass path (no customer, so
  // no role) rather than showing something confusing like an empty label.
  String _roleName = 'Admin';

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Public entry point for AdminMainScreen to call via GlobalKey when the
  /// admin switches to this tab and AdminStatsRefreshSignal says something
  /// changed elsewhere.
  Future<void> reload() => _load();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final data = await _api.getDashboard(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accessDenied = e is AdminAccessDeniedException;
        _error = e.toString();
        _loading = false;
      });
    }

    try {
      final permissions = await _api.getMyPermissions();
      if (!mounted) return;
      setState(() => _permissions = permissions);
    } catch (_) {
      // UI convenience only — leave every tile hidden on failure rather than
      // surfacing an error for a non-critical quick-action visibility check.
    }

    try {
      final role = await _api.getMyRole();
      if (!mounted || role == null) return;
      setState(() => _roleName = role.name);
    } catch (_) {
      // Cosmetic label only — keep the "Admin" fallback on failure.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAdminPageBg,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
            : _accessDenied
                ? AdminAccessDeniedState(onRefresh: _load)
                : _error != null
                ? AdminErrorState(message: _error!, onRetry: _load)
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
            padding: const EdgeInsets.symmetric(horizontal: AdminSpace.lg),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                const SizedBox(height: AdminSpace.lg),
                _buildHeaderCard(data.stats),
                const SizedBox(height: AdminSpace.xl),
                const AdminSectionLabel('Platform Overview'),
                const SizedBox(height: AdminSpace.md),
              ]),
            ),
          ),
          SliverToBoxAdapter(child: _buildStatsStrip(data.stats)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AdminSpace.lg),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                const SizedBox(height: AdminSpace.xl),
                const AdminSectionLabel('Quick Actions'),
                const SizedBox(height: AdminSpace.md),
                _buildQuickActions(context),
                const SizedBox(height: AdminSpace.xl),
                AdminSectionLabel('Recent Vendors', trailing: _viewAllButton(() => widget.onSwitchTab?.call(1))),
                const SizedBox(height: AdminSpace.md),
                _buildRecentVendors(context, data.recentVendors),
                const SizedBox(height: AdminSpace.xl),
                AdminSectionLabel('Recent Orders', trailing: _viewAllButton(() => widget.onSwitchTab?.call(2))),
                const SizedBox(height: AdminSpace.md),
                _buildRecentOrders(context, data.recentOrders),
                const SizedBox(height: AdminSpace.xxl),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _viewAllButton(VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: const Text('View all', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kAdminPrimary)),
      );

  SliverAppBar _buildAppBar() {
    return SliverAppBar(
      backgroundColor: kAdminPageBg,
      elevation: 0,
      pinned: true,
      toolbarHeight: 68,
      titleSpacing: AdminSpace.sm,
      automaticallyImplyLeading: false,
      systemOverlayStyle: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      leadingWidth: 44,
      leading: IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
        icon: const Icon(Icons.arrow_back_rounded, color: Colors.black, size: 28),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Admin Panel', style: AdminText.screenTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('Store operations overview', style: AdminText.caption.copyWith(color: kEyebrow), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: AdminSpace.lg),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 6, height: 6, decoration: const BoxDecoration(color: kSuccess, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(_roleName, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: kAdminPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderCard(AdminStats stats) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF4E1F29), Color(0xFF7A2E3D), Color(0xFF9C6B3F)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(color: kAdminPrimary.withValues(alpha: 0.32), blurRadius: 26, offset: const Offset(0, 10)),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: -30,
              top: -46,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), shape: BoxShape.circle),
              ),
            ),
            Positioned(
              right: 26,
              bottom: -54,
              child: Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), shape: BoxShape.circle),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(15)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.admin_panel_settings_rounded, size: 26, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('DarsiOnlineStore', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.2), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text(
                        '${stats.activeVendors}/${stats.totalVendors} vendors active  ·  ${stats.totalCustomers} customers',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white70),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsStrip(AdminStats stats) {
    final tiles = [
      _StatData(icon: Icons.storefront_rounded, label: 'Vendors', value: '${stats.totalVendors}', sub: '${stats.activeVendors} active', color: kAdminPrimary),
      _StatData(icon: Icons.inventory_2_rounded, label: 'Products', value: '${stats.totalProducts}', sub: 'catalog', color: kAdminSecondary),
      _StatData(
        icon: Icons.receipt_long_rounded,
        label: 'Orders',
        value: '${stats.totalOrders}',
        sub: stats.pendingOrders > 0 ? '${stats.pendingOrders} pending' : 'all clear',
        color: const Color(0xFFC1502E),
        subColor: stats.pendingOrders > 0 ? kWarning : null,
      ),
      _StatData(icon: Icons.calendar_month_rounded, label: 'This Month', value: '₹${_fmt(stats.monthRevenue)}', sub: 'revenue', color: kSuccess),
      _StatData(icon: Icons.account_balance_wallet_rounded, label: 'All Time', value: '₹${_fmt(stats.totalRevenue)}', sub: 'revenue', color: const Color(0xFF0F6B3F)),
    ];

    // No fixed height here — the Row sizes itself to whatever its tallest
    // card actually needs, so longer numbers, larger text-scale settings,
    // or a translated label can never overflow a guessed pixel value.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Colors.black, Colors.black, Colors.transparent],
        stops: [0.0, 0.92, 1.0],
      ).createShader(rect),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AdminSpace.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: AdminSpace.md),
              _StatCard(data: tiles[i]),
            ],
          ],
        ),
      ),
    );
  }

  String _fmt(double amount) {
    if (amount >= 100000) return '${(amount / 100000).toStringAsFixed(1)}L';
    if (amount >= 1000) return '${(amount / 1000).toStringAsFixed(1)}K';
    return amount.toStringAsFixed(0);
  }

  Widget _buildQuickActions(BuildContext context) {
    final actions = [
      if (_canRead('vendors'))
        _ActionData(icon: Icons.storefront_rounded, label: 'Vendors', color: kAdminPrimary, onTap: () => widget.onSwitchTab?.call(1)),
      if (_canRead('global_categories'))
        _ActionData(icon: Icons.category_rounded, label: 'Categories', color: kAdminSecondary, onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminCategoriesScreen()))),
      if (_canRead('global_products'))
        _ActionData(icon: Icons.import_export_rounded, label: 'Import/Export Products', color: const Color(0xFF2E8E6A), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminProductImportExportScreen()))),
      if (_canRead('customers'))
        _ActionData(icon: Icons.people_rounded, label: 'Customers', color: const Color(0xFFC68A2E), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminCustomersScreen()))),
      if (_canRead('transactions'))
        _ActionData(icon: Icons.account_balance_rounded, label: 'Transactions', color: kSuccess, onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminTransactionsScreen()))),
      // Own permission key, split off from "orders" — see RbacSeeder and
      // AdminOrderController on the API side.
      if (_canRead('refunds'))
        _ActionData(icon: Icons.reply_rounded, label: 'Refunds', color: kDanger, onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminRefundsScreen()))),
      // Also its own key — lets this store-wide policy be restricted
      // independently of day-to-day refund processing above.
      if (_canRead('refund_window'))
        _ActionData(icon: Icons.event_busy_rounded, label: 'Refund Window', color: const Color(0xFF8E2E5A), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminRefundSettingsScreen()))),
      if (_canRead('banners'))
        _ActionData(icon: Icons.view_carousel_rounded, label: 'Banners', color: const Color(0xFFC1502E), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminBannersScreen()))),
      if (_canRead('roadblocks'))
        _ActionData(icon: Icons.filter_frames_rounded, label: 'Roadblock Popup', color: const Color(0xFF7C3AED), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminRoadblockScreen()))),
      if (_canRead('areas'))
        _ActionData(icon: Icons.map_rounded, label: 'Areas', color: const Color(0xFF2E7DC1), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminAreasScreen()))),
      if (_canRead('service_areas'))
        _ActionData(icon: Icons.location_on_rounded, label: 'Service Areas', color: const Color(0xFF2E7DC1), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminServiceAreasScreen()))),
      if (_canRead('app_update'))
        _ActionData(icon: Icons.system_update_alt_rounded, label: 'App Update', color: const Color(0xFF2E8EC1), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminAppUpdateScreen()))),
      if (_canRead('extra_charges'))
        _ActionData(icon: Icons.receipt_long_rounded, label: 'Extra Charges', color: const Color(0xFF8E5A2E), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminExtraChargesScreen()))),
      if (_canRead('delivery_types'))
        _ActionData(icon: Icons.local_shipping_rounded, label: 'Delivery Charges', color: const Color(0xFF2E8E6A), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminDeliveryTypesScreen()))),
      if (_canRead('payment_settings'))
        _ActionData(icon: Icons.payments_rounded, label: 'Payment Methods', color: const Color(0xFF2E6B8E), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminPaymentSettingsScreen()))),
      if (_canRead('preorder'))
        _ActionData(icon: Icons.event_available_rounded, label: 'Preorder', color: const Color(0xFF7A4FC9), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminPreorderScreen()))),
      if (_canRead('min_order'))
        _ActionData(icon: Icons.shopping_cart_checkout_rounded, label: 'Minimum Order', color: const Color(0xFF2E8E8E), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminMinOrderScreen()))),
      if (_canRead('area_selection_settings'))
        _ActionData(icon: Icons.map_rounded, label: 'Area Selection Screen', color: const Color(0xFF2E7D8E), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminAreaSelectionSettingsScreen()))),
      if (_canRead('roles_admins'))
        _ActionData(icon: Icons.admin_panel_settings_rounded, label: 'Roles & Access', color: const Color(0xFF6B3550), onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AdminRolesScreen()))),
    ];

    return AdminCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 58, color: kCardBorder),
            _QuickActionRow(action: actions[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentVendors(BuildContext context, List<AdminRecentVendor> vendors) {
    if (vendors.isEmpty) return const AdminEmptyState(icon: Icons.storefront_outlined, title: 'No vendors yet');
    return AdminGroupedList(
      children: vendors.map((v) {
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => AdminVendorDetailScreen(vendorId: v.id))),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  AdminInitialsAvatar(name: v.name, size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 3),
                        Text('${v.products} products · ${v.orders} orders · ₹${_fmt(v.revenue)}', style: AdminText.subtitle),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPill(label: v.active ? 'Active' : 'Inactive', color: v.active ? kSuccess : kDanger, dense: true),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_right_rounded, size: 19, color: kEyebrow),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  String _fmtPlacedAt(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    final hour12 = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
    final hh = hour12.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return 'Placed at $hh:$mm $period on $day/$m/${d.year}';
  }

  Widget _buildRecentOrders(BuildContext context, List<AdminRecentOrder> orders) {
    if (orders.isEmpty) return const AdminEmptyState(icon: Icons.receipt_long_outlined, title: 'No orders yet');
    return AdminGroupedList(
      children: orders.map((o) {
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () async {
              final updated = await Navigator.of(context, rootNavigator: true).push<AdminOrder>(
                MaterialPageRoute(builder: (_) => AdminOrderDetailScreen(orderId: o.id)),
              );
              if (updated == null || !mounted) return;
              final recentOrders = _data?.recentOrders;
              final idx = recentOrders?.indexWhere((r) => r.id == updated.id) ?? -1;
              if (recentOrders == null || idx == -1) return;
              // Patch the row in place (same list index) rather than
              // re-fetching the whole dashboard, so the order doesn't jump
              // position after its status/total changes.
              setState(() {
                recentOrders[idx] = AdminRecentOrder(
                  id: updated.id,
                  incrementId: updated.incrementId,
                  status: updated.status,
                  grandTotal: updated.grandTotal,
                  customerName: updated.customerName,
                  vendorName: updated.vendorName,
                  itemsCount: updated.itemsCount,
                  paymentMethod: updated.paymentMethod,
                  placedAt: updated.placedAt,
                );
              });
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: o.status.color.withValues(alpha: 0.12), shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: Icon(Icons.receipt_long_rounded, size: 19, color: o.status.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(child: Text(o.incrementId, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            StatusPill(label: o.status.label, color: o.status.color, dense: true),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('${o.customerName}  ·  ${o.vendorName}', style: AdminText.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 4),
                        Text('${o.itemsCount} items · ${o.paymentMethod}', style: AdminText.caption.copyWith(color: kMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 4),
                        Text(_fmtPlacedAt(o.placedAt), style: AdminText.caption.copyWith(color: kMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(formatInr(o.grandTotal), style: AdminText.price),
                      const SizedBox(height: 2),
                      const Icon(Icons.chevron_right_rounded, size: 19, color: kEyebrow),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _StatData {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;
  final Color? subColor;
  const _StatData({required this.icon, required this.label, required this.value, required this.sub, required this.color, this.subColor});
}

/// Fixed-width metric card for the horizontal Overview strip. A top accent
/// bar (not an icon-square) carries the color, keeping this visually
/// distinct from the icon-chip language used by Quick Actions / rows below.
class _StatCard extends StatelessWidget {
  final _StatData data;
  const _StatCard({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 128,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border(top: BorderSide(color: data.color, width: 3)),
        boxShadow: [BoxShadow(color: kInk.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      // mainAxisSize.min + fixed gaps (no Spacer/Expanded) — the card's
      // height is purely a sum of its content, so it can never overflow
      // whatever fixed-height container an ancestor might impose.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: data.color.withValues(alpha: 0.12), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Icon(data.icon, size: 15, color: data.color),
          ),
          const SizedBox(height: 12),
          Text(data.value, style: AdminText.statValue, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(data.label, style: AdminText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(data.sub, style: AdminText.caption.copyWith(color: data.subColor ?? kEyebrow, fontWeight: data.subColor != null ? FontWeight.w800 : FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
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

/// One row in the grouped Quick Actions menu — icon chip, label, chevron.
/// A single grouped list (vs. a grid of individual cards) reads as a menu
/// and tolerates any item count without an unbalanced trailing row.
class _QuickActionRow extends StatelessWidget {
  final _ActionData action;
  const _QuickActionRow({required this.action});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: action.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: action.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                alignment: Alignment.center,
                child: Icon(action.icon, size: 17, color: action.color),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(action.label, style: AdminText.title, overflow: TextOverflow.ellipsis)),
              const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
            ],
          ),
        ),
      ),
    );
  }
}
