import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../../vendor/models/vendor_models.dart'
    show VendorTransaction, VendorTransactionType,
         VendorTransactionStatus, kVendorTransactions;
import '../models/admin_models.dart';
import 'admin_categories_screen.dart' show AdminAddEditCategoryScreen;
import 'admin_order_detail_screen.dart';
import 'admin_product_form_screen.dart';

class AdminVendorDetailScreen extends StatefulWidget {
  final AdminVendor vendor;
  const AdminVendorDetailScreen({super.key, required this.vendor});

  @override
  State<AdminVendorDetailScreen> createState() => _AdminVendorDetailScreenState();
}

class _AdminVendorDetailScreenState extends State<AdminVendorDetailScreen>
    with SingleTickerProviderStateMixin {
  late AdminVendor _vendor;
  late TabController _tabController;
  late List<AdminCategory> _categories;
  late List<AdminProduct> _localVendorProducts;

  static const _tabs = ['Overview', 'Products', 'Categories', 'Orders', 'Transactions'];

  @override
  void initState() {
    super.initState();
    _vendor = widget.vendor;
    _tabController = TabController(length: _tabs.length, vsync: this);
    _categories = List.from(kAdminCategories);
    _localVendorProducts =
        kAdminProducts.where((p) => p.vendorName == _vendor.name).toList();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<AdminOrder> get _vendorOrders =>
      kAdminOrders.where((o) => o.vendorName == _vendor.name).toList();

  List<VendorTransaction> get _vendorTransactions => kVendorTransactions;

  String _fmt(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFFE85C4B) : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  void _toggleVendorActive() {
    setState(() => _vendor.active = !_vendor.active);
    _snack(_vendor.active ? '${_vendor.name} activated' : '${_vendor.name} suspended');
  }

  void _toggleProduct(AdminProduct p) {
    setState(() => p.active = !p.active);
    _snack(p.active ? '"${p.name}" activated' : '"${p.name}" deactivated');
  }

  void _toggleCategory(AdminCategory cat) {
    setState(() {
      final idx = _categories.indexWhere((c) => c.id == cat.id);
      if (idx >= 0) _categories[idx] = cat.copyWith(active: !cat.active);
    });
  }

  void _openProductForm({AdminProduct? product}) async {
    final result = await Navigator.push<AdminProduct>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminProductFormScreen(
          product: product,
          vendorName: _vendor.name,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        if (product == null) {
          _localVendorProducts.add(result);
          kAdminProducts.add(result);
        } else {
          final i = _localVendorProducts.indexWhere((x) => x.id == result.id);
          if (i >= 0) _localVendorProducts[i] = result;
          final gi = kAdminProducts.indexWhere((x) => x.id == result.id);
          if (gi >= 0) kAdminProducts[gi] = result;
        }
      });
      _snack(product == null ? '"${result.name}" added' : '"${result.name}" updated');
    }
  }

  void _openCategoryForm({AdminCategory? category}) async {
    final result = await Navigator.of(context, rootNavigator: true)
        .push<AdminCategory>(MaterialPageRoute(
      builder: (_) => AdminAddEditCategoryScreen(category: category),
    ));
    if (result != null && mounted) {
      setState(() {
        if (category == null) {
          _categories.insert(0, result);
          kAdminCategories.insert(0, result);
        } else {
          final i = _categories.indexWhere((c) => c.id == result.id);
          if (i >= 0) _categories[i] = result;
          final gi = kAdminCategories.indexWhere((c) => c.id == result.id);
          if (gi >= 0) kAdminCategories[gi] = result;
        }
      });
      _snack(category == null ? 'Category added' : 'Category updated');
    }
  }

  void _openOrderDetail(AdminOrder order) {
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => AdminOrderDetailScreen(order: order)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Text(
          _vendor.name,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: kInk),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          GestureDetector(
            onTap: _toggleVendorActive,
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _vendor.active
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
                      color: _vendor.active ? kAdminPrimary : const Color(0xFFE85C4B),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _vendor.active ? 'Active' : 'Suspended',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _vendor.active ? kAdminPrimary : const Color(0xFFE85C4B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        bottom: TabBar(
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
      body: TabBarView(
        controller: _tabController,
        children: [
          _OverviewTab(
            vendor: _vendor,
            products: _localVendorProducts,
            orders: _vendorOrders,
            fmt: _fmt,
            onOrderTap: _openOrderDetail,
          ),
          _ProductsTab(
            products: _localVendorProducts,
            onToggle: _toggleProduct,
            onAdd: () => _openProductForm(),
            onEdit: (p) => _openProductForm(product: p),
          ),
          _CategoriesTab(
            categories: _categories,
            onToggle: _toggleCategory,
            onAdd: () => _openCategoryForm(),
            onEdit: (cat) => _openCategoryForm(category: cat),
          ),
          _OrdersTab(
            orders: _vendorOrders,
            onTap: _openOrderDetail,
          ),
          _TransactionsTab(
            transactions: _vendorTransactions,
            fmt: _fmt,
          ),
        ],
      ),
    );
  }
}

// ─── Tab: Overview ───────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  final AdminVendor vendor;
  final List<AdminProduct> products;
  final List<AdminOrder> orders;
  final String Function(double) fmt;
  final void Function(AdminOrder) onOrderTap;
  const _OverviewTab({
    required this.vendor,
    required this.products,
    required this.orders,
    required this.fmt,
    required this.onOrderTap,
  });

  @override
  Widget build(BuildContext context) {
    final pending = orders.where((o) => o.status == AdminOrderStatus.pending).length;
    final completed = orders.where((o) => o.status == AdminOrderStatus.completed).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Vendor profile card
          _buildProfileCard(),
          const SizedBox(height: 16),

          // Stats
          _SectionLabel('Performance'),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _StatCard(icon: Icons.inventory_2_rounded, label: 'Products', value: '${vendor.products}', sub: '${products.where((p) => p.inStock).length} in stock', color: kAdminPrimary)),
            const SizedBox(width: 10),
            Expanded(child: _StatCard(icon: Icons.receipt_long_rounded, label: 'Orders', value: '${vendor.orders}', sub: '$pending pending', color: const Color(0xFFF59E0B))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _StatCard(icon: Icons.account_balance_wallet_rounded, label: 'Revenue', value: fmt(vendor.revenue), sub: 'All time', color: const Color(0xFF10B981))),
            const SizedBox(width: 10),
            Expanded(child: _StatCard(icon: Icons.check_circle_rounded, label: 'Completed', value: '$completed', sub: 'orders', color: const Color(0xFF6366F1))),
          ]),
          const SizedBox(height: 20),

          // Recent products
          if (products.isNotEmpty) ...[
            _SectionLabel('Products (${products.length})'),
            const SizedBox(height: 10),
            ...products.take(3).map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _MiniProductCard(product: p),
                )),
            const SizedBox(height: 20),
          ],

          // Recent orders
          if (orders.isNotEmpty) ...[
            _SectionLabel('Recent Orders'),
            const SizedBox(height: 10),
            ...orders.take(4).map((o) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => onOrderTap(o),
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

          if (products.isEmpty && orders.isEmpty)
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
  final List<AdminProduct> products;
  final void Function(AdminProduct) onToggle;
  final VoidCallback onAdd;
  final void Function(AdminProduct) onEdit;
  const _ProductsTab({
    required this.products,
    required this.onToggle,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  State<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<_ProductsTab> {
  String _search = '';
  String _filter = 'All';

  List<AdminProduct> get _filtered {
    var list = widget.products;
    if (_search.isNotEmpty) {
      list = list
          .where((p) =>
              p.name.toLowerCase().contains(_search.toLowerCase()) ||
              p.sku.toLowerCase().contains(_search.toLowerCase()))
          .toList();
    }
    if (_filter == 'In Stock') list = list.where((p) => p.inStock).toList();
    if (_filter == 'Out of Stock') list = list.where((p) => !p.inStock).toList();
    if (_filter == 'Active') list = list.where((p) => p.active).toList();
    if (_filter == 'Inactive') list = list.where((p) => !p.active).toList();
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final products = _filtered;
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(children: [
            Row(children: [
              Expanded(child: _SearchBar(
                  hint: 'Search products or SKU…',
                  onChanged: (v) => setState(() => _search = v))),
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
              onSelect: (f) => setState(() => _filter = f),
            ),
          ]),
        ),
        Expanded(
          child: products.isEmpty
              ? _EmptyState(
                  icon: Icons.inventory_2_rounded,
                  label: _search.isNotEmpty ? 'No products found' : 'No products')
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: products.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final p = products[i];
                    return _ProductCard(
                      product: p,
                      onToggle: () {
                        widget.onToggle(p);
                        setState(() {});
                      },
                      onEdit: () => widget.onEdit(p),
                    );
                  },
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
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
                color: kPillBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kCardBorder)),
            alignment: Alignment.center,
            child: const Icon(Icons.inventory_2_rounded, size: 28, color: kEyebrow),
          ),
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

// ─── Tab: Categories ─────────────────────────────────────────────────────────

class _CategoriesTab extends StatelessWidget {
  final List<AdminCategory> categories;
  final void Function(AdminCategory) onToggle;
  final VoidCallback onAdd;
  final void Function(AdminCategory) onEdit;
  const _CategoriesTab({
    required this.categories,
    required this.onToggle,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          const Text('Categories',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk)),
          const Spacer(),
          GestureDetector(
            onTap: onAdd,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                  color: kAdminPrimary, borderRadius: BorderRadius.circular(10)),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.add_rounded, color: Colors.white, size: 15),
                SizedBox(width: 4),
                Text('Add Category',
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
        child: categories.isEmpty
            ? const _EmptyState(icon: Icons.category_rounded, label: 'No categories')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final cat = categories[i];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kCardBorder)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(
                              color: kAdminPrimary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12)),
                          alignment: Alignment.center,
                          child: const Icon(Icons.category_rounded, size: 22, color: kAdminPrimary),
                        ),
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
                            onChanged: (_) => onToggle(cat),
                          ),
                        ]),
                      ]),
                      if (cat.description != null && cat.description!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(cat.description!,
                            style: const TextStyle(fontSize: 11, color: kMuted),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                      ],
                      const SizedBox(height: 8),
                      Row(children: [
                        _MiniPill(
                            icon: Icons.inventory_2_outlined,
                            label: '${cat.productCount} products'),
                        const Spacer(),
                        OutlinedButton.icon(
                          onPressed: () => onEdit(cat),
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
                      ]),
                    ]),
                  );
                },
              ),
      ),
    ]);
  }
}

// ─── Tab: Orders ─────────────────────────────────────────────────────────────

class _OrdersTab extends StatefulWidget {
  final List<AdminOrder> orders;
  final void Function(AdminOrder) onTap;
  const _OrdersTab({required this.orders, required this.onTap});

  @override
  State<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<_OrdersTab> {
  String _filter = 'All';

  List<AdminOrder> get _filtered {
    if (_filter == 'All') return widget.orders;
    final map = {
      'Pending': AdminOrderStatus.pending,
      'Processing': AdminOrderStatus.processing,
      'Shipped': AdminOrderStatus.shipped,
      'Completed': AdminOrderStatus.completed,
      'Cancelled': AdminOrderStatus.cancelled,
    };
    return widget.orders.where((o) => o.status == map[_filter]).toList();
  }

  @override
  Widget build(BuildContext context) {
    final orders = _filtered;
    return Column(children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: _FilterRow(
          filters: const ['All', 'Pending', 'Processing', 'Shipped', 'Completed', 'Cancelled'],
          selected: _filter,
          onSelect: (f) => setState(() => _filter = f),
        ),
      ),
      Expanded(
        child: orders.isEmpty
            ? const _EmptyState(icon: Icons.receipt_long_rounded, label: 'No orders')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: orders.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final o = orders[i];
                  return InkWell(
                    onTap: () => widget.onTap(o),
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
    ]);
  }
}

// ─── Tab: Transactions ───────────────────────────────────────────────────────

class _TransactionsTab extends StatelessWidget {
  final List<VendorTransaction> transactions;
  final String Function(double) fmt;
  const _TransactionsTab({required this.transactions, required this.fmt});

  @override
  Widget build(BuildContext context) {
    final settled = transactions
        .where((t) =>
            t.type == VendorTransactionType.credit &&
            t.status == VendorTransactionStatus.settled)
        .fold(0.0, (s, t) => s + t.amount);
    final pending = transactions
        .where((t) =>
            t.type == VendorTransactionType.credit &&
            t.status == VendorTransactionStatus.pending)
        .fold(0.0, (s, t) => s + t.amount);
    final refunds = transactions
        .where((t) => t.type == VendorTransactionType.debit)
        .fold(0.0, (s, t) => s + t.amount);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Row(children: [
            Expanded(
                child: _TxSummaryCard(
                    label: 'Settled',
                    value: fmt(settled),
                    color: const Color(0xFF10B981),
                    icon: Icons.check_circle_rounded)),
            const SizedBox(width: 10),
            Expanded(
                child: _TxSummaryCard(
                    label: 'Pending',
                    value: fmt(pending),
                    color: const Color(0xFFF59E0B),
                    icon: Icons.schedule_rounded)),
        ]),
        const SizedBox(height: 10),
        _TxSummaryCard(
            label: 'Total Refunds',
            value: fmt(refunds),
            color: const Color(0xFFE85C4B),
            icon: Icons.reply_rounded,
            wide: true),
        const SizedBox(height: 20),
        const Text('Transaction History',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: kInk)),
        const SizedBox(height: 12),
        ...transactions.map((t) {
          final isCredit = t.type == VendorTransactionType.credit;
          final Color statusColor;
          final String statusLabel;
          switch (t.status) {
            case VendorTransactionStatus.settled:
              statusColor = const Color(0xFF10B981);
              statusLabel = 'Settled';
            case VendorTransactionStatus.pending:
              statusColor = const Color(0xFFF59E0B);
              statusLabel = 'Pending';
            case VendorTransactionStatus.failed:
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
  final AdminProduct product;
  const _MiniProductCard({required this.product});

  @override
  Widget build(BuildContext context) => Container(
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
            Text('₹${product.effectivePrice.toStringAsFixed(0)}  ·  ${product.categoryName}',
                style: const TextStyle(fontSize: 11, color: kMuted)),
          ])),
          _StockBadge(inStock: product.inStock),
        ]),
      );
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
