import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/vendor_models.dart';
import 'vendor_add_edit_category_screen.dart';

class VendorCategoriesScreen extends StatefulWidget {
  const VendorCategoriesScreen({super.key});

  @override
  State<VendorCategoriesScreen> createState() => _VendorCategoriesScreenState();
}

class _VendorCategoriesScreenState extends State<VendorCategoriesScreen> {
  late List<VendorCategory> _categories;

  @override
  void initState() {
    super.initState();
    _categories = List.from(kVendorCategories);
  }

  void _openAddCategory() async {
    final result = await Navigator.of(context, rootNavigator: true).push<VendorCategory>(
      MaterialPageRoute(builder: (_) => const VendorAddEditCategoryScreen()),
    );
    if (result != null && mounted) {
      setState(() => _categories.insert(0, result));
      _showSnack('Category added successfully');
    }
  }

  void _openEditCategory(VendorCategory category) async {
    final result = await Navigator.of(context, rootNavigator: true).push<VendorCategory>(
      MaterialPageRoute(builder: (_) => VendorAddEditCategoryScreen(category: category)),
    );
    if (result != null && mounted) {
      setState(() {
        final index = _categories.indexWhere((c) => c.id == result.id);
        if (index >= 0) _categories[index] = result;
      });
      _showSnack('Category updated');
    }
  }

  void _deleteCategory(VendorCategory category) async {
    if (category.productCount > 0) {
      _showSnack('Cannot delete — ${category.productCount} products are in this category');
      return;
    }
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
    if (confirmed == true && mounted) {
      setState(() => _categories.removeWhere((c) => c.id == category.id));
      _showSnack('Category deleted');
    }
  }

  void _toggleActive(VendorCategory category) {
    setState(() {
      final index = _categories.indexWhere((c) => c.id == category.id);
      if (index >= 0) {
        _categories[index] = category.copyWith(active: !category.active);
      }
    });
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
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text('Categories', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_rounded, color: kEmerald, size: 28),
            onPressed: _openAddCategory,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _categories.isEmpty
          ? _EmptyCategories(onAdd: _openAddCategory)
          : ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) => _CategoryCard(
                category: _categories[i],
                onEdit: () => _openEditCategory(_categories[i]),
                onDelete: () => _deleteCategory(_categories[i]),
                onToggleActive: () => _toggleActive(_categories[i]),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddCategory,
        backgroundColor: kEmerald,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Category', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final VendorCategory category;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggleActive;
  const _CategoryCard({
    required this.category,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleActive,
  });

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
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: kEmerald.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.category_rounded, size: 22, color: kEmerald),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.slug,
                      style: const TextStyle(fontSize: 11, color: kEyebrow, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              // Active toggle
              Column(
                children: [
                  Text(
                    category.active ? 'Active' : 'Inactive',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: category.active ? kEmerald : kEyebrow,
                    ),
                  ),
                  Switch.adaptive(
                    value: category.active,
                    activeThumbColor: kEmerald,
                    onChanged: (_) => onToggleActive(),
                  ),
                ],
              ),
            ],
          ),
          if (category.description != null && category.description!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              category.description!,
              style: const TextStyle(fontSize: 12, color: kMuted),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(8)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.inventory_2_outlined, size: 12, color: kEyebrow),
                    const SizedBox(width: 4),
                    Text('${category.productCount} products', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted)),
                  ],
                ),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_rounded, size: 14),
                label: const Text('Edit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kEmerald,
                  side: const BorderSide(color: kEmerald),
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyCategories extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyCategories({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.category_rounded, size: 64, color: kEyebrow.withValues(alpha: 0.4)),
          const SizedBox(height: 16),
          const Text('No categories yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kMuted)),
          const SizedBox(height: 6),
          Text('Tap + to add your first category.', style: TextStyle(fontSize: 13, color: kEyebrow)),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Category'),
            style: ElevatedButton.styleFrom(
              backgroundColor: kEmerald,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }
}
