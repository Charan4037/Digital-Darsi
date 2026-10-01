import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import 'admin_categories_screen.dart' show showCategoryPicker;
import 'admin_product_form_screen.dart';
import 'admin_product_import_export_screen.dart';
import 'admin_vendors_screen.dart' show showVendorPicker;

class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key});

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  final _api = AdminApiService();
  List<AdminProduct> _products = [];
  AdminPageMeta _meta = AdminPageMeta.empty;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _accessDenied = false;
  String _search = '';
  String _filter = 'All';
  Timer? _debounce;

  List<AdminCategory> _categories = [];
  int? _categoryId;
  String? _categoryName;
  String? _vendorName;

  // Fail-closed: Add/Edit/Delete affordances stay hidden until the server
  // confirms write access — same convention as the dashboard's Roles tile
  // and the product form screen. The backend remains the sole enforcer.
  bool _canWrite = false;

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
    _api.getCategories().then((v) {
      if (mounted) setState(() => _categories = v);
    }).catchError((_) {});
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['global_products']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
        _accessDenied = false;
      }
    });
    try {
      final page = append ? _meta.currentPage + 1 : 1;
      final result = await _api.getProducts(
        page: page,
        search: _search.isEmpty ? null : _search,
        filter: _filterValues[_filter],
        categoryId: _categoryId,
        vendorName: _vendorName,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() {
        _products = append ? [..._products, ...result.items] : result.items;
        _meta = result.meta;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accessDenied = e is AdminAccessDeniedException;
        _error = e.toString();
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _onSearchChanged(String v) {
    _search = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _pickCategory() async {
    final result = await showCategoryPicker(
      context,
      categories: _categories,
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

  Future<void> _pickVendor() async {
    // Re-fetch scoped to the active category filter (if any) and the admin's
    // currently selected area(s) every time the picker opens, rather than
    // reusing the unscoped list loaded at startup — so this only ever offers
    // vendors that actually sell in the picked category and serve the
    // selected area(s), instead of every vendor system-wide.
    List<AdminVendorOption> vendors;
    try {
      vendors = await _api.getVendorOptions(
        categoryId: _categoryId,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), color: kDanger);
      return;
    }
    if (!mounted) return;
    final result = await showVendorPicker(context, vendors: vendors, currentName: _vendorName);
    if (result == null) return;
    setState(() => _vendorName = result);
    _load();
  }

  void _clearVendor() {
    setState(() => _vendorName = null);
    _load();
  }

  void _snack(String msg, {Color color = kAdminPrimary}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  Future<void> _toggleActive(AdminProduct product) async {
    final next = !product.active;
    try {
      await _api.updateProductStatus(product.id, next);
      if (!mounted) return;
      setState(() => product.active = next);
      _snack(next ? '"${product.name}" activated' : '"${product.name}" deactivated');
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), color: kDanger);
    }
  }

  void _openProductForm({AdminProduct? product}) async {
    final result = await Navigator.push<AdminProduct>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminProductFormScreen(product: product),
      ),
    );
    if (result != null && mounted) {
      _load();
      _snack(product == null ? '"${result.name}" added' : '"${result.name}" updated');
    }
  }

  void _deleteProduct(AdminProduct product) async {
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
      _snack('Product removed', color: kDanger);
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), color: kDanger);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        'All Products',
        actions: [
          IconButton(
            tooltip: 'Import / Export',
            icon: const Icon(Icons.import_export_rounded, color: kAdminPrimary),
            onPressed: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(builder: (_) => const AdminProductImportExportScreen()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: AdminSpace.lg),
            child: Center(
              child: Text('${_meta.total} total', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kAdminPrimary)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(AdminSpace.lg, 0, AdminSpace.lg, AdminSpace.md),
            child: Column(
              children: [
                AdminSearchField(hint: 'Search products, vendor or SKU…', onChanged: _onSearchChanged),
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdminFilterPickerChip(
                        icon: Icons.category_outlined,
                        placeholder: 'Category',
                        value: _categoryName,
                        onTap: _pickCategory,
                        onClear: _clearCategory,
                      ),
                      const SizedBox(width: 8),
                      AdminFilterPickerChip(
                        icon: Icons.storefront_outlined,
                        placeholder: 'Vendor',
                        value: _vendorName,
                        onTap: _pickVendor,
                        onClear: _clearVendor,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
                : _accessDenied
                    ? AdminAccessDeniedState(onRefresh: _load)
                    : _error != null
                    ? AdminErrorState(message: _error!, onRetry: _load)
                    : _products.isEmpty
                        ? const AdminEmptyState(icon: Icons.inventory_2_outlined, title: 'No products found')
                        : RefreshIndicator(
                            color: kAdminPrimary,
                            onRefresh: _load,
                            child: NotificationListener<ScrollNotification>(
                              onNotification: (n) {
                                if (!_loadingMore &&
                                    _meta.hasMore &&
                                    n.metrics.pixels > n.metrics.maxScrollExtent - 200) {
                                  _load(append: true);
                                }
                                return false;
                              },
                              child: ListView.separated(
                                // 100 alone assumes no system nav inset — on
                                // gesture-nav devices that inset stacks on top
                                // of the FAB's own height, leaving the last
                                // card partly hidden behind it.
                                padding: EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, 100 + MediaQuery.of(context).padding.bottom),
                                itemCount: _products.length + (_loadingMore ? 1 : 0),
                                separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                                itemBuilder: (ctx, i) {
                                  if (i >= _products.length) {
                                    return const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 16),
                                      child: Center(child: CircularProgressIndicator(color: kAdminPrimary)),
                                    );
                                  }
                                  final p = _products[i];
                                  return _ProductCard(
                                    product: p,
                                    canWrite: _canWrite,
                                    onToggle: () => _toggleActive(p),
                                    onEdit: () => _openProductForm(product: p),
                                    onDelete: () => _deleteProduct(p),
                                  );
                                },
                              ),
                            ),
                          ),
          ),
        ],
      ),
      floatingActionButton: !_canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openProductForm(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              elevation: 2,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Product', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final AdminProduct product;
  final bool canWrite;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ProductCard({required this.product, required this.canWrite, required this.onToggle, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final discount = product.discountPercent;
    return AdminCard(
      onTap: onEdit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminThumb(url: product.imageUrl, size: 68, fallbackIcon: Icons.inventory_2_rounded),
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
                        onChanged: canWrite ? (_) => onToggle() : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${product.sku} · ${product.vendorName}',
                  style: AdminText.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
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
                    if (product.variantCount > 0)
                      Text('${product.variantCount} variants', style: AdminText.caption),
                  ],
                ),
              ],
            ),
          ),
          if (canWrite)
            Column(
              children: [
                AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: onDelete),
              ],
            ),
        ],
      ),
    );
  }
}
