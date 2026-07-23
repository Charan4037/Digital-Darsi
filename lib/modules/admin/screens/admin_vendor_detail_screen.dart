import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';
import 'admin_categories_screen.dart' show AdminAddEditCategoryScreen, CategoryThumb, groupByParent;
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

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _load();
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
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFFE85C4B) : kAdminPrimary,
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Category', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Delete "${category.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE85C4B), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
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
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Text(
          vendor?.name ?? 'Vendor',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: kInk),
          overflow: TextOverflow.ellipsis,
        ),
        actions: vendor == null
            ? null
            : [
                GestureDetector(
                  onTap: _toggleVendorActive,
                  child: Container(
                    margin: const EdgeInsets.only(right: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: vendor.active
                          ? kAdminPrimary.withValues(alpha: 0.1)
                          : const Color(0xFFE85C4B).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: vendor.active ? kAdminPrimary : const Color(0xFFE85C4B),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          vendor.active ? 'Active' : 'Suspended',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: vendor.active ? kAdminPrimary : const Color(0xFFE85C4B),
                          ),
                        ),
                      ],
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
          : _error != null
              ? _ErrorState(message: _error!, onRetry: _load)
              : vendor == null
                  ? const SizedBox.shrink()
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _OverviewTab(vendor: vendor, onOrderTap: _openOrderDetail),
                        _ProductsTab(
                          key: ValueKey('products-$_productsTick'),
                          vendorId: widget.vendorId,
                          onAdd: () => _openProductForm(),
                          onEdit: (p) => _openProductForm(product: p),
                        ),
                        _CategoriesTab(
                          key: ValueKey('categories-$_categoriesTick'),
                          vendorId: widget.vendorId,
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
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildProfileCard(),
          const SizedBox(height: 16),
          _SectionLabel('Performance'),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _StatCard(icon: Icons.inventory_2_rounded, label: 'Products', value: '${stats.totalProducts}', sub: '${stats.inStockProducts} in stock', color: kAdminPrimary)),
            const SizedBox(width: 10),
            Expanded(child: _StatCard(icon: Icons.receipt_long_rounded, label: 'Orders', value: '${stats.totalOrders}', sub: '${stats.pendingOrders} pending', color: const Color(0xFFF59E0B))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _StatCard(icon: Icons.account_balance_wallet_rounded, label: 'Revenue', value: _fmtMoney(stats.totalRevenue), sub: 'All time', color: const Color(0xFF10B981))),
            const SizedBox(width: 10),
            Expanded(child: _StatCard(icon: Icons.check_circle_rounded, label: 'Completed', value: '${stats.completedOrders}', sub: 'orders', color: const Color(0xFF6366F1))),
          ]),
          const SizedBox(height: 20),
          if (vendor.recentProducts.isNotEmpty) ...[
            _SectionLabel('Recent Products'),
            const SizedBox(height: 10),
            ...vendor.recentProducts.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _MiniProductCard(product: p),
                )),
            const SizedBox(height: 20),
          ],
          if (vendor.recentOrders.isNotEmpty) ...[
            _SectionLabel('Recent Orders'),
            const SizedBox(height: 10),
            ...vendor.recentOrders.map((o) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => onOrderTap(o.id),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: kCardBorder)),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Text(o.incrementId,
                                  style: const TextStyle(
                                      fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
                              const SizedBox(width: 8),
                              _StatusChip(status: o.status),
                            ]),
                            const SizedBox(height: 3),
                            Text(o.customerName,
                                style: const TextStyle(fontSize: 11, color: kMuted)),
                          ]),
                        ),
                        Text('₹${o.grandTotal.toStringAsFixed(0)}',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w900, color: kInk)),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded, size: 16, color: kEyebrow),
                      ]),
                    ),
                  ),
                )),
          ],
          if (vendor.recentProducts.isEmpty && vendor.recentOrders.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(children: [
                  Icon(Icons.storefront_rounded, size: 56, color: kEyebrow.withValues(alpha: 0.3)),
                  const SizedBox(height: 12),
                  const Text('No activity yet for this vendor',
                      style: TextStyle(fontSize: 14, color: kMuted)),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProfileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4338CA), Color(0xFF6366F1)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: kAdminPrimary.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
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
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: const Icon(Icons.storefront_rounded, size: 26, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(vendor.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white),
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Row(children: [
                  const Icon(Icons.star_rounded, size: 13, color: Colors.amber),
                  const SizedBox(width: 3),
                  Text('${vendor.rating}',
                      style: const TextStyle(fontSize: 12, color: Colors.white70)),
                ]),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20)),
              child: Text(vendor.active ? 'Active' : 'Suspended',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ]),
          const SizedBox(height: 14),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: 12),
          _InfoRow(icon: Icons.email_outlined, label: vendor.email),
          const SizedBox(height: 6),
          _InfoRow(icon: Icons.phone_rounded, label: vendor.phone),
          const SizedBox(height: 6),
          _InfoRow(icon: Icons.location_on_rounded, label: vendor.city),
          const SizedBox(height: 6),
          _InfoRow(icon: Icons.calendar_today_rounded, label: 'Since ${vendor.joinedAt.year}'),
        ],
      ),
    );
  }
}

// ─── Tab: Products ───────────────────────────────────────────────────────────

class _ProductsTab extends StatefulWidget {
  final int vendorId;
  final VoidCallback onAdd;
  final void Function(AdminProduct) onEdit;
  const _ProductsTab({super.key, required this.vendorId, required this.onAdd, required this.onEdit});

  @override
  State<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<_ProductsTab> {
  final _api = AdminApiService();
  List<AdminProduct> _products = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  String _filter = 'All';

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
    });
    try {
      final result = await _api.getVendorProducts(
        widget.vendorId,
        limit: 100,
        search: _search.isEmpty ? null : _search,
        filter: _filterValues[_filter],
      );
      if (!mounted) return;
      setState(() {
        _products = result.items;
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
        backgroundColor: const Color(0xFFE85C4B),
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
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(children: [
            Row(children: [
              Expanded(child: _SearchBar(
                  hint: 'Search products or SKU…',
                  onChanged: (v) {
                    setState(() => _search = v);
                    _load();
                  })),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: widget.onAdd,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                      color: kAdminPrimary,
                      borderRadius: BorderRadius.circular(12)),
                  alignment: Alignment.center,
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add_rounded, color: Colors.white, size: 16),
                    SizedBox(width: 4),
                    Text('Add', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            _FilterRow(
              filters: const ['All', 'In Stock', 'Out of Stock', 'Active', 'Inactive'],
              selected: _filter,
              onSelect: (f) {
                setState(() => _filter = f);
                _load();
              },
            ),
          ]),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
              : _error != null
                  ? _ErrorState(message: _error!, onRetry: _load)
                  : _products.isEmpty
                      ? _EmptyState(
                          icon: Icons.inventory_2_rounded,
                          label: _search.isNotEmpty ? 'No products found' : 'No products')
                      : RefreshIndicator(
                          color: kAdminPrimary,
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _products.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (ctx, i) {
                              final p = _products[i];
                              return _ProductCard(
                                product: p,
                                onToggle: () => _toggle(p),
                                onEdit: () => widget.onEdit(p),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  final AdminProduct product;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  const _ProductCard({required this.product, required this.onToggle, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final discount = product.discountPercent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kCardBorder)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProductThumb(imageUrl: product.imageUrl, size: 64),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(product.name,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800, color: kInk),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 6),
                _StockBadge(inStock: product.inStock),
              ]),
              const SizedBox(height: 3),
              Text(product.sku, style: const TextStyle(fontSize: 11, color: kEyebrow)),
              const SizedBox(height: 4),
              Row(children: [
                Text('₹${product.effectivePrice.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w900, color: kInk)),
                if (discount > 0) ...[
                  const SizedBox(width: 5),
                  Text('₹${product.price.toStringAsFixed(0)}',
                      style: const TextStyle(
                          fontSize: 11,
                          color: kEyebrow,
                          decoration: TextDecoration.lineThrough)),
                  const SizedBox(width: 4),
                  _DiscountBadge(pct: discount),
                ],
                if (product.variantCount > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(6), border: Border.all(color: kCardBorder)),
                    child: Text('${product.variantCount} variants', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kMuted)),
                  ),
                ],
              ]),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _MiniPill(icon: Icons.category_rounded, label: product.categoryName),
                  _MiniPill(icon: Icons.layers_rounded, label: 'Qty: ${product.stockQty}'),
                  if (product.reviewsCount > 0)
                    _MiniPill(
                        icon: Icons.star_rounded,
                        label: '${product.avgRating} (${product.reviewsCount})'),
                ],
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onToggle,
                    icon: Icon(
                        product.active
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 13),
                    label: Text(product.active ? 'Deactivate' : 'Activate',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: product.active ? kEyebrow : kAdminPrimary,
                      side: BorderSide(color: product.active ? kCardBorder : kAdminPrimary),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_rounded, size: 13),
                  label: const Text('Edit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kAdminPrimary,
                    side: const BorderSide(color: kAdminPrimary),
                    padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ]),
            ]),
          ),
        ],
      ),
    );
  }
}

// ─── Tab: Categories (platform-wide tree, shared with Global Categories) ────

class _CategoriesTab extends StatefulWidget {
  final int vendorId;
  final void Function(int? parentId) onAdd;
  final void Function(AdminCategory) onEdit;
  final void Function(AdminCategory) onDelete;
  const _CategoriesTab({super.key, required this.vendorId, required this.onAdd, required this.onEdit, required this.onDelete});

  @override
  State<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<_CategoriesTab> {
  final _api = AdminApiService();
  Map<int?, List<AdminCategory>> _byParent = {};
  bool _loading = true;
  String? _error;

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
        backgroundColor: const Color(0xFFE85C4B),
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          if (!atTopLevel)
            InkWell(
              onTap: () => setState(() => _stack.removeLast()),
              child: const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Icon(Icons.arrow_back_rounded, size: 18, color: kInk),
              ),
            ),
          Expanded(
            child: Text(atTopLevel ? 'Categories' : _stack.last.name,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk),
                overflow: TextOverflow.ellipsis),
          ),
          GestureDetector(
            onTap: () => widget.onAdd(atTopLevel ? null : _stack.last.id),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
            : _error != null
                ? _ErrorState(message: _error!, onRetry: _load)
                : _currentChildren.isEmpty
                    ? _EmptyState(icon: Icons.category_rounded, label: atTopLevel ? 'No categories' : 'No sub-categories here yet')
                    : RefreshIndicator(
                        color: kAdminPrimary,
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _currentChildren.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (ctx, i) {
                            final cat = _currentChildren[i];
                            final hasKids = _hasChildren(cat);
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: kCardBorder)),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                InkWell(
                                  onTap: hasKids ? () => setState(() => _stack.add(cat)) : null,
                                  child: Row(children: [
                                    CategoryThumb(url: cat.logoUrl, size: 44),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(cat.name,
                                            style: const TextStyle(
                                                fontSize: 14, fontWeight: FontWeight.w800, color: kInk)),
                                        const SizedBox(height: 3),
                                        Text(cat.slug,
                                            style: const TextStyle(fontSize: 11, color: kEyebrow)),
                                      ]),
                                    ),
                                    if (hasKids) const Icon(Icons.chevron_right_rounded, color: kEyebrow),
                                    Column(children: [
                                      Text(
                                        cat.active ? 'Active' : 'Off',
                                        style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: cat.active ? const Color(0xFF10B981) : kEyebrow),
                                      ),
                                      Switch.adaptive(
                                        value: cat.active,
                                        activeThumbColor: kAdminPrimary,
                                        onChanged: (_) => _toggle(cat),
                                      ),
                                    ]),
                                  ]),
                                ),
                                if (cat.description != null && cat.description!.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(stripHtmlPreview(cat.description!),
                                      style: const TextStyle(fontSize: 11, color: kMuted),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis),
                                ],
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    _MiniPill(
                                        icon: Icons.inventory_2_outlined,
                                        label: '${cat.productCount} products'),
                                    if (hasKids)
                                      _MiniPill(
                                          icon: Icons.account_tree_outlined,
                                          label: '${(_byParent[cat.id] ?? const []).length} sub-categories'),
                                    OutlinedButton.icon(
                                      onPressed: () => widget.onEdit(cat),
                                      icon: const Icon(Icons.edit_rounded, size: 13),
                                      label: const Text('Edit',
                                          style: TextStyle(
                                              fontSize: 12, fontWeight: FontWeight.w700)),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: kAdminPrimary,
                                        side: const BorderSide(color: kAdminPrimary),
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 7, horizontal: 14),
                                        shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () => widget.onDelete(cat),
                                      icon: const Icon(Icons.delete_outline_rounded, size: 13),
                                      label: const Text('Delete',
                                          style: TextStyle(
                                              fontSize: 12, fontWeight: FontWeight.w700)),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFFE85C4B),
                                        side: const BorderSide(color: Color(0xFFE85C4B)),
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 7, horizontal: 14),
                                        shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ],
                                ),
                              ]),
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
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: _FilterRow(
          filters: const ['All', 'Pending', 'Processing', 'Shipped', 'Completed', 'Cancelled'],
          selected: _filter,
          onSelect: (f) {
            setState(() => _filter = f);
            _load();
          },
        ),
      ),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
            : _error != null
                ? _ErrorState(message: _error!, onRetry: _load)
                : _orders.isEmpty
                    ? const _EmptyState(icon: Icons.receipt_long_rounded, label: 'No orders')
                    : RefreshIndicator(
                        color: kAdminPrimary,
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _orders.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (ctx, i) {
                            final o = _orders[i];
                            return InkWell(
                              onTap: () => widget.onTap(o.id),
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: kCardBorder)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Text(o.incrementId,
                                        style: const TextStyle(
                                            fontSize: 14, fontWeight: FontWeight.w900, color: kInk)),
                                    const SizedBox(width: 8),
                                    _StatusChip(status: o.status),
                                    const Spacer(),
                                    Text('₹${o.grandTotal.toStringAsFixed(0)}',
                                        style: const TextStyle(
                                            fontSize: 14, fontWeight: FontWeight.w900, color: kInk)),
                                  ]),
                                  const SizedBox(height: 6),
                                  Row(children: [
                                    const Icon(Icons.person_rounded, size: 13, color: kEyebrow),
                                    const SizedBox(width: 4),
                                    Expanded(
                                        child: Text(o.customerName,
                                            style: const TextStyle(fontSize: 12, color: kMuted))),
                                  ]),
                                  const SizedBox(height: 6),
                                  Wrap(spacing: 6, runSpacing: 4, children: [
                                    _MiniPill(
                                        icon: Icons.shopping_bag_outlined,
                                        label: '${o.itemsCount} items'),
                                    _MiniPill(icon: Icons.payment_rounded, label: o.paymentMethod),
                                    _MiniPill(
                                        icon: Icons.calendar_today_rounded,
                                        label:
                                            '${o.placedAt.day}/${o.placedAt.month}/${o.placedAt.year}'),
                                  ]),
                                ]),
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
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: kAdminPrimary));
    if (_error != null) return _ErrorState(message: _error!, onRetry: _load);

    return RefreshIndicator(
      color: kAdminPrimary,
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                  child: _TxSummaryCard(
                      label: 'Settled',
                      value: _fmtMoney(_summary.totalSettled),
                      color: const Color(0xFF10B981),
                      icon: Icons.check_circle_rounded)),
              const SizedBox(width: 10),
              Expanded(
                  child: _TxSummaryCard(
                      label: 'Pending',
                      value: _fmtMoney(_summary.totalPending),
                      color: const Color(0xFFF59E0B),
                      icon: Icons.schedule_rounded)),
            ]),
            const SizedBox(height: 10),
            _TxSummaryCard(
                label: 'Total Refunds',
                value: _fmtMoney(_summary.totalRefunds),
                color: const Color(0xFFE85C4B),
                icon: Icons.reply_rounded,
                wide: true),
            const SizedBox(height: 20),
            const Text('Transaction History',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: kInk)),
            const SizedBox(height: 12),
            if (_transactions.isEmpty)
              const _EmptyState(icon: Icons.account_balance_wallet_rounded, label: 'No transactions yet'),
            ..._transactions.map((t) {
              final isCredit = t.isCredit;
              final Color statusColor;
              final String statusLabel;
              switch (t.status) {
                case 'settled':
                  statusColor = const Color(0xFF10B981);
                  statusLabel = 'Settled';
                case 'pending':
                  statusColor = const Color(0xFFF59E0B);
                  statusLabel = 'Pending';
                default:
                  statusColor = const Color(0xFFE85C4B);
                  statusLabel = 'Failed';
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: kCardBorder)),
                  child: Row(children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: isCredit
                            ? const Color(0xFF10B981).withValues(alpha: 0.1)
                            : const Color(0xFFE85C4B).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                        color: isCredit ? const Color(0xFF10B981) : const Color(0xFFE85C4B),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.orderId,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
                        const SizedBox(height: 3),
                        Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(5)),
                            child: Text(statusLabel,
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: statusColor)),
                          ),
                          if (t.note != null) ...[
                            const SizedBox(width: 6),
                            Expanded(
                                child: Text(t.note!,
                                    style: const TextStyle(fontSize: 11, color: kMuted),
                                    overflow: TextOverflow.ellipsis)),
                          ],
                        ]),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(
                        '${isCredit ? '+' : '-'}₹${t.amount.toStringAsFixed(0)}',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color:
                                isCredit ? const Color(0xFF10B981) : const Color(0xFFE85C4B)),
                      ),
                      const SizedBox(height: 3),
                      Text('${t.date.day}/${t.date.month}/${t.date.year}',
                          style: const TextStyle(fontSize: 11, color: kEyebrow)),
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
        const SizedBox(width: 6),
        Flexible(
            child: Text(label,
                style: const TextStyle(
                    fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w500),
                overflow: TextOverflow.ellipsis)),
      ]);
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel(this.label);

  @override
  Widget build(BuildContext context) =>
      Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: kInk));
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
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kCardBorder)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 36,
            height: 36,
            decoration:
                BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(height: 10),
          Text(value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
          Text(label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
          Text(sub, style: const TextStyle(fontSize: 11, color: kMuted)),
        ]),
      );
}

class _MiniProductCard extends StatelessWidget {
  final AdminRecentProduct product;
  const _MiniProductCard({required this.product});

  @override
  Widget build(BuildContext context) {
    final effective = product.specialPrice ?? product.price;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kCardBorder)),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration:
              BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(10)),
          alignment: Alignment.center,
          child: const Icon(Icons.inventory_2_rounded, size: 22, color: kEyebrow),
        ),
        const SizedBox(width: 10),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(product.name,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('₹${effective.toStringAsFixed(0)}  ·  ${product.categoryName}',
              style: const TextStyle(fontSize: 11, color: kMuted)),
        ])),
        _StockBadge(inStock: product.inStock),
      ]),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final AdminOrderStatus status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
            color: status.color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6)),
        child: Text(status.label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: status.color)),
      );
}

class _StockBadge extends StatelessWidget {
  final bool inStock;
  const _StockBadge({required this.inStock});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: inStock
              ? const Color(0xFF10B981).withValues(alpha: 0.1)
              : const Color(0xFFE85C4B).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(inStock ? 'In Stock' : 'Out',
            style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: inStock ? const Color(0xFF10B981) : const Color(0xFFE85C4B))),
      );
}

class _DiscountBadge extends StatelessWidget {
  final int pct;
  const _DiscountBadge({required this.pct});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
            color: const Color(0xFF10B981).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(4)),
        child: Text('$pct% off',
            style: const TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF10B981))),
      );
}

class _MiniPill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _MiniPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration:
            BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 11, color: kEyebrow),
          const SizedBox(width: 3),
          Text(label,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kMuted)),
        ]),
      );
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
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.2))),
        child: wide
            ? Row(children: [
                Icon(icon, color: color, size: 26),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(value,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color)),
                  Text(label,
                      style: const TextStyle(fontSize: 12, color: kMuted, fontWeight: FontWeight.w600)),
                ]),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(height: 8),
                Text(value,
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w900, color: color)),
                const SizedBox(height: 2),
                Text(label,
                    style: const TextStyle(
                        fontSize: 11, color: kMuted, fontWeight: FontWeight.w600)),
              ]),
      );
}

class _SearchBar extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  const _SearchBar({required this.hint, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        height: 44,
        decoration: BoxDecoration(
            color: kPillBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kCardBorder)),
        child: TextField(
          onChanged: onChanged,
          style: const TextStyle(fontSize: 14, color: kInk),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 13, color: kEyebrow),
            prefixIcon: const Icon(Icons.search_rounded, color: kEyebrow, size: 20),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      );
}

class _FilterRow extends StatelessWidget {
  final List<String> filters;
  final String selected;
  final ValueChanged<String> onSelect;
  const _FilterRow({required this.filters, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: filters.map((f) {
            final sel = f == selected;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => onSelect(f),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: sel ? kAdminPrimary : kPillBg,
                    borderRadius: BorderRadius.circular(20),
                    border: sel ? null : Border.all(color: kCardBorder),
                  ),
                  child: Text(f,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: sel ? Colors.white : kMuted)),
                ),
              ),
            );
          }).toList(),
        ),
      );
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String label;
  const _EmptyState({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 56, color: kEyebrow.withValues(alpha: 0.3)),
          const SizedBox(height: 12),
          Text(label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kMuted)),
        ]),
      );
}

class _ProductThumb extends StatelessWidget {
  final String? imageUrl;
  final double size;
  const _ProductThumb({required this.imageUrl, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: kCardBorder)),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: (imageUrl == null || imageUrl!.isEmpty)
          ? Icon(Icons.inventory_2_rounded, size: size * 0.42, color: kEyebrow)
          : Image.network(
              imageUrl!,
              fit: BoxFit.cover,
              loadingBuilder: (ctx, child, progress) => progress == null
                  ? child
                  : Icon(Icons.inventory_2_rounded, size: size * 0.42, color: kEyebrow),
              errorBuilder: (ctx, error, stack) => Icon(Icons.broken_image_rounded, size: size * 0.42, color: kEyebrow),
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
