import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';
import 'admin_product_form_screen.dart';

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
  String _search = '';
  String _filter = 'All';
  Timer? _debounce;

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
      }
    });
    try {
      final page = append ? _meta.currentPage + 1 : 1;
      final result = await _api.getProducts(
        page: page,
        search: _search.isEmpty ? null : _search,
        filter: _filterValues[_filter],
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
      _snack(e.toString().replaceFirst('Exception: ', ''), color: const Color(0xFFE85C4B));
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove Product', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Remove "${product.name}" from the platform?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE85C4B), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await _api.deleteProduct(product.id);
      if (!mounted) return;
      setState(() => _products.removeWhere((p) => p.id == product.id));
      _snack('Product removed', color: const Color(0xFFE85C4B));
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceFirst('Exception: ', ''), color: const Color(0xFFE85C4B));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text('All Products', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text('${_meta.total} total', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kAdminPrimary)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: [
                Container(
                  height: 44,
                  decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kCardBorder)),
                  child: TextField(
                    onChanged: _onSearchChanged,
                    style: const TextStyle(fontSize: 14, color: kInk),
                    decoration: const InputDecoration(
                      hintText: 'Search products, vendor or SKU…',
                      hintStyle: TextStyle(fontSize: 13, color: kEyebrow),
                      prefixIcon: Icon(Icons.search_rounded, color: kEyebrow, size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['All', 'In Stock', 'Out of Stock', 'Active', 'Inactive'].map((f) {
                      final selected = _filter == f;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _filter = f);
                            _load();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: selected ? kAdminPrimary : kPillBg,
                              borderRadius: BorderRadius.circular(20),
                              border: selected ? null : Border.all(color: kCardBorder),
                            ),
                            child: Text(f, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : kMuted)),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
                : _error != null
                    ? _ErrorState(message: _error!, onRetry: _load)
                    : _products.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.inventory_2_rounded, size: 56, color: kEyebrow.withValues(alpha: 0.4)),
                                const SizedBox(height: 12),
                                const Text('No products found', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kMuted)),
                              ],
                            ),
                          )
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
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                itemCount: _products.length + (_loadingMore ? 1 : 0),
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openProductForm(),
        backgroundColor: kAdminPrimary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Product', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final AdminProduct product;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ProductCard({required this.product, required this.onToggle, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final discount = product.discountPercent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kCardBorder)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProductThumb(imageUrl: product.imageUrl, size: 72),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(product.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: product.inStock ? const Color(0xFF10B981).withValues(alpha: 0.1) : const Color(0xFFE85C4B).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(product.inStock ? 'In Stock' : 'Out', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: product.inStock ? const Color(0xFF10B981) : const Color(0xFFE85C4B))),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: kAdminPrimary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(6)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.storefront_rounded, size: 10, color: kAdminPrimary),
                      const SizedBox(width: 3),
                      Text(product.vendorName, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kAdminPrimary), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Text('₹${product.effectivePrice.toStringAsFixed(0)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: kInk)),
                    if (discount > 0) ...[
                      const SizedBox(width: 5),
                      Text('₹${product.price.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11, color: kEyebrow, decoration: TextDecoration.lineThrough)),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                        child: Text('$discount% off', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF10B981))),
                      ),
                    ],
                    if (product.variantCount > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(6), border: Border.all(color: kCardBorder)),
                        child: Text('${product.variantCount} variants', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kMuted)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onToggle,
                        icon: Icon(product.active ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 13),
                        label: Text(product.active ? 'Deactivate' : 'Activate', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: product.active ? kEyebrow : kAdminPrimary,
                          side: BorderSide(color: product.active ? kCardBorder : kAdminPrimary),
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_rounded, size: 13),
                      label: const Text('Edit', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAdminPrimary,
                        side: const BorderSide(color: kAdminPrimary),
                        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded, size: 13),
                      label: const Text('Remove', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFE85C4B),
                        side: const BorderSide(color: Color(0xFFE85C4B)),
                        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
      decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kCardBorder)),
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
