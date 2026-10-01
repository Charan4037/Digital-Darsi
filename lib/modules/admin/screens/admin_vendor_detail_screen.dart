import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kInk, kEyebrow;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';
import 'admin_categories_screen.dart' show CategoryThumb, groupByParent, showCategoryPicker;
import '../widgets/area_picker.dart' show showMultiAreaPicker;
import '../widgets/html_editable_field.dart' show stripHtmlPreview;
import 'admin_order_detail_screen.dart';
import 'admin_product_form_screen.dart';

class AdminVendorDetailScreen extends StatefulWidget {
  final int vendorId;
  const AdminVendorDetailScreen({super.key, required this.vendorId});

  @override
  State<AdminVendorDetailScreen> createState() => _AdminVendorDetailScreenState();
}

class _AdminVendorDetailScreenState extends State<AdminVendorDetailScreen>
    with SingleTickerProviderStateMixin {
  final _api = AdminApiService();
  AdminVendorDetail? _vendor;
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;
  late TabController _tabController;

  // Bumping this recreates the Products tab's State (via ValueKey), forcing
  // a fresh fetch — used after a mutation made from another tab (e.g. add
  // product) so the list reflects it without a full screen reload.
  int _productsTick = 0;

  // Full (non vendor-scoped) category list — needed by the Products tab's
  // category filter picker, which must be able to see the whole tree.
  List<AdminCategory> _allCategories = [];

  static const _tabs = ['Overview', 'Products', 'Categories', 'Orders', 'Transactions'];

  // Fail-closed, and split by the permission each action actually maps to
  // server-side: vendor status + per-product status toggle here go through
  // /admin/vendors/... ("vendors"); Add/Edit/Delete on products delegate to
  // the same /admin/global-products endpoint the dedicated screen uses. The
  // Categories tab's derived "products currently filed here" browse is
  // read-only (see _CategoriesTab) — taxonomy management (creating/editing
  // categories themselves) still lives solely in Global Categories. Its
  // separate "assigned categories" section is genuinely editable, gated on
  // this same "vendors" write permission.
  bool _canWriteVendors = false;
  bool _canWriteProducts = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _load();
    _api.getMyPermissions().then((p) {
      if (!mounted) return;
      setState(() {
        _canWriteVendors = p['vendors']?.canWrite ?? false;
        _canWriteProducts = p['global_products']?.canWrite ?? false;
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final vendor = await _api.getVendorDetail(widget.vendorId);
      // Best-effort: the parent picker degrades to an empty tree if this
      // fails, it shouldn't block loading the vendor itself.
      unawaited(_api.getCategories().then((cats) {
        if (mounted) setState(() => _allCategories = cats);
      }).catchError((_) {}));
      if (!mounted) return;
      setState(() {
        _vendor = vendor;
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
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? kDanger : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  Future<void> _toggleVendorActive() async {
    final vendor = _vendor;
    if (vendor == null) return;
    final next = !vendor.active;
    try {
      await _api.updateVendorStatus(widget.vendorId, next);
      if (!mounted) return;
      setState(() => vendor.active = next);
      _snack(next ? '${vendor.name} activated' : '${vendor.name} suspended');
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _openProductForm({AdminProduct? product}) async {
    final result = await Navigator.push<AdminProduct>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminProductFormScreen(
          product: product,
          vendorName: _vendor?.name,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() => _productsTick++);
      _snack(product == null ? '"${result.name}" added' : '"${result.name}" updated');
    }
  }

  void _openOrderDetail(int orderId) {
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => AdminOrderDetailScreen(orderId: orderId)));
  }

  @override
  Widget build(BuildContext context) {
    final vendor = _vendor;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        vendor?.name ?? 'Vendor',
        actions: vendor == null
            ? null
            : [
                Padding(
                  padding: const EdgeInsets.only(right: AdminSpace.lg),
                  child: GestureDetector(
                    onTap: _canWriteVendors ? _toggleVendorActive : null,
                    child: StatusPill(
                      label: vendor.active ? 'Active' : 'Suspended',
                      color: vendor.active ? kSuccess : kDanger,
                    ),
                  ),
                ),
              ],
        bottom: vendor == null
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: kAdminPrimary,
                unselectedLabelColor: kEyebrow,
                labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                indicatorColor: kAdminPrimary,
                indicatorWeight: 3,
                tabs: _tabs.map((t) => Tab(text: t)).toList(),
              ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
            : _accessDenied
                ? AdminAccessDeniedState(onRefresh: _load)
                : _error != null
                ? AdminErrorState(message: _error!, onRetry: _load)
                : vendor == null
                    ? const SizedBox.shrink()
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          _OverviewTab(vendor: vendor, onOrderTap: _openOrderDetail),
                          _ProductsTab(
                            key: ValueKey('products-$_productsTick'),
                            vendorId: widget.vendorId,
                            categories: _allCategories,
                            canWriteVendors: _canWriteVendors,
                            canWriteProducts: _canWriteProducts,
                            onAdd: () => _openProductForm(),
                            onEdit: (p) => _openProductForm(product: p),
                          ),
                          _CategoriesTab(
                            vendorId: widget.vendorId,
                            canWrite: _canWriteVendors,
                          ),
                          _OrdersTab(vendorId: widget.vendorId, onTap: _openOrderDetail),
                          _TransactionsTab(vendorId: widget.vendorId),
                        ],
                      ),
      ),
    );
  }
}

String _fmtMoney(double v) {
  if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
  if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
  return '₹${v.toStringAsFixed(0)}';
}

// ─── Tab: Overview ───────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  final AdminVendorDetail vendor;
  final void Function(int orderId) onOrderTap;
  const _OverviewTab({required this.vendor, required this.onOrderTap});

  @override
  Widget build(BuildContext context) {
    final stats = vendor.stats;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AdminSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildProfileCard(),
          const SizedBox(height: AdminSpace.lg),
          const AdminSectionLabel('Performance'),
          const SizedBox(height: AdminSpace.md),
          Row(children: [
            Expanded(child: _StatCard(icon: Icons.inventory_2_rounded, label: 'Products', value: '${stats.totalProducts}', sub: '${stats.inStockProducts} in stock', color: kAdminPrimary)),
            const SizedBox(width: AdminSpace.md),
            Expanded(child: _StatCard(icon: Icons.receipt_long_rounded, label: 'Orders', value: '${stats.totalOrders}', sub: '${stats.pendingOrders} pending', color: kWarning)),
          ]),
          const SizedBox(height: AdminSpace.md),
          Row(children: [
            Expanded(child: _StatCard(icon: Icons.account_balance_wallet_rounded, label: 'Revenue', value: _fmtMoney(stats.totalRevenue), sub: 'All time', color: kSuccess)),
            const SizedBox(width: AdminSpace.md),
            Expanded(child: _StatCard(icon: Icons.check_circle_rounded, label: 'Completed', value: '${stats.completedOrders}', sub: 'orders', color: const Color(0xFF6366F1))),
          ]),
          const SizedBox(height: AdminSpace.xl),
          if (vendor.recentProducts.isNotEmpty) ...[
            const AdminSectionLabel('Recent Products'),
            const SizedBox(height: AdminSpace.md),
            ...vendor.recentProducts.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                  child: _MiniProductCard(product: p),
                )),
            const SizedBox(height: AdminSpace.xl),
          ],
          if (vendor.recentOrders.isNotEmpty) ...[
            const AdminSectionLabel('Recent Orders'),
            const SizedBox(height: AdminSpace.md),
            ...vendor.recentOrders.map((o) => Padding(
                  padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                  child: AdminCard(
                    padding: const EdgeInsets.all(AdminSpace.md),
                    onTap: () => onOrderTap(o.id),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text(o.incrementId, style: AdminText.title),
                            const SizedBox(width: AdminSpace.sm),
                            StatusPill(label: o.status.label, color: o.status.color, dense: true),
                          ]),
                          const SizedBox(height: 3),
                          Text(o.customerName, style: AdminText.subtitle),
                        ]),
                      ),
                      Text(formatInr(o.grandTotal), style: AdminText.price),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: kEyebrow),
                    ]),
                  ),
                )),
          ],
          if (vendor.recentProducts.isEmpty && vendor.recentOrders.isEmpty)
            const AdminEmptyState(icon: Icons.storefront_outlined, title: 'No activity yet', message: 'This vendor has no products or orders yet.'),
        ],
      ),
    );
  }

  Widget _buildProfileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AdminSpace.xl),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4338CA), Color(0xFF6366F1)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(color: kAdminPrimary.withValues(alpha: 0.28), blurRadius: 22, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(15)),
              alignment: Alignment.center,
              child: const Icon(Icons.storefront_rounded, size: 26, color: Colors.white),
            ),
            const SizedBox(width: AdminSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(vendor.name,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.2),
                    overflow: TextOverflow.ellipsis),
                if (vendor.rating > 0) ...[
                  const SizedBox(height: 4),
                  Row(children: [
                    const Icon(Icons.star_rounded, size: 13, color: Colors.amber),
                    const SizedBox(width: 3),
                    Text(vendor.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white70)),
                  ]),
                ],
              ]),
            ),
          ]),
          const SizedBox(height: AdminSpace.lg),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: AdminSpace.md),
          if (vendor.email.isNotEmpty) ...[
            _InfoRow(icon: Icons.email_outlined, label: vendor.email),
            const SizedBox(height: AdminSpace.sm),
          ],
          _InfoRow(icon: Icons.phone_rounded, label: vendor.phone),
          if (vendor.city.isNotEmpty) ...[
            const SizedBox(height: AdminSpace.sm),
            _InfoRow(icon: Icons.location_on_rounded, label: vendor.city),
          ],
          const SizedBox(height: AdminSpace.sm),
          _InfoRow(icon: Icons.calendar_today_rounded, label: 'Since ${vendor.joinedAt.year}'),
        ],
      ),
    );
  }
}

// ─── Tab: Products ───────────────────────────────────────────────────────────

class _ProductsTab extends StatefulWidget {
  final int vendorId;
  final List<AdminCategory> categories;
  final bool canWriteVendors;
  final bool canWriteProducts;
  final VoidCallback onAdd;
  final void Function(AdminProduct) onEdit;
  const _ProductsTab({
    super.key,
    required this.vendorId,
    required this.categories,
    required this.canWriteVendors,
    required this.canWriteProducts,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  State<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<_ProductsTab> {
  final _api = AdminApiService();
  // Always the vendor's WHOLE catalog, unfiltered — search/stock/active/
  // category filtering all happen client-side below (see _visibleProducts)
  // instead of round-tripping to the server per keystroke. This is what
  // makes the "Order" field able to stay correct no matter what's currently
  // filtered into view: a reorder always ranks a product against its full
  // main-category group from `_allProducts`, never against just whatever
  // happens to be visible — otherwise reordering while filtered would
  // silently orphan/collide with the hidden siblings' existing ranks.
  List<AdminProduct> _allProducts = [];
  // Which main-category group shows first, and each product's position in
  // the server's original fetch order — both captured once per _load(),
  // not recomputed from `_allProducts`' live order, because reordering
  // never physically splices `_allProducts` itself anymore (see
  // _compareForDisplay). A group's rank never changes from a within-group
  // reorder, and the original-fetch index is only a stable tiebreak for
  // products that were never explicitly ranked (both still share
  // vendorSortOrder == 0).
  Map<int?, int> _mainCategoryGroupOrder = {};
  Map<int, int> _originalIndexById = {};
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;
  String _search = '';
  String _filter = 'All';
  int? _categoryId;
  String? _categoryName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      // No "load more"/infinite scroll on this tab — one fetch is meant to
      // cover the vendor's whole catalog (grouping-by-category and the
      // reorder feature both only operate on whatever's actually loaded
      // here). 2000 matches the backend's raised ceiling in
      // AdminVendorsController.GetVendorProducts. Unfiltered — see
      // _allProducts.
      final result = await _api.getVendorProducts(widget.vendorId, limit: 2000);
      if (!mounted) return;
      final groupOrder = <int?, int>{};
      final originalIndex = <int, int>{};
      for (var i = 0; i < result.items.length; i++) {
        final p = result.items[i];
        originalIndex.putIfAbsent(p.id, () => i);
        groupOrder.putIfAbsent(p.mainCategoryId, () => groupOrder.length);
      }
      setState(() {
        _allProducts = result.items;
        _mainCategoryGroupOrder = groupOrder;
        _originalIndexById = originalIndex;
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
  }

  /// Display order for two products: group first (see
  /// _mainCategoryGroupOrder), then within-vendor rank ascending (see
  /// AdminVendorsController.ReorderProducts), then original fetch order as
  /// a stable tiebreak for products that were never explicitly ranked.
  /// Used to derive a freshly-sorted view every build — same pattern as
  /// admin_categories_screen.dart's `_currentChildren` getter — instead of
  /// physically splicing `_allProducts`' own order, so a reorder only needs
  /// to mutate the affected products' `vendorSortOrder` fields and setState:
  /// no full reload, no scroll-position-destroying rebuild, and nothing for
  /// a missed rebuild to desync (the next build always re-derives the
  /// correct order straight from those field values).
  int _compareForDisplay(AdminProduct a, AdminProduct b) {
    final groupA = _mainCategoryGroupOrder[a.mainCategoryId] ?? 1 << 30;
    final groupB = _mainCategoryGroupOrder[b.mainCategoryId] ?? 1 << 30;
    if (groupA != groupB) return groupA.compareTo(groupB);
    if (a.vendorSortOrder != b.vendorSortOrder) return a.vendorSortOrder.compareTo(b.vendorSortOrder);
    final origA = _originalIndexById[a.id] ?? 1 << 30;
    final origB = _originalIndexById[b.id] ?? 1 << 30;
    return origA.compareTo(origB);
  }

  /// Filtering is client-side (see _visibleProducts) — picking/clearing a
  /// category is just a setState, no re-fetch needed.
  Future<void> _pickCategory() async {
    final result = await showCategoryPicker(
      context,
      categories: widget.categories,
      allowTopLevel: false,
      title: 'Filter by Category',
    );
    if (result == null) return;
    setState(() {
      _categoryId = result.id;
      _categoryName = result.name;
    });
  }

  void _clearCategory() {
    setState(() {
      _categoryId = null;
      _categoryName = null;
    });
  }

  /// Every category id in [id]'s subtree (including [id] itself) — same
  /// walk as admin_categories_screen.dart's private `_subtreeIds`, kept as
  /// its own copy since that one isn't exported.
  Set<int> _categorySubtreeIds(int id) {
    final byParent = groupByParent(widget.categories);
    final result = <int>{};
    final stack = [id];
    while (stack.isNotEmpty) {
      final cur = stack.removeLast();
      if (!result.add(cur)) continue;
      for (final child in byParent[cur] ?? const []) {
        stack.add(child.id);
      }
    }
    return result;
  }

  /// `_allProducts`, freshly re-sorted for display (see
  /// _compareForDisplay), narrowed by whatever search/stock/active/category
  /// filters are currently active — client-side, so filtering is instant
  /// and always has the full catalog to work from (see _allProducts).
  List<AdminProduct> get _visibleProducts {
    Iterable<AdminProduct> list = [..._allProducts]..sort(_compareForDisplay);
    if (_categoryId != null) {
      final subtree = _categorySubtreeIds(_categoryId!);
      list = list.where((p) => p.categoryId != null && subtree.contains(p.categoryId));
    }
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      list = list.where((p) =>
          p.name.toLowerCase().contains(q) ||
          (p.nameTe?.toLowerCase().contains(q) ?? false) ||
          p.sku.toLowerCase().contains(q));
    }
    switch (_filter) {
      case 'In Stock':
        list = list.where((p) => p.inStock);
        break;
      case 'Out of Stock':
        list = list.where((p) => !p.inStock);
        break;
      case 'Active':
        list = list.where((p) => p.active);
        break;
      case 'Inactive':
        list = list.where((p) => !p.active);
        break;
    }
    return list.toList();
  }

  /// `_allProducts`, freshly re-sorted (see _compareForDisplay) and grouped
  /// by main category — this is the "full group" every reorder operates
  /// on, independent of the currently active filters.
  Map<int?, List<AdminProduct>> get _groupsByMainCategoryId {
    final sorted = [..._allProducts]..sort(_compareForDisplay);
    final map = <int?, List<AdminProduct>>{};
    for (final p in sorted) {
      map.putIfAbsent(p.mainCategoryId, () => []).add(p);
    }
    return map;
  }

  Future<void> _toggle(AdminProduct p) async {
    final next = !p.active;
    try {
      await _api.updateVendorProductStatus(widget.vendorId, p.id, next);
      if (!mounted) return;
      setState(() => p.active = next);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(next ? '"${p.name}" activated' : '"${p.name}" deactivated'),
        backgroundColor: kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: kDanger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  /// Moves [product] to the given 1-based rank among the OTHER products
  /// sharing its own main category — always its full group from
  /// `_groupsByMainCategoryId`, regardless of whatever search/stock/
  /// active/category filter is currently narrowing what's on screen (see
  /// _visibleProducts). Same UX as _AdminCategoriesScreenState._setPosition
  /// (type "1" on the 11th item to pull it straight to the front):
  /// mutates the group's `vendorSortOrder` fields in place and setState —
  /// deliberately does NOT reload from the server on success. A full
  /// reload swaps the whole tab's widget subtree out to a spinner and back,
  /// which discards the ListView's scroll offset — scrolled deep into a
  /// long catalog, editing one rank, and getting bounced back to the top on
  /// every single edit. It's also unnecessary: _compareForDisplay derives
  /// display order straight from these field values every build, so
  /// there's nothing for a missed rebuild to desync (unlike the earlier,
  /// array-splice-based version of this method, which is what caused
  /// duplicate-looking ranks). Reverts the fields back on failure, same as
  /// the categories screen.
  Future<void> _setProductPosition(AdminProduct product, int oneBasedRank) async {
    final group = _groupsByMainCategoryId[product.mainCategoryId] ?? [product];
    final oldIndex = group.indexWhere((p) => p.id == product.id);
    if (oldIndex < 0) return;
    final newIndex = (oneBasedRank - 1).clamp(0, group.length - 1);
    if (newIndex == oldIndex) return;

    final oldOrders = {for (final p in group) p.id: p.vendorSortOrder};
    final reordered = [...group];
    reordered.insert(newIndex, reordered.removeAt(oldIndex));

    setState(() {
      for (var i = 0; i < reordered.length; i++) {
        reordered[i].vendorSortOrder = i;
      }
    });
    try {
      await _api.reorderVendorProducts(widget.vendorId, [
        for (final p in reordered) (productId: p.id, sortOrder: p.vendorSortOrder),
      ]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        for (final p in reordered) {
          p.vendorSortOrder = oldOrders[p.id]!;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: kDanger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  Future<void> _deleteProduct(AdminProduct product) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Product',
      message: 'Remove "${product.name}" from the platform?',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await _api.deleteProduct(product.id);
      if (!mounted) return;
      setState(() => _allProducts.removeWhere((p) => p.id == product.id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Product removed'),
        backgroundColor: kDanger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } catch (e) {
      if (!mounted) return;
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
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.sm, AdminSpace.lg, AdminSpace.md),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: AdminSearchField(
                  hint: 'Search products or SKU…',
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              if (widget.canWriteProducts) ...[
                const SizedBox(width: AdminSpace.sm),
                GestureDetector(
                  onTap: widget.onAdd,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: AdminSpace.md),
                    decoration: BoxDecoration(
                        color: kAdminPrimary,
                        borderRadius: BorderRadius.circular(14)),
                    alignment: Alignment.center,
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.add_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 4),
                      Text('Add', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: AdminSpace.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: AdminFilterChips(
                options: const ['All', 'In Stock', 'Out of Stock', 'Active', 'Inactive'],
                selected: _filter,
                onSelect: (f) => setState(() => _filter = f),
              ),
            ),
            const SizedBox(height: AdminSpace.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: AdminFilterPickerChip(
                icon: Icons.category_outlined,
                placeholder: 'Category',
                value: _categoryName,
                onTap: _pickCategory,
                onClear: _clearCategory,
              ),
            ),
          ]),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
              : _accessDenied
                  ? AdminAccessDeniedState(onRefresh: _load)
                  : _error != null
                  ? AdminErrorState(message: _error!, onRetry: _load)
                  : _visibleProducts.isEmpty
                      ? AdminEmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: _allProducts.isEmpty ? 'No products yet' : 'No products found')
                      : RefreshIndicator(
                          color: kAdminPrimary,
                          onRefresh: _load,
                          child: Builder(builder: (context) {
                            // Flatten the currently-visible (filtered)
                            // products into a header + product row list,
                            // grouped by main category — headers/grouping
                            // use the filtered view, but each row's rank is
                            // always computed against its FULL group (see
                            // _groupsByMainCategoryId), so the number shown
                            // stays correct and editable no matter what
                            // search/stock/active/category filter is active.
                            final visible = _visibleProducts;
                            final fullGroups = _groupsByMainCategoryId;
                            final rows = <_ProductRow>[];
                            int? lastMainCategoryId;
                            var first = true;
                            for (final p in visible) {
                              if (first || p.mainCategoryId != lastMainCategoryId) {
                                if (p.mainCategoryName != null && p.mainCategoryName!.isNotEmpty) {
                                  rows.add(_ProductRow.header(p.mainCategoryName!));
                                }
                                lastMainCategoryId = p.mainCategoryId;
                                first = false;
                              }
                              final fullGroup = fullGroups[p.mainCategoryId] ?? [p];
                              final rank = fullGroup.indexWhere((x) => x.id == p.id) + 1;
                              rows.add(_ProductRow.product(p, rank < 1 ? 1 : rank));
                            }
                            return ListView.builder(
                              padding: const EdgeInsets.all(AdminSpace.lg),
                              itemCount: rows.length,
                              itemBuilder: (ctx, i) {
                                final row = rows[i];
                                if (row.headerTitle != null) {
                                  return Padding(
                                    padding: EdgeInsets.only(top: i == 0 ? 0 : AdminSpace.md, bottom: AdminSpace.sm),
                                    child: Text(
                                      row.headerTitle!,
                                      style: AdminText.title.copyWith(color: kAdminPrimary, fontWeight: FontWeight.w800),
                                    ),
                                  );
                                }
                                final p = row.product!;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                                  child: _VendorProductCard(
                                    key: ValueKey(p.id),
                                    product: p,
                                    rank: row.rank,
                                    canReorder: widget.canWriteVendors,
                                    canWriteVendors: widget.canWriteVendors,
                                    canWriteProducts: widget.canWriteProducts,
                                    onToggle: () => _toggle(p),
                                    onEdit: () => widget.onEdit(p),
                                    onDelete: () => _deleteProduct(p),
                                    onRankSubmit: (rank) => _setProductPosition(p, rank),
                                  ),
                                );
                              },
                            );
                          }),
                        ),
        ),
      ],
    );
  }
}

/// One flattened row in the (possibly grouped, possibly filtered) Products
/// tab list — either a section header for a main category, or a product
/// with its rank (always computed against its full, unfiltered group — see
/// _ProductsTabState._setProductPosition).
class _ProductRow {
  final String? headerTitle;
  final AdminProduct? product;
  final int rank;

  _ProductRow.header(this.headerTitle)
      : product = null,
        rank = 0;

  _ProductRow.product(this.product, this.rank) : headerTitle = null;
}

class _VendorProductCard extends StatelessWidget {
  final AdminProduct product;
  final int rank;
  final bool canReorder;
  final bool canWriteVendors;
  final bool canWriteProducts;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<int> onRankSubmit;
  const _VendorProductCard({
    super.key,
    required this.product,
    required this.rank,
    required this.canReorder,
    required this.canWriteVendors,
    required this.canWriteProducts,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    required this.onRankSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final discount = product.discountPercent;
    return AdminCard(
      onTap: onEdit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminThumb(url: product.imageUrl, size: 64, fallbackIcon: Icons.inventory_2_rounded),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(product.name, style: AdminText.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 6),
                    Transform.scale(
                      scale: 0.78,
                      child: Switch.adaptive(
                        value: product.active,
                        activeThumbColor: kAdminPrimary,
                        onChanged: canWriteVendors ? (_) => onToggle() : null,
                      ),
                    ),
                  ],
                ),
                if (canReorder) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text('Order:', style: AdminText.subtitle),
                      const SizedBox(width: 6),
                      _ProductPositionInput(key: ValueKey('rank-${product.id}'), position: rank, onSubmit: onRankSubmit),
                    ],
                  ),
                ],
                const SizedBox(height: 2),
                Text(product.sku, style: AdminText.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(formatInr(product.effectivePrice), style: AdminText.price),
                    if (discount > 0) ...[
                      Text(formatInr(product.price), style: const TextStyle(fontSize: 11.5, color: kEyebrow, decoration: TextDecoration.lineThrough)),
                      StatusPill(label: '$discount% off', color: kSuccess, dense: true),
                    ],
                    StatusPill(label: product.inStock ? 'In stock' : 'Out of stock', color: product.inStock ? kSuccess : kDanger, dense: true),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${product.categoryName} · Qty ${product.stockQty}${product.reviewsCount > 0 ? ' · ${product.avgRating}★ (${product.reviewsCount})' : ''}',
                  style: AdminText.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (canWriteProducts)
            AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: onDelete),
        ],
      ),
    );
  }
}

/// Editable 1-based rank field shown on each vendor product row — typing
/// "1" on the 11th item pulls it straight to the front instead of requiring
/// ten separate taps. Ranks this product against the vendor's *other*
/// products only (see AdminVendorsController.ReorderProducts); unrelated to
/// where this vendor's whole block sits relative to other vendors. Same
/// widget shape as admin_categories_screen.dart's `_PositionInput`.
class _ProductPositionInput extends StatefulWidget {
  final int position;
  final ValueChanged<int> onSubmit;
  const _ProductPositionInput({super.key, required this.position, required this.onSubmit});

  @override
  State<_ProductPositionInput> createState() => _ProductPositionInputState();
}

class _ProductPositionInputState extends State<_ProductPositionInput> {
  late final TextEditingController _controller = TextEditingController(text: '${widget.position}');
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(covariant _ProductPositionInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A sibling's edit can shift this row's rank without this field itself
    // being touched — resync the displayed number, but never while the
    // admin has it focused (would clobber whatever they're mid-typing).
    if (widget.position != oldWidget.position && !_focusNode.hasFocus) {
      _controller.text = '${widget.position}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1 || parsed == widget.position) {
      _controller.text = '${widget.position}';
      return;
    }
    widget.onSubmit(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 34,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kAdminPrimary),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          filled: true,
          fillColor: kAdminPrimarySoft,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
        ),
        onSubmitted: (_) => _focusNode.unfocus(),
      ),
    );
  }
}

// ─── Tab: Categories — the drill-down browse itself stays read-only,
// filtered to whichever categories this vendor's own PRODUCTS happen to be
// filed under (see AdminVendorsController.GetCategories); taxonomy
// management (creating/editing categories themselves) still lives solely in
// the dedicated Global Categories screen. What IS editable here, per
// category, is that category's area override for this vendor — narrowing
// where this one category shows below the vendor's own Areas (e.g. a vendor
// serving Darsi + Podili keeping one category Darsi-only). Backed by the
// existing VendorCategoryArea table / .../category-areas endpoints — see
// Models/Catalog/VendorCategoryArea.cs. ─────────────────────────────────────

class _CategoriesTab extends StatefulWidget {
  final int vendorId;
  final bool canWrite;
  const _CategoriesTab({required this.vendorId, required this.canWrite});

  @override
  State<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<_CategoriesTab> {
  final _api = AdminApiService();
  Map<int?, List<AdminCategory>> _byParent = {};
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  List<AdminAreaOption> _allAreas = [];
  Map<int, List<AdminAreaOption>> _categoryAreaOverrides = {};

  final List<AdminCategory> _stack = [];

  @override
  void initState() {
    super.initState();
    _load();
    _loadAreaOverrides();
  }

  Future<void> _loadAreaOverrides() async {
    try {
      final results = await Future.wait([
        _api.getAreaOptions(),
        _api.getVendorCategoryAreas(widget.vendorId),
      ]);
      if (!mounted) return;
      setState(() {
        _allAreas = results[0] as List<AdminAreaOption>;
        _categoryAreaOverrides = results[1] as Map<int, List<AdminAreaOption>>;
      });
    } catch (_) {
      // Best-effort — the derived category browse below still works even if
      // area-override data fails to load; editing just stays unavailable.
    }
  }

  Future<void> _editCategoryAreas(AdminCategory cat) async {
    final result = await showMultiAreaPicker(
      context,
      areas: _allAreas,
      initialSelectedIds: _categoryAreaOverrides[cat.id]?.map((a) => a.id).toList() ?? const [],
      title: 'Areas for "${cat.name}"',
    );
    if (result == null || !mounted) return;

    final ids = result.map((a) => a.id).toList();
    try {
      final updated = await _api.setVendorCategoryAreas(widget.vendorId, cat.id, ids);
      if (!mounted) return;
      setState(() {
        if (updated.isEmpty) {
          _categoryAreaOverrides.remove(cat.id);
        } else {
          _categoryAreaOverrides[cat.id] = updated;
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: kDanger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final categories = await _api.getVendorCategories(widget.vendorId);
      if (!mounted) return;
      setState(() {
        _byParent = groupByParent(categories);
        for (var i = 0; i < _stack.length; i++) {
          final fresh = categories.where((c) => c.id == _stack[i].id).toList();
          if (fresh.isEmpty) {
            _stack.removeRange(i, _stack.length);
            break;
          }
          _stack[i] = fresh.first;
        }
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
  }

  List<AdminCategory> get _currentChildren {
    final parentId = _stack.isEmpty ? null : _stack.last.id;
    final kids = _byParent[parentId] ?? const [];
    return [...kids]..sort((a, b) => a.name.compareTo(b.name));
  }

  bool _hasChildren(AdminCategory c) => (_byParent[c.id] ?? const []).isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final atTopLevel = _stack.isEmpty;
    return Column(children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.md, AdminSpace.lg, AdminSpace.md),
        child: Row(children: [
          if (!atTopLevel)
            InkWell(
              onTap: () => setState(() => _stack.removeLast()),
              child: const Padding(
                padding: EdgeInsets.only(right: AdminSpace.sm),
                child: Icon(Icons.arrow_back_rounded, size: 18, color: kInk),
              ),
            ),
          Expanded(
            child: Text(atTopLevel ? 'Categories' : _stack.last.name,
                style: AdminText.title,
                overflow: TextOverflow.ellipsis),
          ),
        ]),
      ),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
            : _accessDenied
                ? AdminAccessDeniedState(onRefresh: _load)
                : _error != null
                ? AdminErrorState(message: _error!, onRetry: _load)
                : _currentChildren.isEmpty
                    ? AdminEmptyState(
                        icon: Icons.category_outlined,
                        title: atTopLevel ? 'No products in any category yet' : 'No sub-categories with this vendor\'s products',
                      )
                    : RefreshIndicator(
                        color: kAdminPrimary,
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(AdminSpace.lg),
                          itemCount: _currentChildren.length,
                          separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                          itemBuilder: (ctx, i) {
                            final cat = _currentChildren[i];
                            final hasKids = _hasChildren(cat);
                            return AdminCard(
                              onTap: hasKids ? () => setState(() => _stack.add(cat)) : null,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CategoryThumb(url: cat.logoUrl),
                                      const SizedBox(width: AdminSpace.md),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(cat.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                            const SizedBox(height: 2),
                                            Text(cat.slug, style: AdminText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                                          ],
                                        ),
                                      ),
                                      if (hasKids) const Icon(Icons.chevron_right_rounded, color: kEyebrow),
                                      const SizedBox(width: 4),
                                      // Read-only here — status is managed
                                      // globally, not per-vendor. A disabled
                                      // Switch renders greyed-out regardless
                                      // of value, so it can't show on/off —
                                      // use the same status pill the rest of
                                      // this screen uses for read-only state.
                                      StatusPill(
                                        label: cat.active ? 'Active' : 'Inactive',
                                        color: cat.active ? kSuccess : kDanger,
                                        dense: true,
                                      ),
                                    ],
                                  ),
                                  if (cat.description != null && cat.description!.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(stripHtmlPreview(cat.description!), style: AdminText.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
                                  ],
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          hasKids
                                              ? '${cat.productCount} products · ${(_byParent[cat.id] ?? const []).length} sub-categories'
                                              : '${cat.productCount} products',
                                          style: AdminText.caption,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 18),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: (_categoryAreaOverrides[cat.id]?.isNotEmpty ?? false)
                                            ? Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: [
                                                  for (final a in _categoryAreaOverrides[cat.id]!) _CategoryAreaChip(a.name),
                                                ],
                                              )
                                            : Text(
                                                "Follows vendor's own areas",
                                                style: AdminText.caption.copyWith(color: kEyebrow),
                                              ),
                                      ),
                                      if (widget.canWrite)
                                        AdminIconAction(
                                          icon: (_categoryAreaOverrides[cat.id]?.isNotEmpty ?? false)
                                              ? Icons.edit_outlined
                                              : Icons.add_location_alt_outlined,
                                          color: kAdminPrimary,
                                          onTap: () => _editCategoryAreas(cat),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
      ),
    ]);
  }
}

/// Small pill for one area override on a category row in [_CategoriesTab] —
/// same shape as the Vendors list's `_AreaChip`, so an override reads at a
/// glance instead of blending into plain text.
class _CategoryAreaChip extends StatelessWidget {
  final String name;
  const _CategoryAreaChip(this.name);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: kAdminPrimarySoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_on_rounded, size: 11, color: kAdminPrimary),
          const SizedBox(width: 3),
          Text(name, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kAdminPrimary)),
        ],
      ),
    );
  }
}

// ─── Tab: Orders ─────────────────────────────────────────────────────────────

class _OrdersTab extends StatefulWidget {
  final int vendorId;
  final void Function(int orderId) onTap;
  const _OrdersTab({required this.vendorId, required this.onTap});

  @override
  State<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<_OrdersTab> {
  final _api = AdminApiService();
  static const _pageSize = 50;
  final _scrollController = ScrollController();
  List<AdminOrder> _orders = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String? _error;
  bool _accessDenied = false;
  String _filter = 'All';

  static const _filterValues = {
    'Pending': 'pending',
    'Processing': 'processing',
    'Shipped': 'shipped',
    'Completed': 'completed',
    'Cancelled': 'cancelled',
  };

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
      _page = 1;
      _hasMore = true;
    });
    try {
      final result = await _api.getVendorOrders(
        widget.vendorId,
        limit: _pageSize,
        status: _filterValues[_filter],
      );
      if (!mounted) return;
      setState(() {
        _orders = result.items;
        _hasMore = result.meta.currentPage < result.meta.lastPage;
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
  }

  /// Loads the next page and appends it — without this, a vendor with more
  /// orders than one page silently has the older ones hidden, with no
  /// indication anything was missing (same bug the product picker had).
  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final result = await _api.getVendorOrders(
        widget.vendorId,
        page: nextPage,
        limit: _pageSize,
        status: _filterValues[_filter],
      );
      if (!mounted) return;
      setState(() {
        _orders = [..._orders, ...result.items];
        _page = nextPage;
        _hasMore = result.meta.currentPage < result.meta.lastPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.sm, AdminSpace.lg, AdminSpace.md),
        child: Align(
          alignment: Alignment.centerLeft,
          child: AdminFilterChips(
            options: const ['All', 'Pending', 'Processing', 'Shipped', 'Completed', 'Cancelled'],
            selected: _filter,
            onSelect: (f) {
              setState(() => _filter = f);
              _load();
            },
          ),
        ),
      ),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
            : _accessDenied
                ? AdminAccessDeniedState(onRefresh: _load)
                : _error != null
                ? AdminErrorState(message: _error!, onRetry: _load)
                : _orders.isEmpty
                    ? const AdminEmptyState(icon: Icons.receipt_long_outlined, title: 'No orders found')
                    : RefreshIndicator(
                        color: kAdminPrimary,
                        onRefresh: _load,
                        child: ListView.separated(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(AdminSpace.lg),
                          itemCount: _orders.length + (_hasMore ? 1 : 0),
                          separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                          itemBuilder: (ctx, i) {
                            if (i >= _orders.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)),
                              );
                            }
                            final o = _orders[i];
                            return AdminCard(
                              onTap: () => widget.onTap(o.id),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Text(o.incrementId, style: AdminText.title),
                                    const SizedBox(width: AdminSpace.sm),
                                    StatusPill(label: o.status.label, color: o.status.color, dense: true),
                                    const Spacer(),
                                    Text(formatInr(o.grandTotal), style: AdminText.price),
                                  ]),
                                  const SizedBox(height: 6),
                                  Text(o.customerName, style: AdminText.subtitle),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${o.itemsCount} items · ${o.paymentMethod} · ${o.placedAt.day}/${o.placedAt.month}/${o.placedAt.year}',
                                    style: AdminText.caption,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
      ),
    ]);
  }
}

// ─── Tab: Transactions ───────────────────────────────────────────────────────

class _TransactionsTab extends StatefulWidget {
  final int vendorId;
  const _TransactionsTab({required this.vendorId});

  @override
  State<_TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends State<_TransactionsTab> {
  final _api = AdminApiService();
  List<AdminVendorTransaction> _transactions = [];
  AdminVendorTransactionSummary _summary = AdminVendorTransactionSummary.zero;
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final result = await _api.getVendorTransactions(widget.vendorId, limit: 100);
      if (!mounted) return;
      setState(() {
        _transactions = result.items;
        _summary = result.summary;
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
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: kAdminPrimary));
    if (_accessDenied) return AdminAccessDeniedState(onRefresh: _load);
    if (_error != null) return AdminErrorState(message: _error!, onRetry: _load);

    return RefreshIndicator(
      color: kAdminPrimary,
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AdminSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                  child: _TxSummaryCard(
                      label: 'Settled',
                      value: _fmtMoney(_summary.totalSettled),
                      color: kSuccess,
                      icon: Icons.check_circle_rounded)),
              const SizedBox(width: AdminSpace.md),
              Expanded(
                  child: _TxSummaryCard(
                      label: 'Pending',
                      value: _fmtMoney(_summary.totalPending),
                      color: kWarning,
                      icon: Icons.schedule_rounded)),
            ]),
            const SizedBox(height: AdminSpace.md),
            _TxSummaryCard(
                label: 'Total Refunds',
                value: _fmtMoney(_summary.totalRefunds),
                color: kDanger,
                icon: Icons.reply_rounded,
                wide: true),
            const SizedBox(height: AdminSpace.xl),
            const AdminSectionLabel('Transaction History'),
            const SizedBox(height: AdminSpace.md),
            if (_transactions.isEmpty)
              const AdminEmptyState(icon: Icons.account_balance_wallet_outlined, title: 'No transactions yet'),
            ..._transactions.map((t) {
              final isCredit = t.isCredit;
              final Color statusColor;
              final String statusLabel;
              switch (t.status) {
                case 'settled':
                  statusColor = kSuccess;
                  statusLabel = 'Settled';
                case 'pending':
                  statusColor = kWarning;
                  statusLabel = 'Pending';
                default:
                  statusColor = kDanger;
                  statusLabel = 'Failed';
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                child: AdminCard(
                  padding: const EdgeInsets.all(AdminSpace.md),
                  child: Row(children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: (isCredit ? kSuccess : kDanger).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                        color: isCredit ? kSuccess : kDanger,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: AdminSpace.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.orderId, style: AdminText.title),
                        const SizedBox(height: 4),
                        Row(children: [
                          StatusPill(label: statusLabel, color: statusColor, dense: true),
                          if (t.note != null) ...[
                            const SizedBox(width: 6),
                            Expanded(child: Text(t.note!, style: AdminText.caption, overflow: TextOverflow.ellipsis)),
                          ],
                        ]),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(
                        '${isCredit ? '+' : '-'}${formatInr(t.amount)}',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: isCredit ? kSuccess : kDanger),
                      ),
                      const SizedBox(height: 3),
                      Text('${t.date.day}/${t.date.month}/${t.date.year}', style: AdminText.caption),
                    ]),
                  ]),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

// ─── Shared helpers ───────────────────────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _InfoRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 13, color: Colors.white60),
        const SizedBox(width: AdminSpace.sm),
        Flexible(
            child: Text(label,
                style: const TextStyle(fontSize: 12.5, color: Colors.white70, fontWeight: FontWeight.w500),
                overflow: TextOverflow.ellipsis)),
      ]);
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;
  const _StatCard(
      {required this.icon,
      required this.label,
      required this.value,
      required this.sub,
      required this.color});

  @override
  Widget build(BuildContext context) => AdminCard(
        padding: const EdgeInsets.all(AdminSpace.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(height: AdminSpace.sm),
          Text(value, style: AdminText.statValue),
          const SizedBox(height: 2),
          Text('$label · $sub', style: AdminText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      );
}

class _MiniProductCard extends StatelessWidget {
  final AdminRecentProduct product;
  const _MiniProductCard({required this.product});

  @override
  Widget build(BuildContext context) {
    final effective = product.specialPrice ?? product.price;
    return AdminCard(
      padding: const EdgeInsets.all(AdminSpace.md),
      child: Row(children: [
        const AdminThumb(url: null, size: 44, fallbackIcon: Icons.inventory_2_rounded),
        const SizedBox(width: AdminSpace.sm),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(product.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('${formatInr(effective)} · ${product.categoryName}', style: AdminText.subtitle),
        ])),
        StatusPill(label: product.inStock ? 'In stock' : 'Out of stock', color: product.inStock ? kSuccess : kDanger, dense: true),
      ]),
    );
  }
}

class _TxSummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final bool wide;
  const _TxSummaryCard(
      {required this.label,
      required this.value,
      required this.color,
      required this.icon,
      this.wide = false});

  @override
  Widget build(BuildContext context) => AdminCard(
        padding: const EdgeInsets.all(AdminSpace.md),
        child: wide
            ? Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                  alignment: Alignment.center,
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: AdminSpace.md),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(value, style: AdminText.statValue),
                  Text(label, style: AdminText.caption),
                ]),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: Icon(icon, color: color, size: 17),
                ),
                const SizedBox(height: AdminSpace.sm),
                Text(value, style: AdminText.statValue),
                const SizedBox(height: 2),
                Text(label, style: AdminText.caption),
              ]),
      );
}
