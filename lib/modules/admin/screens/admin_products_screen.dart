import 'package:flutter/material.dart';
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
  late List<AdminProduct> _products;
  String _search = '';
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    _products = List.from(kAdminProducts);
  }

  List<AdminProduct> get _filtered {
    var list = _products;
    if (_search.isNotEmpty) {
      list = list.where((p) =>
          p.name.toLowerCase().contains(_search.toLowerCase()) ||
          p.vendorName.toLowerCase().contains(_search.toLowerCase()) ||
          p.sku.toLowerCase().contains(_search.toLowerCase())).toList();
    }
    if (_filter == 'In Stock') list = list.where((p) => p.inStock).toList();
    if (_filter == 'Out of Stock') list = list.where((p) => !p.inStock).toList();
    if (_filter == 'Active') list = list.where((p) => p.active).toList();
    if (_filter == 'Inactive') list = list.where((p) => !p.active).toList();
    return list;
  }

  void _snack(String msg, {Color color = kAdminPrimary}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  void _toggleActive(AdminProduct product) {
    setState(() => product.active = !product.active);
    _snack(product.active ? '"${product.name}" activated' : '"${product.name}" deactivated');
  }

  void _openProductForm({AdminProduct? product}) async {
    final result = await Navigator.push<AdminProduct>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminProductFormScreen(product: product),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        if (product == null) {
          _products.insert(0, result);
          kAdminProducts.insert(0, result);
        } else {
          final i = _products.indexWhere((p) => p.id == result.id);
          if (i >= 0) _products[i] = result;
          final gi = kAdminProducts.indexWhere((p) => p.id == result.id);
          if (gi >= 0) kAdminProducts[gi] = result;
        }
      });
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
    if (confirmed == true && mounted) {
      setState(() => _products.removeWhere((p) => p.id == product.id));
      _snack('Product removed', color: const Color(0xFFE85C4B));
    }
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
        title: const Text('All Products', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text('${kAdminStats.totalProducts} total', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kAdminPrimary)),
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
                    onChanged: (v) => setState(() => _search = v),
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
                          onTap: () => setState(() => _filter = f),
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
            child: products.isEmpty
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
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    itemCount: products.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) => _ProductCard(
                      product: products[i],
                      onToggle: () => _toggleActive(products[i]),
                      onEdit: () => _openProductForm(product: products[i]),
                      onDelete: () => _deleteProduct(products[i]),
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
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kCardBorder)),
            alignment: Alignment.center,
            child: const Icon(Icons.inventory_2_rounded, size: 30, color: kEyebrow),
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
                // Vendor pill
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
