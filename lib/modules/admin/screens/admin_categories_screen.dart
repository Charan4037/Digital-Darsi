import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';
import '../widgets/html_editable_field.dart';

/// Result of [showCategoryPicker]. `id == null` means "Top Level" (no parent)
/// — only returned when the picker was opened with `allowTopLevel: true`.
class CategoryPickResult {
  final int? id;
  final String name;
  const CategoryPickResult({this.id, required this.name});
}

Map<int?, List<AdminCategory>> groupByParent(List<AdminCategory> all) {
  final map = <int?, List<AdminCategory>>{};
  for (final c in all) {
    map.putIfAbsent(c.parentId, () => []).add(c);
  }
  return map;
}

/// Every category id in [id]'s subtree (including [id] itself) — used to stop
/// a category from being re-parented under one of its own descendants.
Set<int> _subtreeIds(int id, Map<int?, List<AdminCategory>> byParent) {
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

/// Modal drill-down category picker. Returns a [CategoryPickResult], or null
/// if dismissed without a selection. Pass `allowTopLevel: true` to also offer
/// a "Top Level (no parent)" option (result.id == null).
Future<CategoryPickResult?> showCategoryPicker(
  BuildContext context, {
  required List<AdminCategory> categories,
  int? excludeId,
  bool allowTopLevel = false,
  String title = 'Select Category',
}) {
  final byParent = groupByParent(categories);
  final excluded = excludeId == null ? <int>{} : _subtreeIds(excludeId, byParent);
  return showModalBottomSheet<CategoryPickResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CategoryPickerSheet(
      byParent: byParent,
      excluded: excluded,
      allowTopLevel: allowTopLevel,
      title: title,
    ),
  );
}

class _CategoryPickerSheet extends StatefulWidget {
  final Map<int?, List<AdminCategory>> byParent;
  final Set<int> excluded;
  final bool allowTopLevel;
  final String title;
  const _CategoryPickerSheet({
    required this.byParent,
    required this.excluded,
    required this.allowTopLevel,
    required this.title,
  });

  @override
  State<_CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends State<_CategoryPickerSheet> {
  final List<AdminCategory> _stack = [];

  List<AdminCategory> get _level {
    final parentId = _stack.isEmpty ? null : _stack.last.id;
    final kids = widget.byParent[parentId] ?? const [];
    return kids.where((c) => !widget.excluded.contains(c.id)).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  bool _hasChildren(AdminCategory c) =>
      (widget.byParent[c.id] ?? const []).any((k) => !widget.excluded.contains(k.id));

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: kCardBorder, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  if (_stack.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.arrow_back_rounded, color: kAdminPrimary),
                      onPressed: () => setState(() => _stack.removeLast()),
                    ),
                  Expanded(
                    child: Text(
                      _stack.isEmpty ? widget.title : _stack.last.name,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: kInk),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close_rounded, color: kEyebrow), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            if (_stack.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, CategoryPickResult(id: _stack.last.id, name: _stack.last.name)),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                    label: Text('Use "${_stack.last.name}"', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(foregroundColor: kAdminPrimary, side: const BorderSide(color: kAdminPrimary)),
                  ),
                ),
              ),
            if (_stack.isEmpty && widget.allowTopLevel)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, const CategoryPickResult(id: null, name: 'Top Level')),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                    label: const Text('Top Level (no parent)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(foregroundColor: kAdminPrimary, side: const BorderSide(color: kAdminPrimary)),
                  ),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: _level.length,
                itemBuilder: (ctx, i) {
                  final cat = _level[i];
                  final hasChildren = _hasChildren(cat);
                  return ListTile(
                    leading: CategoryThumb(url: cat.logoUrl, size: 36),
                    title: Text(cat.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
                    trailing: hasChildren
                        ? const Icon(Icons.chevron_right_rounded, color: kEyebrow)
                        : const Icon(Icons.check_circle_outline_rounded, color: kAdminPrimary),
                    onTap: () {
                      if (hasChildren) {
                        setState(() => _stack.add(cat));
                      } else {
                        Navigator.pop(context, CategoryPickResult(id: cat.id, name: cat.name));
                      }
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CategoryThumb extends StatelessWidget {
  final String? url;
  final double size;
  const CategoryThumb({super.key, required this.url, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.27),
      child: Container(
        width: size,
        height: size,
        color: kAdminPrimary.withValues(alpha: 0.1),
        child: (url == null || url!.isEmpty)
            ? Icon(Icons.category_rounded, size: size * 0.5, color: kAdminPrimary)
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(Icons.category_rounded, size: size * 0.5, color: kAdminPrimary),
                loadingBuilder: (ctx, child, progress) => progress == null
                    ? child
                    : Icon(Icons.category_rounded, size: size * 0.5, color: kAdminPrimary.withValues(alpha: 0.4)),
              ),
      ),
    );
  }
}

class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  final _api = AdminApiService();
  List<AdminCategory> _categories = [];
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
      final categories = await _api.getCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _byParent = groupByParent(categories);
        // Re-sync the breadcrumb stack with fresh data (ids may have been renamed).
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

  Future<void> _toggleActive(AdminCategory cat) async {
    final next = !cat.active;
    try {
      await _api.updateCategoryStatus(cat.id, next);
      if (!mounted) return;
      setState(() => cat.active = next);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _deleteCategory(AdminCategory cat) async {
    final hasKids = _hasChildren(cat);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Category', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(hasKids
            ? 'Delete "${cat.name}"? Its sub-categories will move up to "${cat.name}"\'s parent.'
            : 'Delete "${cat.name}"?'),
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
      await _api.deleteCategory(cat.id);
      if (!mounted) return;
      _showSnack('Category deleted');
      _load();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _openAddEdit({AdminCategory? category, int? parentId}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => AdminAddEditCategoryScreen(
        category: category,
        allCategories: _categories,
        initialParentId: parentId,
      )),
    );
    if (result == true && mounted) {
      _load();
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFFE85C4B) : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final atTopLevel = _stack.isEmpty;
    return PopScope(
      canPop: atTopLevel,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !atTopLevel) setState(() => _stack.removeLast());
      },
      child: Scaffold(
        backgroundColor: kPageBg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: atTopLevel
              ? null
              : IconButton(icon: const Icon(Icons.arrow_back_rounded, color: kInk), onPressed: () => setState(() => _stack.removeLast())),
          title: Text(
            atTopLevel ? 'Categories' : _stack.last.name,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.add_circle_rounded, color: kAdminPrimary, size: 28),
              onPressed: () => _openAddEdit(parentId: atTopLevel ? null : _stack.last.id),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
            : _error != null
                ? _ErrorState(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    color: kAdminPrimary,
                    onRefresh: _load,
                    child: _currentChildren.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.only(top: 120),
                            children: [
                              Center(
                                child: Column(
                                  children: [
                                    Icon(Icons.category_outlined, size: 48, color: kEyebrow.withValues(alpha: 0.5)),
                                    const SizedBox(height: 12),
                                    Text(
                                      atTopLevel ? 'No categories yet' : 'No sub-categories here yet',
                                      style: const TextStyle(fontSize: 13, color: kMuted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                            itemCount: _currentChildren.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (ctx, i) {
                              final cat = _currentChildren[i];
                              final hasKids = _hasChildren(cat);
                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kCardBorder)),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    InkWell(
                                      onTap: hasKids ? () => setState(() => _stack.add(cat)) : null,
                                      child: Row(
                                        children: [
                                          CategoryThumb(url: cat.logoUrl),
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
                                          if (hasKids) const Icon(Icons.chevron_right_rounded, color: kEyebrow),
                                          Column(
                                            children: [
                                              Text(cat.active ? 'Active' : 'Inactive', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: cat.active ? const Color(0xFF10B981) : kEyebrow)),
                                              Switch.adaptive(value: cat.active, activeThumbColor: kAdminPrimary, onChanged: (_) => _toggleActive(cat)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (cat.description != null && cat.description!.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(stripHtmlPreview(cat.description!), style: const TextStyle(fontSize: 12, color: kMuted), maxLines: 2, overflow: TextOverflow.ellipsis),
                                    ],
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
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
                                        if (hasKids)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(8)),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.account_tree_outlined, size: 12, color: kEyebrow),
                                                const SizedBox(width: 4),
                                                Text('${(_byParent[cat.id] ?? const []).length} sub-categories', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted)),
                                              ],
                                            ),
                                          ),
                                        OutlinedButton.icon(
                                          onPressed: () => _openAddEdit(category: cat),
                                          icon: const Icon(Icons.edit_rounded, size: 14),
                                          label: const Text('Edit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                          style: OutlinedButton.styleFrom(foregroundColor: kAdminPrimary, side: const BorderSide(color: kAdminPrimary), padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                                        ),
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
                  ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openAddEdit(parentId: atTopLevel ? null : _stack.last.id),
          backgroundColor: kAdminPrimary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_rounded),
          label: Text(atTopLevel ? 'Add Category' : 'Add Sub-category', style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

class AdminAddEditCategoryScreen extends StatefulWidget {
  final AdminCategory? category;
  final List<AdminCategory> allCategories;
  final int? initialParentId;
  const AdminAddEditCategoryScreen({super.key, this.category, required this.allCategories, this.initialParentId});

  @override
  State<AdminAddEditCategoryScreen> createState() => _AdminAddEditCategoryScreenState();
}

class _AdminAddEditCategoryScreenState extends State<AdminAddEditCategoryScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _slugCtrl;
  late TextEditingController _descCtrl;
  late bool _active;
  bool _slugEdited = false;
  bool _saving = false;
  String? _saveError;

  int? _parentId; // null = top level
  String? _parentName;

  File? _pickedLogo;
  String? _currentLogoUrl;
  bool _logoBusy = false;

  File? _pickedBanner;
  String? _currentBannerUrl;
  bool _bannerBusy = false;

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

    _parentId = c?.parentId ?? widget.initialParentId;
    _parentName = c?.parentName;
    if (_parentName == null && _parentId != null) {
      final match = widget.allCategories.where((cat) => cat.id == _parentId).toList();
      if (match.isNotEmpty) _parentName = match.first.name;
    }
    _currentLogoUrl = c?.logoUrl;
    _currentBannerUrl = c?.bannerUrl;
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

  Future<void> _pickParent() async {
    final result = await showCategoryPicker(
      context,
      categories: widget.allCategories,
      excludeId: widget.category?.id,
      allowTopLevel: true,
      title: 'Select Parent Category',
    );
    if (result == null) return;
    setState(() {
      _parentId = result.id;
      _parentName = result.id == null ? null : result.name;
    });
  }

  Future<void> _pickImage(bool isLogo) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null || !mounted) return;
    final file = File(picked.path);

    if (widget.category == null) {
      setState(() {
        if (isLogo) {
          _pickedLogo = file;
        } else {
          _pickedBanner = file;
        }
      });
      return;
    }

    setState(() => isLogo ? _logoBusy = true : _bannerBusy = true);
    try {
      final url = await _api.uploadCategoryImage(widget.category!.id, isLogo ? 'logo' : 'banner', file);
      if (!mounted) return;
      setState(() {
        if (isLogo) {
          _currentLogoUrl = url;
          _logoBusy = false;
        } else {
          _currentBannerUrl = url;
          _bannerBusy = false;
        }
      });
      _snack('${isLogo ? 'Logo' : 'Banner'} updated');
    } catch (e) {
      if (!mounted) return;
      setState(() => isLogo ? _logoBusy = false : _bannerBusy = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _removeImage(bool isLogo) async {
    if (widget.category == null) {
      setState(() {
        if (isLogo) {
          _pickedLogo = null;
        } else {
          _pickedBanner = null;
        }
      });
      return;
    }

    setState(() => isLogo ? _logoBusy = true : _bannerBusy = true);
    try {
      await _api.deleteCategoryImage(widget.category!.id, isLogo ? 'logo' : 'banner');
      if (!mounted) return;
      setState(() {
        if (isLogo) {
          _currentLogoUrl = null;
          _logoBusy = false;
        } else {
          _currentBannerUrl = null;
          _bannerBusy = false;
        }
      });
      _snack('${isLogo ? 'Logo' : 'Banner'} removed');
    } catch (e) {
      if (!mounted) return;
      setState(() => isLogo ? _logoBusy = false : _bannerBusy = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final isEdit = widget.category != null;
    final name = _nameCtrl.text.trim();
    final slug = _slugCtrl.text.trim();
    final description = _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim();

    try {
      final AdminCategory result;
      if (isEdit) {
        result = await _api.updateCategory(
          widget.category!.id,
          name: name,
          slug: slug,
          description: description,
          active: _active,
          parentId: _parentId,
        );
      } else {
        result = await _api.createCategory(
          name: name,
          slug: slug,
          description: description,
          active: _active,
          parentId: _parentId,
        );
        if (_pickedLogo != null) {
          try {
            await _api.uploadCategoryImage(result.id, 'logo', _pickedLogo!);
          } catch (_) {}
        }
        if (_pickedBanner != null) {
          try {
            await _api.uploadCategoryImage(result.id, 'banner', _pickedBanner!);
          } catch (_) {}
        }
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      // Surfaces the server's 409 "slug already exists" message as-is.
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e.toString().replaceFirst('Exception: ', '');
      });
    }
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
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary))
                : const Text('Save', style: TextStyle(color: kAdminPrimary, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_saveError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE85C4B).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE85C4B).withValues(alpha: 0.3)),
                ),
                child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: Color(0xFFE85C4B))),
              ),
              const SizedBox(height: 14),
            ],
            _Field(
              label: 'Parent Category',
              child: InkWell(
                onTap: _pickParent,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kCardBorder)),
                  child: Row(
                    children: [
                      const Icon(Icons.account_tree_outlined, size: 18, color: kEyebrow),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _parentId == null ? 'Top Level' : (_parentName ?? '#$_parentId'),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: kEyebrow),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: _Field(
                  label: 'Logo',
                  child: _CategoryImageBox(
                    pickedFile: _pickedLogo,
                    imageUrl: _currentLogoUrl,
                    busy: _logoBusy,
                    onChange: () => _pickImage(true),
                    onRemove: (_pickedLogo != null || _currentLogoUrl != null) ? () => _removeImage(true) : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Field(
                  label: 'Banner',
                  child: _CategoryImageBox(
                    pickedFile: _pickedBanner,
                    imageUrl: _currentBannerUrl,
                    busy: _bannerBusy,
                    onChange: () => _pickImage(false),
                    onRemove: (_pickedBanner != null || _currentBannerUrl != null) ? () => _removeImage(false) : null,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 14),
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
            _Field(label: 'Description', child: HtmlEditableField(
              controller: _descCtrl,
              hint: 'Short description…',
              minLines: 2,
              maxLines: 6,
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

class _CategoryImageBox extends StatelessWidget {
  final File? pickedFile;
  final String? imageUrl;
  final bool busy;
  final VoidCallback onChange;
  final VoidCallback? onRemove;

  const _CategoryImageBox({
    required this.pickedFile,
    required this.imageUrl,
    required this.busy,
    required this.onChange,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = pickedFile != null || (imageUrl != null && imageUrl!.isNotEmpty);
    return Container(
      height: 100,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kCardBorder),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: busy
                ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)))
                : pickedFile != null
                    ? Image.file(pickedFile!, fit: BoxFit.cover)
                    : hasImage
                        ? Image.network(imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: kEyebrow))
                        : const Center(child: Icon(Icons.add_photo_alternate_outlined, size: 26, color: kEyebrow)),
          ),
          if (!busy)
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(borderRadius: BorderRadius.circular(11), onTap: onChange),
              ),
            ),
          if (!busy && onRemove != null)
            Positioned(
              top: 4,
              right: 4,
              child: InkWell(
                onTap: onRemove,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(color: Color(0xFFE85C4B), shape: BoxShape.circle),
                  child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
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
