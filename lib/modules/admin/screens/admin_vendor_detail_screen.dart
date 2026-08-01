import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kInk, kEyebrow;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';
import 'admin_categories_screen.dart' show AdminAddEditCategoryScreen, CategoryThumb, groupByParent, showCategoryPicker;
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

  // Bumping these recreates the corresponding tab's State (via ValueKey),
  // forcing a fresh fetch — used after a mutation made from another tab
  // (e.g. add product) so the list reflects it without a full screen reload.
  int _productsTick = 0;
  int _categoriesTick = 0;

  // Full (non vendor-scoped) category list — needed by AdminAddEditCategoryScreen
  // for its hierarchy/parent picker, which must be able to see the whole tree.
  List<AdminCategory> _allCategories = [];

  static const _tabs = ['Overview', 'Products', 'Categories', 'Orders', 'Transactions'];

  // Fail-closed, and split by the permission each action actually maps to
  // server-side: vendor status + per-product status toggle here go through
  // /admin/vendors/... ("vendors"); Add/Edit/Delete on products and every
  // category action delegate to the same /admin/global-products and
  // /admin/global-categories endpoints the dedicated screens use.
  bool _canWriteVendors = false;
  bool _canWriteProducts = false;
  bool _canWriteCategories = false;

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
        _canWriteCategories = p['global_categories']?.canWrite ?? false;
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

  void _openCategoryForm({AdminCategory? category, int? parentId}) async {
    final result = await Navigator.of(context, rootNavigator: true)
        .push<bool>(MaterialPageRoute(
      builder: (_) => AdminAddEditCategoryScreen(category: category, allCategories: _allCategories, initialParentId: parentId),
    ));
    if (result == true && mounted) {
      setState(() => _categoriesTick++);
      _snack(category == null ? 'Category added' : 'Category updated');
    }
  }

  void _deleteCategory(AdminCategory category) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Delete Category',
      message: 'Delete "${category.name}"?',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteCategory(category.id);
      if (!mounted) return;
      setState(() => _categoriesTick++);
      _snack('Category deleted');
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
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
      body: _loading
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
                          key: ValueKey('categories-$_categoriesTick'),
                          vendorId: widget.vendorId,
                          canWrite: _canWriteCategories,
                          onAdd: (parentId) => _openCategoryForm(parentId: parentId),
                          onEdit: (cat) => _openCategoryForm(category: cat),
                          onDelete: _deleteCategory,
                        ),
                        _OrdersTab(vendorId: widget.vendorId, onTap: _openOrderDetail),
                        _TransactionsTab(vendorId: widget.vendorId),
                      ],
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
                      Text('₹${o.grandTotal.toStringAsFixed(0)}', style: AdminText.price),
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
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.star_rounded, size: 13, color: Colors.amber),
                  const SizedBox(width: 3),
                  Text('${vendor.rating}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white70)),
                ]),
              ]),
            ),
          ]),
          const SizedBox(height: AdminSpace.lg),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: AdminSpace.md),
          _InfoRow(icon: Icons.email_outlined, label: vendor.email),
          const SizedBox(height: AdminSpace.sm),
          _InfoRow(icon: Icons.phone_rounded, label: vendor.phone),
          const SizedBox(height: AdminSpace.sm),
          _InfoRow(icon: Icons.location_on_rounded, label: vendor.city),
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
  List<AdminProduct> _products = [];
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;
  String _search = '';
  String _filter = 'All';
  int? _categoryId;
  String? _categoryName;

  static const _filterValues = {
    'In Stock': 'inStock',
    'Out of Stock': 'outOfStock',
    'Active': 'active',
    'Inactive': 'inactive',
  };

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
      final result = await _api.getVendorProducts(
        widget.vendorId,
        limit: 100,
        search: _search.isEmpty ? null : _search,
        filter: _filterValues[_filter],
        categoryId: _categoryId,
      );
      if (!mounted) return;
      setState(() {
        _products = result.items;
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
    _load();
  }

  void _clearCategory() {
    setState(() {
      _categoryId = null;
      _categoryName = null;
    });
    _load();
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
      setState(() => _products.removeWhere((p) => p.id == product.id));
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
                  onChanged: (v) {
                    setState(() => _search = v);
                    _load();
                  },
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
                onSelect: (f) {
                  setState(() => _filter = f);
                  _load();
                },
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
                  : _products.isEmpty
                      ? AdminEmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: _search.isNotEmpty ? 'No products found' : 'No products yet')
                      : RefreshIndicator(
                          color: kAdminPrimary,
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(AdminSpace.lg),
                            itemCount: _products.length,
                            separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                            itemBuilder: (ctx, i) {
                              final p = _products[i];
                              return _VendorProductCard(
                                product: p,
                                canWriteVendors: widget.canWriteVendors,
                                canWriteProducts: widget.canWriteProducts,
                                onToggle: () => _toggle(p),
                                onEdit: () => widget.onEdit(p),
                                onDelete: () => _deleteProduct(p),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

class _VendorProductCard extends StatelessWidget {
  final AdminProduct product;
  final bool canWriteVendors;
  final bool canWriteProducts;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _VendorProductCard({
    required this.product,
    required this.canWriteVendors,
    required this.canWriteProducts,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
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
                const SizedBox(height: 2),
                Text(product.sku, style: AdminText.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('₹${product.effectivePrice.toStringAsFixed(0)}', style: AdminText.price),
                    if (discount > 0) ...[
                      Text('₹${product.price.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11.5, color: kEyebrow, decoration: TextDecoration.lineThrough)),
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

// ─── Tab: Categories (platform-wide tree, shared with Global Categories) ────

class _CategoriesTab extends StatefulWidget {
  final int vendorId;
  final bool canWrite;
  final void Function(int? parentId) onAdd;
  final void Function(AdminCategory) onEdit;
  final void Function(AdminCategory) onDelete;
  const _CategoriesTab({
    super.key,
    required this.vendorId,
    required this.canWrite,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<_CategoriesTab> {
  final _api = AdminApiService();
  Map<int?, List<AdminCategory>> _byParent = {};
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  final List<AdminCategory> _stack = [];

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

  Future<void> _toggle(AdminCategory cat) async {
    final next = !cat.active;
    try {
      await _api.updateCategoryStatus(cat.id, next);
      if (!mounted) return;
      setState(() => cat.active = next);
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
          if (widget.canWrite)
            GestureDetector(
              onTap: () => widget.onAdd(atTopLevel ? null : _stack.last.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AdminSpace.md, vertical: 8),
                decoration: BoxDecoration(
                    color: kAdminPrimary, borderRadius: BorderRadius.circular(10)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.add_rounded, color: Colors.white, size: 15),
                  SizedBox(width: 4),
                  Text('Add',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ]),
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
                : _currentChildren.isEmpty
                    ? AdminEmptyState(icon: Icons.category_outlined, title: atTopLevel ? 'No categories yet' : 'No sub-categories here yet')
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
                                      Transform.scale(
                                        scale: 0.78,
                                        child: Switch.adaptive(
                                          value: cat.active,
                                          activeThumbColor: kAdminPrimary,
                                          onChanged: widget.canWrite ? (_) => _toggle(cat) : null,
                                        ),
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
                                      if (widget.canWrite) ...[
                                        AdminIconAction(icon: Icons.edit_outlined, color: kAdminPrimary, onTap: () => widget.onEdit(cat)),
                                        AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: () => widget.onDelete(cat)),
                                      ],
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
  List<AdminOrder> _orders = [];
  bool _loading = true;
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
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final result = await _api.getVendorOrders(
        widget.vendorId,
        limit: 100,
        status: _filterValues[_filter],
      );
      if (!mounted) return;
      setState(() {
        _orders = result.items;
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
                          padding: const EdgeInsets.all(AdminSpace.lg),
                          itemCount: _orders.length,
                          separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                          itemBuilder: (ctx, i) {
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
                                    Text('₹${o.grandTotal.toStringAsFixed(0)}', style: AdminText.price),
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
                        '${isCredit ? '+' : '-'}₹${t.amount.toStringAsFixed(0)}',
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
          Text('₹${effective.toStringAsFixed(0)} · ${product.categoryName}', style: AdminText.subtitle),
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
