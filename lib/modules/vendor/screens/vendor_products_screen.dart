import 'package:flutter/material.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/vendor_models.dart';
import 'vendor_add_edit_product_screen.dart';

class VendorProductsScreen extends StatefulWidget {
  const VendorProductsScreen({super.key});

  @override
  State<VendorProductsScreen> createState() => _VendorProductsScreenState();
}

class _VendorProductsScreenState extends State<VendorProductsScreen> {
  late List<VendorProduct> _products;
  String _search = '';
  String _filter = 'All'; // All | In Stock | Out of Stock

  @override
  void initState() {
    super.initState();
    _products = List.from(kVendorProducts);
  }

  List<VendorProduct> get _filtered {
    var list = _products;
    if (_search.isNotEmpty) {
      list = list.where((p) => p.name.toLowerCase().contains(_search.toLowerCase()) || p.sku.toLowerCase().contains(_search.toLowerCase())).toList();
    }
    if (_filter == 'In Stock') list = list.where((p) => p.inStock).toList();
    if (_filter == 'Out of Stock') list = list.where((p) => !p.inStock).toList();
    return list;
  }

  void _openAddProduct() async {
    final result = await Navigator.of(context, rootNavigator: true).push<VendorProduct>(
      MaterialPageRoute(builder: (_) => const VendorAddEditProductScreen()),
    );
    if (result != null && mounted) {
      setState(() {
        _products.insert(0, result);
      });
      _showSnack('Product added successfully');
    }
  }

  void _openEditProduct(VendorProduct product) async {
    final result = await Navigator.of(context, rootNavigator: true).push<VendorProduct>(
      MaterialPageRoute(builder: (_) => VendorAddEditProductScreen(product: product)),
    );
    if (result != null && mounted) {
      setState(() {
        final index = _products.indexWhere((p) => p.id == result.id);
        if (index >= 0) _products[index] = result;
      });
      _showSnack('Product updated successfully');
    }
  }

  void _deleteProduct(VendorProduct product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Product', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Delete "${product.name}"? This cannot be undone.'),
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
    if (confirmed == true && mounted) {
      setState(() => _products.removeWhere((p) => p.id == product.id));
      _showSnack('Product deleted');
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: kEmerald,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final products = _filtered;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text('Products', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_rounded, color: kEmerald, size: 28),
            onPressed: _openAddProduct,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: [
                // Search bar
                Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: kPillBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kCardBorder),
                  ),
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    style: const TextStyle(fontSize: 14, color: kInk),
                    decoration: const InputDecoration(
                      hintText: 'Search products or SKU…',
                      hintStyle: TextStyle(fontSize: 13, color: kEyebrow),
                      prefixIcon: Icon(Icons.search_rounded, color: kEyebrow, size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Filter chips
                Row(
                  children: ['All', 'In Stock', 'Out of Stock'].map((f) {
                    final selected = _filter == f;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _filter = f),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: selected ? kEmerald : kPillBg,
                            borderRadius: BorderRadius.circular(20),
                            border: selected ? null : Border.all(color: kCardBorder),
                          ),
                          child: Text(
                            f,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : kMuted,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          Expanded(
            child: products.isEmpty
                ? _EmptyProducts(hasSearch: _search.isNotEmpty)
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    itemCount: products.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) => _ProductCard(
                      product: products[i],
                      onEdit: () => _openEditProduct(products[i]),
                      onDelete: () => _deleteProduct(products[i]),
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddProduct,
        backgroundColor: kEmerald,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Product', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final VendorProduct product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ProductCard({required this.product, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final discount = product.discountPercent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kCardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Product image placeholder
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: kPillBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kCardBorder),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.inventory_2_rounded, size: 32, color: kEyebrow),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StockBadge(inStock: product.inStock),
                  ],
                ),
                const SizedBox(height: 4),
                Text(product.sku, style: const TextStyle(fontSize: 11, color: kEyebrow, fontWeight: FontWeight.w500)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      formatInr(product.effectivePrice),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk),
                    ),
                    if (discount > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        formatInr(product.price),
                        style: const TextStyle(fontSize: 11, color: kEyebrow, decoration: TextDecoration.lineThrough),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: kEmerald.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text('$discount% off', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kEmerald)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _PillInfo(label: product.categoryName, icon: Icons.category_rounded),
                    const SizedBox(width: 6),
                    _PillInfo(label: 'Qty: ${product.stockQty}', icon: Icons.layers_rounded),
                    const SizedBox(width: 6),
                    if (product.reviewsCount > 0)
                      _PillInfo(label: '${product.avgRating} (${product.reviewsCount})', icon: Icons.star_rounded),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_rounded, size: 14),
                        label: const Text('Edit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kEmerald,
                          side: const BorderSide(color: kEmerald),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded, size: 14),
                      label: const Text('Delete', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFE85C4B),
                        side: const BorderSide(color: Color(0xFFE85C4B)),
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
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

class _StockBadge extends StatelessWidget {
  final bool inStock;
  const _StockBadge({required this.inStock});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: inStock ? kEmerald.withValues(alpha: 0.1) : const Color(0xFFE85C4B).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        inStock ? 'In Stock' : 'Out',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: inStock ? kEmerald : const Color(0xFFE85C4B),
        ),
      ),
    );
  }
}

class _PillInfo extends StatelessWidget {
  final String label;
  final IconData icon;
  const _PillInfo({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: kPillBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: kEyebrow),
          const SizedBox(width: 3),
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kMuted)),
        ],
      ),
    );
  }
}

class _EmptyProducts extends StatelessWidget {
  final bool hasSearch;
  const _EmptyProducts({required this.hasSearch});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inventory_2_rounded, size: 64, color: kEyebrow.withValues(alpha: 0.4)),
          const SizedBox(height: 16),
          Text(
            hasSearch ? 'No products found' : 'No products yet',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kMuted),
          ),
          const SizedBox(height: 6),
          Text(
            hasSearch ? 'Try a different search term' : 'Tap + to add your first product.',
            style: TextStyle(fontSize: 13, color: kEyebrow),
          ),
        ],
      ),
    );
  }
}
