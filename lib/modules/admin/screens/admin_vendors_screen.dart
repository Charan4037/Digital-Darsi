import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../data/home_refresh_signal.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kInk, kCardBorder, kEyebrow;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';
import 'admin_vendor_detail_screen.dart';

/// Modal vendor picker for the product form's vendor field. Returns the
/// selected vendor's name, or a freshly-typed new name if the admin can't
/// find the vendor in the list (matches the backend's existing behavior of
/// auto-creating a `vendors` row for any name it hasn't seen — see
/// AdminGlobalProductsController.Create/Update). Returns null if dismissed.
///
/// [preferTelugu] shows each vendor's Telugu name as the primary label (with
/// the English name as a subtitle) instead of the other way round — pass
/// true when the caller's own content is currently on its Telugu tab, so the
/// picker reads consistently with the rest of the form.
Future<String?> showVendorPicker(
  BuildContext context, {
  required List<AdminVendorOption> vendors,
  String? currentName,
  bool preferTelugu = false,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _VendorPickerSheet(vendors: vendors, currentName: currentName, preferTelugu: preferTelugu),
  );
}

class _VendorPickerSheet extends StatefulWidget {
  final List<AdminVendorOption> vendors;
  final String? currentName;
  final bool preferTelugu;
  const _VendorPickerSheet({required this.vendors, required this.currentName, this.preferTelugu = false});

  @override
  State<_VendorPickerSheet> createState() => _VendorPickerSheetState();
}

class _VendorPickerSheetState extends State<_VendorPickerSheet> {
  String _query = '';

  List<AdminVendorOption> get _filtered {
    final q = _query.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.vendors
        : widget.vendors.where((v) =>
            v.name.toLowerCase().contains(q) || (v.nameTe?.toLowerCase().contains(q) ?? false));
    return [...list]..sort((a, b) => a.name.compareTo(b.name));
  }

  bool get _queryMatchesExisting => widget.vendors
      .any((v) => v.name.toLowerCase() == _query.trim().toLowerCase());

  @override
  Widget build(BuildContext context) {
    final showAddNew = _query.trim().isNotEmpty && !_queryMatchesExisting;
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
                  const Expanded(
                    child: Text('Select Vendor', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: kInk)),
                  ),
                  IconButton(icon: const Icon(Icons.close_rounded, color: kEyebrow), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: AdminSearchField(hint: 'Search vendors…', onChanged: (v) => setState(() => _query = v)),
            ),
            if (showAddNew)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final created = await Navigator.push<AdminVendor>(
                        context,
                        MaterialPageRoute(builder: (_) => AdminAddEditVendorScreen(initialName: _query.trim())),
                      );
                      if (created != null && context.mounted) {
                        Navigator.pop(context, created.name);
                      }
                    },
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text('Add "${_query.trim()}" as new vendor', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(foregroundColor: kAdminPrimary, side: const BorderSide(color: kAdminPrimary)),
                  ),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: _filtered.isEmpty
                  ? Center(
                      child: Text(
                        _query.trim().isEmpty ? 'No vendors yet' : 'No vendor matches "${_query.trim()}"',
                        style: const TextStyle(fontSize: 13, color: kEyebrow),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _filtered.length,
                      itemBuilder: (ctx, i) {
                        final v = _filtered[i];
                        final isCurrent = v.name == widget.currentName;
                        final hasRealTelugu = widget.preferTelugu &&
                            v.nameTe != null &&
                            v.nameTe!.trim().isNotEmpty &&
                            v.nameTe!.trim().toLowerCase() != v.name.trim().toLowerCase();
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: kAdminPrimary.withValues(alpha: 0.12),
                            child: Text(
                              v.name.isNotEmpty ? v.name[0].toUpperCase() : '?',
                              style: const TextStyle(color: kAdminPrimary, fontWeight: FontWeight.w800),
                            ),
                          ),
                          title: Text(
                            hasRealTelugu ? v.nameTe! : v.name,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk),
                          ),
                          subtitle: hasRealTelugu
                              ? Text(v.name, style: const TextStyle(fontSize: 11.5, color: kEyebrow))
                              : null,
                          trailing: isCurrent ? const Icon(Icons.check_circle_rounded, color: kAdminPrimary) : null,
                          onTap: () => Navigator.pop(context, v.name),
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

class AdminVendorsScreen extends StatefulWidget {
  const AdminVendorsScreen({super.key});

  @override
  State<AdminVendorsScreen> createState() => _AdminVendorsScreenState();
}

class _AdminVendorsScreenState extends State<AdminVendorsScreen> {
  final _api = AdminApiService();
  List<AdminVendor> _vendors = [];
  AdminPageMeta _meta = AdminPageMeta.empty;
  AdminStats _stats = AdminStats.zero;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _accessDenied = false;
  String _search = '';
  String _filter = 'All';
  Timer? _debounce;

  // Fail-closed: Add/Edit affordances stay hidden until the server confirms
  // write access — same convention used across the admin module.
  bool _canWrite = false;

  static const _filterValues = {'Active': 'active', 'Inactive': 'inactive'};

  @override
  void initState() {
    super.initState();
    _load();
    // Dashboard stats give the "X/Y Active" badge without a second endpoint
    // dedicated to it — best-effort, ignore failure.
    _api.getDashboard().then((d) {
      if (mounted) setState(() => _stats = d.stats);
    }).catchError((_) {});
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['vendors']?.canWrite ?? false);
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
      final result = await _api.getVendors(
        page: page,
        search: _search.isEmpty ? null : _search,
        status: _filterValues[_filter],
      );
      if (!mounted) return;
      setState(() {
        _vendors = append ? [..._vendors, ...result.items] : result.items;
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

  Future<void> _toggleActive(AdminVendor vendor) async {
    final next = !vendor.active;
    try {
      await _api.updateVendorStatus(vendor.id, next);
      if (!mounted) return;
      setState(() => vendor.active = next);
      _showSnack(next ? '${vendor.name} activated' : '${vendor.name} deactivated');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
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

  Future<void> _openVendorForm({AdminVendor? vendor}) async {
    final result = await Navigator.push<AdminVendor>(
      context,
      MaterialPageRoute(builder: (_) => AdminAddEditVendorScreen(vendor: vendor)),
    );
    if (result == null || !mounted) return;
    _showSnack(vendor == null ? '"${result.name}" added' : '"${result.name}" updated');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        'Vendors',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AdminSpace.lg),
            child: Center(
              child: Text(
                '${_stats.activeVendors}/${_stats.totalVendors} Active',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kAdminPrimary),
              ),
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
                AdminSearchField(hint: 'Search vendors or city…', onChanged: _onSearchChanged),
                const SizedBox(height: AdminSpace.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AdminFilterChips(
                    options: const ['All', 'Active', 'Inactive'],
                    selected: _filter,
                    onSelect: (f) {
                      setState(() => _filter = f);
                      _load();
                    },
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
                    : _vendors.isEmpty
                        ? const AdminEmptyState(icon: Icons.storefront_outlined, title: 'No vendors found')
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
                                padding: const EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, 100),
                                itemCount: _vendors.length + (_loadingMore ? 1 : 0),
                                separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                                itemBuilder: (ctx, i) {
                                  if (i >= _vendors.length) {
                                    return const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 16),
                                      child: Center(child: CircularProgressIndicator(color: kAdminPrimary)),
                                    );
                                  }
                                  return _VendorCard(
                                    vendor: _vendors[i],
                                    canWrite: _canWrite,
                                    onTap: () => Navigator.of(context, rootNavigator: true).push(
                                      MaterialPageRoute(builder: (_) => AdminVendorDetailScreen(vendorId: _vendors[i].id)),
                                    ),
                                    onToggle: () => _toggleActive(_vendors[i]),
                                    onEdit: () => _openVendorForm(vendor: _vendors[i]),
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
              onPressed: () => _openVendorForm(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              elevation: 2,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Vendor', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _VendorCard extends StatelessWidget {
  final AdminVendor vendor;
  final bool canWrite;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  const _VendorCard({required this.vendor, required this.canWrite, required this.onTap, required this.onToggle, required this.onEdit});

  String _fmt(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AdminThumb(url: null, size: 56, fallbackIcon: Icons.storefront_rounded),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(vendor.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    if (vendor.sortOrder != 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: kAdminPrimary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Priority ${vendor.sortOrder}',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kAdminPrimary),
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    Transform.scale(
                      scale: 0.78,
                      child: Switch.adaptive(
                        value: vendor.active,
                        activeThumbColor: kAdminPrimary,
                        onChanged: canWrite ? (_) => onToggle() : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${vendor.city} · ★ ${vendor.rating}',
                  style: AdminText.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  '${vendor.products} products · ${vendor.orders} orders · ${_fmt(vendor.revenue)}',
                  style: AdminText.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (vendor.phone.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(vendor.phone, style: AdminText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ],
            ),
          ),
          if (canWrite)
            Column(
              children: [
                AdminIconAction(icon: Icons.edit_outlined, color: kAdminPrimary, onTap: onEdit),
              ],
            ),
        ],
      ),
    );
  }
}

/// Add/Edit Vendor — English/Telugu name tabs, same pattern as the product
/// and category forms. Returns the created/updated [AdminVendor] on save, or
/// null if dismissed. [initialName] pre-fills the English name when opened
/// from the product form's vendor picker's "add new vendor" flow.
class AdminAddEditVendorScreen extends StatefulWidget {
  final AdminVendor? vendor;
  final String? initialName;
  const AdminAddEditVendorScreen({super.key, this.vendor, this.initialName});

  @override
  State<AdminAddEditVendorScreen> createState() => _AdminAddEditVendorScreenState();
}

class _AdminAddEditVendorScreenState extends State<AdminAddEditVendorScreen> with SingleTickerProviderStateMixin {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _nameTeCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _sortOrderCtrl;
  late TabController _localeTabController;
  late bool _active;
  bool _saving = false;
  String? _saveError;

  // Fail-closed: every write control stays disabled/hidden until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    final v = widget.vendor;
    _nameCtrl = TextEditingController(text: v?.name ?? widget.initialName ?? '');
    _nameTeCtrl = TextEditingController(text: v?.nameTe ?? '');
    _phoneCtrl = TextEditingController(text: v?.phone ?? '');
    _addressCtrl = TextEditingController(text: v?.address ?? '');
    _sortOrderCtrl = TextEditingController(text: v == null || v.sortOrder == 0 ? '' : '${v.sortOrder}');
    _localeTabController = TabController(length: 2, vsync: this)
      ..addListener(() => setState(() {}));
    _active = v?.active ?? true;
    _api.getMyPermissions().then((p) {
      if (mounted) setState(() => _canWrite = p['vendors']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nameTeCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _sortOrderCtrl.dispose();
    _localeTabController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final name = _nameCtrl.text.trim();
    final nameTe = _nameTeCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final address = _addressCtrl.text.trim();
    // Blank = no explicit priority (0 on the backend); a positive value
    // surfaces this vendor's products first on the home page — see
    // CategoryController.QueryCategoryProductsAsync.
    final sortOrder = int.tryParse(_sortOrderCtrl.text.trim()) ?? 0;

    try {
      final AdminVendor result;
      if (widget.vendor == null) {
        result = await _api.createVendor(
          name: name,
          nameTe: nameTe.isEmpty ? null : nameTe,
          phone: phone.isEmpty ? null : phone,
          address: address.isEmpty ? null : address,
          active: _active,
          sortOrder: sortOrder,
        );
      } else {
        result = await _api.updateVendor(
          widget.vendor!.id,
          name: name,
          nameTe: nameTe,
          phone: phone,
          address: address,
          active: _active,
          sortOrder: sortOrder,
        );
      }
      if (!mounted) return;
      // sortOrder feeds product ranking on the customer Home page (see the
      // comment above) — let Home know to refresh next time it's shown.
      HomeRefreshSignal.markDirty();
      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.vendor != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(isEdit ? 'Edit Vendor' : 'Add Vendor'),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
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
                        'You have view-only access to Vendors.',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kAdminPrimary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_saveError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: kDangerSoft, borderRadius: BorderRadius.circular(12)),
                child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: kDanger)),
              ),
              const SizedBox(height: 14),
            ],
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kCardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: TabBar(
                controller: _localeTabController,
                labelColor: kAdminPrimary,
                unselectedLabelColor: kEyebrow,
                indicatorColor: kAdminPrimary,
                labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                tabs: const [Tab(text: 'English'), Tab(text: 'తెలుగు')],
              ),
            ),
            const SizedBox(height: 14),
            if (_localeTabController.index == 0)
              AdminFieldLabel(
                label: 'Vendor Name *',
                child: TextFormField(
                  controller: _nameCtrl,
                  enabled: _canWrite,
                  decoration: adminInputDecoration('e.g. Sri Lakshmi Store'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 15, color: kAdminPrimary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Optional — leave blank to show the English name to Telugu-locale customers',
                        style: TextStyle(fontSize: 11.5, color: kAdminPrimary),
                      ),
                    ),
                  ],
                ),
              ),
              AdminFieldLabel(
                label: 'Vendor Name (Telugu)',
                child: TextFormField(
                  controller: _nameTeCtrl,
                  enabled: _canWrite,
                  decoration: adminInputDecoration('తెలుగులో విక్రేత పేరు'),
                ),
              ),
            ],
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Mobile Number',
              child: TextFormField(
                controller: _phoneCtrl,
                enabled: _canWrite,
                keyboardType: TextInputType.number,
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: adminInputDecoration('10-digit mobile number').copyWith(counterText: ''),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return null;
                  return t.length == 10 ? null : 'Mobile number must be 10 digits';
                },
              ),
            ),
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Address',
              child: TextFormField(
                controller: _addressCtrl,
                enabled: _canWrite,
                minLines: 2,
                maxLines: 4,
                decoration: adminInputDecoration('Enter Complete Shop address'),
              ),
            ),
            const SizedBox(height: 14),
            AdminCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Active', style: AdminText.title),
                  Switch.adaptive(value: _active, activeThumbColor: kAdminPrimary, onChanged: !_canWrite ? null : (v) => setState(() => _active = v)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Products visibility priority',
              child: TextFormField(
                controller: _sortOrderCtrl,
                enabled: _canWrite,
                keyboardType: TextInputType.number,
                decoration: adminInputDecoration('Leave blank for no priority'),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final n = int.tryParse(v.trim());
                  if (n == null || n < 0) return 'Enter a positive number';
                  return null;
                },
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Lower numbers show first. e.g. set to 1 to feature this vendor\'s products at the top of the home page, ahead of everyone else\'s.',
              style: AdminText.caption,
            ),
          ],
        ),
      ),
      bottomNavigationBar: !_canWrite
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: AdminFilledButton(
                  label: isEdit ? 'Save Changes' : 'Add Vendor',
                  onPressed: _save,
                  loading: _saving,
                ),
              ),
            ),
    );
  }
}
