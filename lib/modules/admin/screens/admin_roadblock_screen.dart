import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart' show showMultiAreaPicker;
import 'admin_categories_screen.dart' show showCategoryPicker;
import 'admin_preorder_screen.dart' show showProductPicker;

/// Admin screen for the home-screen "roadblock" popups — one-time
/// interstitials shown when the app opens, regardless of which store
/// section (Food Store, Build Store, etc.) is selected. Global, unlike
/// [AdminBannersScreen] — a flat list, no per-store tabs. Any number of
/// popups can be Active at once; the app shows them one after another (in
/// [sortOrder] order), each dismissed before the next appears — so setting
/// several Active is how you queue up more than one. Also simpler than
/// banners: no reorder arrows (sort order is edited inline) and no
/// title/subtitle fields (the whole creative is baked into the image).
class AdminRoadblockScreen extends StatefulWidget {
  const AdminRoadblockScreen({super.key});

  @override
  State<AdminRoadblockScreen> createState() => _AdminRoadblockScreenState();
}

class _AdminRoadblockScreenState extends State<AdminRoadblockScreen> {
  final _api = AdminApiService();

  List<AdminRoadblock> _all = [];
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: Add/Edit/Delete affordances stay hidden until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['roadblocks']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final roadblocks = await _api.getRoadblocks(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      roadblocks.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      setState(() {
        _all = roadblocks;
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

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? kDanger : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  void _openAddEdit({AdminRoadblock? roadblock}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => AdminAddEditRoadblockScreen(
        roadblock: roadblock,
        nextSortOrder: _all.length,
      )),
    );
    if (result == true && mounted) _load();
  }

  Future<void> _delete(AdminRoadblock roadblock) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Delete Roadblock Popup',
      message: 'Delete this popup?',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteRoadblock(roadblock.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((r) => r.id == roadblock.id));
      _showSnack('Roadblock popup deleted');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _toggleActive(AdminRoadblock roadblock, bool value) async {
    final previous = roadblock.isActive;
    setState(() => roadblock.isActive = value);
    try {
      await _api.updateRoadblock(roadblock.id, isActive: value);
    } catch (e) {
      if (!mounted) return;
      setState(() => roadblock.isActive = previous);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Roadblock Popup'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _accessDenied
              ? AdminAccessDeniedState(onRefresh: _load)
              : _error != null
              ? AdminErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  color: kAdminPrimary,
                  onRefresh: _load,
                  child: _all.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.only(top: 120),
                          children: [
                            AdminEmptyState(
                              icon: Icons.image_outlined,
                              title: 'No roadblock popup yet',
                              message:
                                  'Shown on the home screen when the app opens — regardless of store section. Add more than one and mark them all Active to show them one after another.',
                            ),
                          ],
                        )
                      : ListView.separated(
                          // 100 alone assumes no system nav inset — on
                          // gesture-nav devices that inset stacks on top of
                          // the FAB's own height, leaving the last card
                          // partly hidden behind it.
                          padding: EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, 100 + MediaQuery.of(context).padding.bottom),
                          itemCount: _all.length,
                          separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                          itemBuilder: (ctx, i) {
                            final roadblock = _all[i];
                            return _RoadblockCard(
                              roadblock: roadblock,
                              canWrite: _canWrite,
                              onToggleActive: (v) => _toggleActive(roadblock, v),
                              onEdit: () => _openAddEdit(roadblock: roadblock),
                              onDelete: () => _delete(roadblock),
                            );
                          },
                        ),
                ),
      floatingActionButton: !_canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddEdit(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Popup', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _RoadblockCard extends StatelessWidget {
  final AdminRoadblock roadblock;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _RoadblockCard({
    required this.roadblock,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 60,
              height: 76,
              child: AdminThumb(url: roadblock.imageUrl, size: 60, fallbackIcon: Icons.image_outlined),
            ),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: roadblock.isActive ? kAdminPrimarySoft : kEyebrow.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        roadblock.isActive ? 'Active' : 'Inactive',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: roadblock.isActive ? kAdminPrimary : kEyebrow,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Switch(
                      value: roadblock.isActive,
                      activeThumbColor: kAdminPrimary,
                      onChanged: canWrite ? onToggleActive : null,
                    ),
                  ],
                ),
                Text(
                  roadblock.linkType.label == 'None'
                      ? 'No tap action'
                      : 'Opens: ${roadblock.categoryName ?? roadblock.productName ?? roadblock.vendorName ?? roadblock.linkUrl ?? roadblock.linkType.label}',
                  style: AdminText.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                if (roadblock.vendorId != null)
                  _RoadblockAreaTag(icon: Icons.storefront_outlined, label: 'Via ${roadblock.vendorName ?? 'vendor #${roadblock.vendorId}'}')
                else if (roadblock.areas.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final area in roadblock.areas)
                        _RoadblockAreaTag(icon: Icons.location_on_rounded, label: area.name),
                    ],
                  )
                else
                  const _RoadblockAreaTag(icon: Icons.public_rounded, label: 'Visible everywhere'),
                const SizedBox(height: 4),
                if (canWrite)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdminIconAction(icon: Icons.edit_outlined, color: kAdminPrimary, onTap: onEdit),
                      AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: onDelete),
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

/// Small pill for a popup card's area scoping — same shape/styling as
/// every other area chip in the admin app (see AdminVendorsScreen's
/// `_AreaChip`).
class _RoadblockAreaTag extends StatelessWidget {
  final IconData icon;
  final String label;
  const _RoadblockAreaTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: kAdminPrimarySoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: kAdminPrimary),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kAdminPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class AdminAddEditRoadblockScreen extends StatefulWidget {
  final AdminRoadblock? roadblock;
  final int nextSortOrder;
  const AdminAddEditRoadblockScreen({super.key, this.roadblock, required this.nextSortOrder});

  @override
  State<AdminAddEditRoadblockScreen> createState() => _AdminAddEditRoadblockScreenState();
}

class _AdminAddEditRoadblockScreenState extends State<AdminAddEditRoadblockScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _linkCtrl;
  File? _pickedImage;
  bool _saving = false;
  String? _saveError;
  late bool _isActive;

  late AdminBannerLinkType _linkType;
  int? _categoryId;
  String? _categoryName;
  int? _productId;
  String? _productName;
  int? _vendorId;
  String? _vendorName;
  List<AdminAreaOption> _selectedAreas = [];

  // Fail-closed: every write control stays disabled/hidden until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  // Every field a gesture could touch must go through this, not _canWrite
  // alone — leaving fields interactive during the save's network round-trip
  // let a mid-flight dropdown tap (which does its own internal
  // Navigator.pop to close its menu) race against _save's own
  // Navigator.pop(context, true) once the request resolved, crashing with
  // Flutter's "!_debugLocked" assertion — see the same fix on
  // admin_banners_screen.dart's identical Tap Action dropdown.
  bool get _editable => _canWrite && !_saving;

  @override
  void initState() {
    super.initState();
    final r = widget.roadblock;
    _linkCtrl = TextEditingController(text: r?.linkUrl ?? '');
    _linkType = r?.linkType ?? AdminBannerLinkType.none;
    _categoryId = r?.categoryId;
    _categoryName = r?.categoryName;
    _productId = r?.productId;
    _productName = r?.productName;
    _vendorId = r?.vendorId;
    _vendorName = r?.vendorName;
    _selectedAreas = r?.areas ?? [];
    _isActive = r?.isActive ?? true;
    _api.getMyPermissions().then((p) {
      if (mounted) setState(() => _canWrite = p['roadblocks']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _linkCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    // The popup is shown as a tall bottom sheet (~72% of screen height) —
    // cap well above that so quality survives resizing.
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1200,
      maxHeight: 1600,
    );
    if (picked == null || !mounted) return;
    setState(() => _pickedImage = File(picked.path));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final isEdit = widget.roadblock != null;
    if (!isEdit && _pickedImage == null) {
      setState(() => _saveError = 'A popup image is required');
      return;
    }
    if (_linkType == AdminBannerLinkType.url && _linkCtrl.text.trim().isEmpty) {
      setState(() => _saveError = 'Enter a URL, or change the link type');
      return;
    }
    if (_linkType == AdminBannerLinkType.category && _categoryId == null) {
      setState(() => _saveError = 'Choose a category');
      return;
    }
    if (_linkType == AdminBannerLinkType.product && _productId == null) {
      setState(() => _saveError = 'Choose a product');
      return;
    }
    if (_linkType == AdminBannerLinkType.vendor && _vendorId == null) {
      setState(() => _saveError = 'Choose a vendor');
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final linkUrl = _linkType == AdminBannerLinkType.url ? _linkCtrl.text.trim() : null;
    final categoryId = _linkType == AdminBannerLinkType.category ? _categoryId : null;
    final productId = _linkType == AdminBannerLinkType.product ? _productId : null;
    final vendorId = _linkType == AdminBannerLinkType.vendor ? _vendorId : null;
    // A vendor-linked popup's scoping is derived from that vendor's own
    // areas, so explicit area ids are only meaningful when there's no vendor.
    final areaIds = vendorId != null ? <int>[] : _selectedAreas.map((a) => a.id).toList();

    try {
      if (isEdit) {
        await _api.updateRoadblock(
          widget.roadblock!.id,
          imageFile: _pickedImage,
          linkType: _linkType,
          linkUrl: linkUrl,
          categoryId: categoryId,
          productId: productId,
          vendorId: vendorId,
          isActive: _isActive,
          areaIds: areaIds,
        );
      } else {
        await _api.createRoadblock(
          imageFile: _pickedImage!,
          linkType: _linkType,
          linkUrl: linkUrl,
          categoryId: categoryId,
          productId: productId,
          vendorId: vendorId,
          sortOrder: widget.nextSortOrder,
          isActive: _isActive,
          areaIds: areaIds,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _pickCategory() async {
    List<AdminCategory>? categories;
    try {
      categories = await _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saveError = e.toString().replaceFirst('Exception: ', ''));
      return;
    }
    if (!mounted || categories.isEmpty) return;

    final result = await showCategoryPicker(
      context,
      categories: categories,
      title: 'Choose a Category',
      selectedId: _categoryId,
    );
    if (result == null || result.id == null || !mounted) return;
    setState(() {
      _categoryId = result.id;
      _categoryName = result.name;
    });
  }

  Future<void> _pickProduct() async {
    final result = await showProductPicker(context);
    if (result == null || !mounted) return;
    setState(() {
      _productId = result.id;
      _productName = result.name;
    });
  }

  Future<void> _pickVendor() async {
    List<AdminVendorOption>? vendors;
    try {
      vendors = await _api.getVendorOptions(areaIds: AdminAreaScope.selectedAreaIds);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saveError = e.toString().replaceFirst('Exception: ', ''));
      return;
    }
    if (!mounted || vendors.isEmpty) return;

    final selected = await showModalBottomSheet<AdminVendorOption>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => _VendorPickerSheet(
        title: 'Choose a vendor',
        items: vendors!,
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _vendorId = selected.id;
      _vendorName = selected.name;
    });
  }

  /// Loaded lazily on tap (no init-time prefetch, matching _pickCategory/
  /// _pickVendor above) — most popups never touch this field since leaving
  /// it empty means "visible everywhere".
  Future<void> _pickAreas() async {
    List<AdminAreaOption>? areas;
    try {
      areas = await _api.getAreaOptions();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saveError = e.toString().replaceFirst('Exception: ', ''));
      return;
    }
    if (!mounted) return;

    final result = await showMultiAreaPicker(
      context,
      areas: areas,
      initialSelectedIds: _selectedAreas.map((a) => a.id).toList(),
      title: 'Show this popup in',
    );
    if (result == null || !mounted) return;
    setState(() => _selectedAreas = result);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.roadblock != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Roadblock Popup' : 'Add Roadblock Popup',
        actions: [
          if (_canWrite)
            TextButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary))
                  : const Text('Save', style: TextStyle(color: kAdminPrimary, fontWeight: FontWeight.w800, fontSize: 15)),
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AdminSpace.lg),
          children: [
            if (!_canWrite) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    const Icon(Icons.visibility_outlined, size: 16, color: kAdminPrimary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You have view-only access to the Roadblock Popup.',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kAdminPrimary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AdminSpace.md),
            ],
            if (_saveError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kDangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: kDanger)),
              ),
              const SizedBox(height: AdminSpace.md),
            ],
            AdminFieldLabel(
              label: 'Popup Image *  (recommended 900×1200 — bake any heading, price and button into the image)',
              child: InkWell(
                onTap: !_editable ? null : _pickImage,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 220,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kAdminPrimarySoft)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: _pickedImage != null
                        ? Image.file(_pickedImage!, fit: BoxFit.cover, width: double.infinity)
                        : (widget.roadblock?.imageUrl != null && widget.roadblock!.imageUrl!.isNotEmpty)
                            ? Image.network(widget.roadblock!.imageUrl!, fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: kEyebrow)))
                            : Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.add_photo_alternate_outlined, size: 30, color: kEyebrow),
                                    const SizedBox(height: 6),
                                    Text('Tap to select an image', style: AdminText.caption),
                                  ],
                                ),
                              ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Tap Action',
              child: DropdownButtonFormField<AdminBannerLinkType>(
                initialValue: _linkType,
                isExpanded: true,
                decoration: adminInputDecoration('What happens when tapped'),
                items: AdminBannerLinkType.values
                    .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                    .toList(),
                onChanged: !_editable ? null : (v) => setState(() => _linkType = v ?? _linkType),
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            if (_linkType == AdminBannerLinkType.url)
              AdminFieldLabel(label: 'Link URL', child: TextFormField(
                controller: _linkCtrl,
                enabled: _editable,
                decoration: adminInputDecoration('Opened when the popup is tapped'),
              ))
            else if (_linkType == AdminBannerLinkType.category)
              AdminFieldLabel(
                label: 'Category',
                child: InkWell(
                  onTap: !_editable ? null : _pickCategory,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: adminInputDecoration('Tap to choose a category'),
                    child: Text(
                      _categoryName ?? 'Tap to choose a category',
                      style: TextStyle(
                        color: _categoryName != null ? Colors.black87 : kEyebrow,
                        fontWeight: _categoryName != null ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              )
            else if (_linkType == AdminBannerLinkType.product)
              AdminFieldLabel(
                label: 'Product',
                child: InkWell(
                  onTap: !_editable ? null : _pickProduct,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: adminInputDecoration('Tap to choose a product'),
                    child: Text(
                      _productName ?? 'Tap to choose a product',
                      style: TextStyle(
                        color: _productName != null ? Colors.black87 : kEyebrow,
                        fontWeight: _productName != null ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              )
            else if (_linkType == AdminBannerLinkType.vendor)
              AdminFieldLabel(
                label: 'Vendor',
                child: InkWell(
                  onTap: !_editable ? null : _pickVendor,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: adminInputDecoration('Tap to choose a vendor'),
                    child: Text(
                      _vendorName ?? 'Tap to choose a vendor',
                      style: TextStyle(
                        color: _vendorName != null ? Colors.black87 : kEyebrow,
                        fontWeight: _vendorName != null ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            if (_linkType != AdminBannerLinkType.vendor) ...[
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Areas (leave empty to show everywhere)',
                child: InkWell(
                  onTap: !_editable ? null : _pickAreas,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: adminInputDecoration('Tap to choose areas'),
                    child: Text(
                      _selectedAreas.isEmpty
                          ? 'All areas'
                          : _selectedAreas.map((a) => a.name).join(', '),
                      style: TextStyle(
                        color: _selectedAreas.isNotEmpty ? Colors.black87 : kEyebrow,
                        fontWeight: _selectedAreas.isNotEmpty ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Active',
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isActive,
                activeThumbColor: kAdminPrimary,
                title: Text(_isActive ? 'Shown on app open' : 'Hidden', style: AdminText.body),
                onChanged: !_editable ? null : (v) => setState(() => _isActive = v),
              ),
            ),
            const SizedBox(height: AdminSpace.xl),
            if (_canWrite)
              AdminFilledButton(label: 'Save Popup', loading: _saving, onPressed: _saving ? null : _save),
          ],
        ),
        ),
      ),
    );
  }
}

/// A bottom-sheet picker with a search box that filters an in-memory list —
/// used for the vendor link picker, same pattern as the Banners admin screen.
class _VendorPickerSheet extends StatefulWidget {
  final String title;
  final List<AdminVendorOption> items;
  const _VendorPickerSheet({required this.title, required this.items});

  @override
  State<_VendorPickerSheet> createState() => _VendorPickerSheetState();
}

class _VendorPickerSheetState extends State<_VendorPickerSheet> {
  final _searchCtrl = TextEditingController();
  late List<AdminVendorOption> _results = widget.items;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    final lower = query.toLowerCase();
    setState(() {
      _results = widget.items.where((v) => v.name.toLowerCase().contains(lower)).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(width: 40, height: 4, decoration: BoxDecoration(color: kEyebrow.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AdminSpace.lg),
                child: Text(widget.title, style: AdminText.title),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AdminSpace.lg),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: adminInputDecoration('Search…').copyWith(prefixIcon: const Icon(Icons.search, size: 20)),
                  onChanged: _onQueryChanged,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _results.isEmpty
                    ? Center(child: Text('No results', style: AdminText.caption))
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _results.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, i) {
                          final v = _results[i];
                          return ListTile(
                            leading: AdminInitialsAvatar(name: v.name, size: 36),
                            title: Text(v.name),
                            subtitle: v.active ? null : const Text('Inactive'),
                            onTap: () => Navigator.pop(context, v),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
