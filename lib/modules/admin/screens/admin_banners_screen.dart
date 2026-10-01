import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../data/home_refresh_signal.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart' show showMultiAreaPicker;
import 'admin_categories_screen.dart' show showCategoryPicker;
import 'admin_preorder_screen.dart' show showProductPicker;

class AdminBannersScreen extends StatefulWidget {
  const AdminBannersScreen({super.key});

  @override
  State<AdminBannersScreen> createState() => _AdminBannersScreenState();
}

class _AdminBannersScreenState extends State<AdminBannersScreen>
    with SingleTickerProviderStateMixin {
  final _api = AdminApiService();
  late TabController _tabController;
  final _siteKeys = kBannerSiteKeys.keys.toList();

  List<AdminBanner> _all = [];
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: Add/Edit/Delete/Reorder affordances stay hidden until the
  // server confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _siteKeys.length, vsync: this);
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['banners']?.canWrite ?? false);
    }).catchError((_) {});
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
      _accessDenied = false;
    });
    try {
      final banners = await _api.getBanners(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _all = banners;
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

  List<AdminBanner> _forSite(String siteKey) {
    final list = _all.where((b) => b.siteKey == siteKey).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? kDanger : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  void _openAddEdit({AdminBanner? banner, required String siteKey}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => AdminAddEditBannerScreen(
        banner: banner,
        siteKey: siteKey,
        nextSortOrder: _forSite(siteKey).length,
      )),
    );
    if (result == true && mounted) _load();
  }

  Future<void> _delete(AdminBanner banner) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Delete Banner',
      message: 'Delete "${banner.title ?? 'this banner'}"?',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteBanner(banner.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((b) => b.id == banner.id));
      _showSnack('Banner deleted');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _move(String siteKey, int index, int delta) async {
    final list = _forSite(siteKey);
    final newIndex = index + delta;
    if (newIndex < 0 || newIndex >= list.length) return;
    final a = list[index];
    final b = list[newIndex];
    final aOrder = a.sortOrder;
    final bOrder = b.sortOrder;
    setState(() {
      a.sortOrder = bOrder;
      b.sortOrder = aOrder;
    });
    try {
      await _api.reorderBanners([(id: a.id, sortOrder: a.sortOrder), (id: b.id, sortOrder: b.sortOrder)]);
      HomeRefreshSignal.markDirty();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        a.sortOrder = aOrder;
        b.sortOrder = bOrder;
      });
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        'Promotional Banners',
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: kAdminPrimary,
          unselectedLabelColor: kEyebrow,
          indicatorColor: kAdminPrimary,
          labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          tabs: _siteKeys.map((k) => Tab(text: kBannerSiteKeys[k])).toList(),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _accessDenied
              ? AdminAccessDeniedState(onRefresh: _load)
              : _error != null
              ? AdminErrorState(message: _error!, onRetry: _load)
              : TabBarView(
                  controller: _tabController,
                  children: _siteKeys.map((siteKey) {
                    final list = _forSite(siteKey);
                    return RefreshIndicator(
                      color: kAdminPrimary,
                      onRefresh: _load,
                      child: list.isEmpty
                          ? ListView(
                              padding: const EdgeInsets.only(top: 120),
                              children: [
                                AdminEmptyState(
                                  icon: Icons.image_outlined,
                                  title: 'No banners for ${kBannerSiteKeys[siteKey]} yet',
                                ),
                              ],
                            )
                          : ListView.separated(
                              // 100 alone assumes no system nav inset — on
                              // gesture-nav devices that inset stacks on top
                              // of the FAB's own height, leaving the last
                              // card partly hidden behind it.
                              padding: EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, 100 + MediaQuery.of(context).padding.bottom),
                              itemCount: list.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                              itemBuilder: (ctx, i) {
                                final banner = list[i];
                                return _BannerCard(
                                  banner: banner,
                                  canWrite: _canWrite,
                                  canMoveUp: i != 0,
                                  canMoveDown: i != list.length - 1,
                                  onMoveUp: () => _move(siteKey, i, -1),
                                  onMoveDown: () => _move(siteKey, i, 1),
                                  onEdit: () => _openAddEdit(banner: banner, siteKey: siteKey),
                                  onDelete: () => _delete(banner),
                                );
                              },
                            ),
                    );
                  }).toList(),
                ),
      floatingActionButton: !_canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddEdit(siteKey: _siteKeys[_tabController.index]),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Banner', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  final AdminBanner banner;
  final bool canWrite;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _BannerCard({
    required this.banner,
    required this.canWrite,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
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
              width: 84,
              height: 60,
              child: AdminThumb(url: banner.imageUrl, size: 60, fallbackIcon: Icons.image_outlined),
            ),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  banner.title?.isNotEmpty == true ? banner.title! : '(no title)',
                  style: AdminText.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (banner.subtitle != null && banner.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(banner.subtitle!, style: AdminText.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
                const SizedBox(height: 4),
                if (banner.vendorId != null)
                  _BannerAreaTag(icon: Icons.storefront_outlined, label: 'Via ${banner.vendorName ?? 'vendor #${banner.vendorId}'}')
                else if (banner.areas.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final area in banner.areas)
                        _BannerAreaTag(icon: Icons.location_on_rounded, label: area.name),
                    ],
                  )
                else
                  const _BannerAreaTag(icon: Icons.public_rounded, label: 'Visible everywhere'),
                const SizedBox(height: 4),
                if (canWrite)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdminIconAction(icon: Icons.arrow_upward_rounded, color: canMoveUp ? kEyebrow : kEyebrow.withValues(alpha: 0.3), onTap: canMoveUp ? onMoveUp : null),
                      AdminIconAction(icon: Icons.arrow_downward_rounded, color: canMoveDown ? kEyebrow : kEyebrow.withValues(alpha: 0.3), onTap: canMoveDown ? onMoveDown : null),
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

/// Small pill for a banner card's area scoping — same shape/styling as
/// every other area chip in the admin app (see AdminVendorsScreen's
/// `_AreaChip`).
class _BannerAreaTag extends StatelessWidget {
  final IconData icon;
  final String label;
  const _BannerAreaTag({required this.icon, required this.label});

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

class AdminAddEditBannerScreen extends StatefulWidget {
  final AdminBanner? banner;
  final String siteKey;
  final int nextSortOrder;
  const AdminAddEditBannerScreen({super.key, this.banner, required this.siteKey, required this.nextSortOrder});

  @override
  State<AdminAddEditBannerScreen> createState() => _AdminAddEditBannerScreenState();
}

class _AdminAddEditBannerScreenState extends State<AdminAddEditBannerScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleCtrl;
  late TextEditingController _subtitleCtrl;
  late TextEditingController _linkCtrl;
  late String _siteKey;
  File? _pickedImage;
  bool _saving = false;
  String? _saveError;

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
  // Flutter's "!_debugLocked" assertion (the pop meant for this screen's
  // route landing on the dropdown's pending route, and vice versa).
  bool get _editable => _canWrite && !_saving;

  @override
  void initState() {
    super.initState();
    final b = widget.banner;
    _titleCtrl = TextEditingController(text: b?.title ?? '');
    _subtitleCtrl = TextEditingController(text: b?.subtitle ?? '');
    _linkCtrl = TextEditingController(text: b?.linkUrl ?? '');
    _siteKey = b?.siteKey ?? widget.siteKey;
    _linkType = b?.linkType ?? AdminBannerLinkType.none;
    _categoryId = b?.categoryId;
    _categoryName = b?.categoryName;
    _productId = b?.productId;
    _productName = b?.productName;
    _vendorId = b?.vendorId;
    _vendorName = b?.vendorName;
    _selectedAreas = b?.areas ?? [];
    _api.getMyPermissions().then((p) {
      if (mounted) setState(() => _canWrite = p['banners']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    // Recommended banner size is 1200×450 (see the hint text below) — cap
    // well above that so quality survives resizing but a raw camera photo
    // still gets cut down before it's compressed and uploaded.
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1600,
      maxHeight: 600,
    );
    if (picked == null || !mounted) return;
    setState(() => _pickedImage = File(picked.path));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final isEdit = widget.banner != null;
    if (!isEdit && _pickedImage == null) {
      setState(() => _saveError = 'A banner image is required');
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

    final title = _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim();
    final subtitle = _subtitleCtrl.text.trim().isEmpty ? null : _subtitleCtrl.text.trim();
    final linkUrl = _linkType == AdminBannerLinkType.url ? _linkCtrl.text.trim() : null;
    final categoryId = _linkType == AdminBannerLinkType.category ? _categoryId : null;
    final productId = _linkType == AdminBannerLinkType.product ? _productId : null;
    final vendorId = _linkType == AdminBannerLinkType.vendor ? _vendorId : null;
    // A vendor-linked banner's scoping is derived from that vendor's own
    // areas, so explicit area ids are only meaningful when there's no vendor.
    final areaIds = vendorId != null ? <int>[] : _selectedAreas.map((a) => a.id).toList();

    try {
      if (isEdit) {
        await _api.updateBanner(
          widget.banner!.id,
          siteKey: _siteKey,
          imageFile: _pickedImage,
          title: title ?? '',
          subtitle: subtitle ?? '',
          linkType: _linkType,
          linkUrl: linkUrl,
          categoryId: categoryId,
          productId: productId,
          vendorId: vendorId,
          areaIds: areaIds,
        );
      } else {
        await _api.createBanner(
          siteKey: _siteKey,
          imageFile: _pickedImage!,
          title: title,
          subtitle: subtitle,
          linkType: _linkType,
          linkUrl: linkUrl,
          categoryId: categoryId,
          productId: productId,
          vendorId: vendorId,
          sortOrder: widget.nextSortOrder,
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

  /// Reuses the same drill-down parent/child tree + logo thumbnails as the
  /// Categories admin screen ([showCategoryPicker]) instead of a flat
  /// search list, so picking a banner's target category feels like every
  /// other category picker in the admin app.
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

  /// Reuses the same searchable, thumbnailed product picker the Preorder
  /// admin screen uses ([showProductPicker]) instead of a bespoke list.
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
  /// _pickVendor above) — most banners never touch this field since leaving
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
      title: 'Show this banner in',
    );
    if (result == null || !mounted) return;
    setState(() => _selectedAreas = result);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.banner != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Banner' : 'Add Banner',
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
                        'You have view-only access to Banners.',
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
              label: 'Banner Image *  (recommended 1200×450)',
              child: InkWell(
                onTap: !_editable ? null : _pickImage,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 140,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kAdminPrimarySoft)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: _pickedImage != null
                        ? Image.file(_pickedImage!, fit: BoxFit.cover, width: double.infinity)
                        : (widget.banner?.imageUrl != null && widget.banner!.imageUrl!.isNotEmpty)
                            ? Image.network(widget.banner!.imageUrl!, fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: kEyebrow)))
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
              label: 'Store Section *',
              child: DropdownButtonFormField<String>(
                initialValue: _siteKey,
                isExpanded: true,
                decoration: adminInputDecoration('Select store'),
                items: kBannerSiteKeys.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: !_editable ? null : (v) => setState(() => _siteKey = v ?? _siteKey),
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(label: 'Title', child: TextFormField(
              controller: _titleCtrl,
              enabled: _editable,
              decoration: adminInputDecoration('e.g. Fresh Vegetables'),
            )),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(label: 'Subtitle', child: TextFormField(
              controller: _subtitleCtrl,
              enabled: _editable,
              decoration: adminInputDecoration('e.g. Delivered in 30 minutes'),
            )),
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
                decoration: adminInputDecoration('Opened when the banner is tapped'),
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
            const SizedBox(height: AdminSpace.xl),
            if (_canWrite)
              AdminFilledButton(label: 'Save Banner', loading: _saving, onPressed: _saving ? null : _save),
          ],
        ),
        ),
      ),
    );
  }
}

/// A bottom-sheet picker with a search box that filters an in-memory list —
/// used for the vendor link picker. Category and product pickers reuse the
/// richer [showCategoryPicker]/[showProductPicker] from their own admin
/// screens instead (drill-down tree and paginated server search
/// respectively don't fit this simple client-side-filter shape).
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
