import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted;
import '../models/admin_models.dart';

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

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _siteKeys.length, vsync: this);
    _load();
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
    });
    try {
      final banners = await _api.getBanners();
      if (!mounted) return;
      setState(() {
        _all = banners;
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

  List<AdminBanner> _forSite(String siteKey) {
    final list = _all.where((b) => b.siteKey == siteKey).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFFE85C4B) : kAdminPrimary,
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Banner', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Delete "${banner.title ?? 'this banner'}"?'),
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
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Promotional Banners', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: kInk)),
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
          : _error != null
              ? _ErrorState(message: _error!, onRetry: _load)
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
                                Center(
                                  child: Column(
                                    children: [
                                      Icon(Icons.image_outlined, size: 48, color: kEyebrow.withValues(alpha: 0.5)),
                                      const SizedBox(height: 12),
                                      Text('No banners for ${kBannerSiteKeys[siteKey]} yet', style: const TextStyle(fontSize: 13, color: kMuted)),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: list.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (ctx, i) {
                                final banner = list[i];
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kCardBorder)),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: SizedBox(
                                          width: 84,
                                          height: 60,
                                          child: (banner.imageUrl == null || banner.imageUrl!.isEmpty)
                                              ? Container(color: kAdminPrimary.withValues(alpha: 0.08), child: const Icon(Icons.image_outlined, color: kAdminPrimary))
                                              : Image.network(banner.imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: kAdminPrimary.withValues(alpha: 0.08), child: const Icon(Icons.broken_image_outlined, color: kEyebrow))),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(banner.title?.isNotEmpty == true ? banner.title! : '(no title)', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            if (banner.subtitle != null && banner.subtitle!.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(banner.subtitle!, style: const TextStyle(fontSize: 12, color: kMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            ],
                                            const SizedBox(height: 8),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                InkWell(
                                                  onTap: i == 0 ? null : () => _move(siteKey, i, -1),
                                                  child: Icon(Icons.arrow_upward_rounded, size: 18, color: i == 0 ? kCardBorder : kEyebrow),
                                                ),
                                                InkWell(
                                                  onTap: i == list.length - 1 ? null : () => _move(siteKey, i, 1),
                                                  child: Icon(Icons.arrow_downward_rounded, size: 18, color: i == list.length - 1 ? kCardBorder : kEyebrow),
                                                ),
                                                const SizedBox(width: 4),
                                                InkWell(
                                                  onTap: () => _openAddEdit(banner: banner, siteKey: siteKey),
                                                  child: const Icon(Icons.edit_rounded, size: 18, color: kAdminPrimary),
                                                ),
                                                const SizedBox(width: 4),
                                                InkWell(
                                                  onTap: () => _delete(banner),
                                                  child: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFE85C4B)),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    );
                  }).toList(),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddEdit(siteKey: _siteKeys[_tabController.index]),
        backgroundColor: kAdminPrimary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Banner', style: TextStyle(fontWeight: FontWeight.w700)),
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

  @override
  void initState() {
    super.initState();
    final b = widget.banner;
    _titleCtrl = TextEditingController(text: b?.title ?? '');
    _subtitleCtrl = TextEditingController(text: b?.subtitle ?? '');
    _linkCtrl = TextEditingController(text: b?.linkUrl ?? '');
    _siteKey = b?.siteKey ?? widget.siteKey;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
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
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final title = _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim();
    final subtitle = _subtitleCtrl.text.trim().isEmpty ? null : _subtitleCtrl.text.trim();
    final linkUrl = _linkCtrl.text.trim().isEmpty ? null : _linkCtrl.text.trim();

    try {
      if (isEdit) {
        await _api.updateBanner(
          widget.banner!.id,
          siteKey: _siteKey,
          imageFile: _pickedImage,
          title: title ?? '',
          subtitle: subtitle ?? '',
          linkUrl: linkUrl ?? '',
        );
      } else {
        await _api.createBanner(
          siteKey: _siteKey,
          imageFile: _pickedImage!,
          title: title,
          subtitle: subtitle,
          linkUrl: linkUrl,
          sortOrder: widget.nextSortOrder,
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

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.banner != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Text(isEdit ? 'Edit Banner' : 'Add Banner', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: kInk)),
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
              label: 'Banner Image *  (recommended 1200×450)',
              child: InkWell(
                onTap: _pickImage,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 140,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kCardBorder)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: _pickedImage != null
                        ? Image.file(_pickedImage!, fit: BoxFit.cover, width: double.infinity)
                        : (widget.banner?.imageUrl != null && widget.banner!.imageUrl!.isNotEmpty)
                            ? Image.network(widget.banner!.imageUrl!, fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: kEyebrow)))
                            : const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.add_photo_alternate_outlined, size: 30, color: kEyebrow),
                                    SizedBox(height: 6),
                                    Text('Tap to select an image', style: TextStyle(fontSize: 12, color: kEyebrow)),
                                  ],
                                ),
                              ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _Field(
              label: 'Store Section *',
              child: DropdownButtonFormField<String>(
                initialValue: _siteKey,
                isExpanded: true,
                decoration: _dec('Select store'),
                items: kBannerSiteKeys.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _siteKey = v ?? _siteKey),
              ),
            ),
            const SizedBox(height: 14),
            _Field(label: 'Title', child: TextFormField(
              controller: _titleCtrl,
              decoration: _dec('e.g. Fresh Vegetables'),
            )),
            const SizedBox(height: 14),
            _Field(label: 'Subtitle', child: TextFormField(
              controller: _subtitleCtrl,
              decoration: _dec('e.g. Delivered in 30 minutes'),
            )),
            const SizedBox(height: 14),
            _Field(label: 'Link URL', child: TextFormField(
              controller: _linkCtrl,
              decoration: _dec('Opened when the banner is tapped (optional)'),
            )),
          ],
        ),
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
