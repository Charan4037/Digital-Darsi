import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';

class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  late List<AdminCategory> _categories;

  @override
  void initState() {
    super.initState();
    _categories = kAdminCategories.map((c) => AdminCategory(
      id: c.id, name: c.name, slug: c.slug, description: c.description,
      active: c.active, vendorCount: c.vendorCount, productCount: c.productCount,
    )).toList();
  }

  void _toggleActive(AdminCategory cat) {
    setState(() {
      final idx = _categories.indexWhere((c) => c.id == cat.id);
      if (idx >= 0) _categories[idx] = cat.copyWith(active: !cat.active);
    });
  }

  void _deleteCategory(AdminCategory cat) async {
    if (cat.productCount > 0) {
      _showSnack('Cannot delete — ${cat.productCount} products in this category');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Category', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Delete "${cat.name}"?'),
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
      setState(() => _categories.removeWhere((c) => c.id == cat.id));
      _showSnack('Category deleted');
    }
  }

  void _openAddEdit({AdminCategory? category}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<AdminCategory>(
      MaterialPageRoute(builder: (_) => AdminAddEditCategoryScreen(category: category)),
    );
    if (result != null && mounted) {
      setState(() {
        if (category == null) {
          _categories.insert(0, result);
        } else {
          final idx = _categories.indexWhere((c) => c.id == result.id);
          if (idx >= 0) _categories[idx] = result;
        }
      });
      _showSnack(category == null ? 'Category added' : 'Category updated');
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: kAdminPrimary,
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
        title: const Text('Categories', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_rounded, color: kAdminPrimary, size: 28),
            onPressed: _openAddEdit,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        itemCount: _categories.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final cat = _categories[i];
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kCardBorder)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: kAdminPrimary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                      alignment: Alignment.center,
                      child: const Icon(Icons.category_rounded, size: 22, color: kAdminPrimary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(cat.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk)),
                          const SizedBox(height: 2),
                          Text(cat.slug, style: const TextStyle(fontSize: 11, color: kEyebrow, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        Text(cat.active ? 'Active' : 'Inactive', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cat.active ? const Color(0xFF10B981) : kEyebrow)),
                        Switch.adaptive(value: cat.active, activeThumbColor: kAdminPrimary, onChanged: (_) => _toggleActive(cat)),
                      ],
                    ),
                  ],
                ),
                if (cat.description != null && cat.description!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(cat.description!, style: const TextStyle(fontSize: 12, color: kMuted), maxLines: 2, overflow: TextOverflow.ellipsis),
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
                          const Icon(Icons.storefront_outlined, size: 12, color: kEyebrow),
                          const SizedBox(width: 4),
                          Text('${cat.vendorCount} vendors', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(8)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.inventory_2_outlined, size: 12, color: kEyebrow),
                          const SizedBox(width: 4),
                          Text('${cat.productCount} products', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted)),
                        ],
                      ),
                    ),
                    const Spacer(),
                    OutlinedButton.icon(
                      onPressed: () => _openAddEdit(category: cat),
                      icon: const Icon(Icons.edit_rounded, size: 14),
                      label: const Text('Edit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(foregroundColor: kAdminPrimary, side: const BorderSide(color: kAdminPrimary), padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _deleteCategory(cat),
                      icon: const Icon(Icons.delete_outline_rounded, size: 14),
                      label: const Text('Delete', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFE85C4B), side: const BorderSide(color: Color(0xFFE85C4B)), padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddEdit,
        backgroundColor: kAdminPrimary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Category', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class AdminAddEditCategoryScreen extends StatefulWidget {
  final AdminCategory? category;
  const AdminAddEditCategoryScreen({super.key, this.category});

  @override
  State<AdminAddEditCategoryScreen> createState() => _AdminAddEditCategoryScreenState();
}

class _AdminAddEditCategoryScreenState extends State<AdminAddEditCategoryScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _slugCtrl;
  late TextEditingController _descCtrl;
  late bool _active;
  bool _slugEdited = false;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _slugCtrl = TextEditingController(text: c?.slug ?? '');
    _descCtrl = TextEditingController(text: c?.description ?? '');
    _active = c?.active ?? true;
    if (c != null) _slugEdited = true;
    _nameCtrl.addListener(_autoSlug);
  }

  void _autoSlug() {
    if (_slugEdited) return;
    _slugCtrl.text = _nameCtrl.text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-|-$'), '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _slugCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final isEdit = widget.category != null;
    final result = AdminCategory(
      id: isEdit ? widget.category!.id : DateTime.now().millisecondsSinceEpoch,
      name: _nameCtrl.text.trim(),
      slug: _slugCtrl.text.trim(),
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      active: _active,
      vendorCount: widget.category?.vendorCount ?? 0,
      productCount: widget.category?.productCount ?? 0,
    );
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Text(widget.category == null ? 'Add Category' : 'Edit Category', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text('Save', style: TextStyle(color: kAdminPrimary, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Field(label: 'Category Name *', child: TextFormField(
              controller: _nameCtrl,
              decoration: _dec('e.g. Food & Groceries'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
            )),
            const SizedBox(height: 14),
            _Field(label: 'Slug *', child: TextFormField(
              controller: _slugCtrl,
              onChanged: (_) => setState(() => _slugEdited = true),
              decoration: _dec('e.g. food-groceries'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Slug is required' : null,
            )),
            const SizedBox(height: 14),
            _Field(label: 'Description', child: TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: _dec('Short description…'),
            )),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kCardBorder)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Active', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
                  Switch.adaptive(value: _active, activeThumbColor: kAdminPrimary, onChanged: (v) => setState(() => _active = v)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _dec(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 13, color: kEyebrow),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kCardBorder)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kCardBorder)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kAdminPrimary, width: 1.5)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );
}

class _Field extends StatelessWidget {
  final String label;
  final Widget child;
  const _Field({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}
