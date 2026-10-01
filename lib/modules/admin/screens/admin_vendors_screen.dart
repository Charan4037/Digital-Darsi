import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../data/home_refresh_signal.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../services/admin_stats_refresh_signal.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart' show showMultiAreaPicker;
import 'admin_categories_screen.dart'
    show showCategoryPicker, showMultiCategoryPicker, CategoryPickResult;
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
    builder: (_) => _VendorPickerSheet(
      vendors: vendors,
      currentName: currentName,
      preferTelugu: preferTelugu,
    ),
  );
}

class _VendorPickerSheet extends StatefulWidget {
  final List<AdminVendorOption> vendors;
  final String? currentName;
  final bool preferTelugu;
  const _VendorPickerSheet({
    required this.vendors,
    required this.currentName,
    this.preferTelugu = false,
  });

  @override
  State<_VendorPickerSheet> createState() => _VendorPickerSheetState();
}

class _VendorPickerSheetState extends State<_VendorPickerSheet> {
  String _query = '';

  List<AdminVendorOption> get _filtered {
    final q = _query.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.vendors
        : widget.vendors.where(
            (v) =>
                v.name.toLowerCase().contains(q) ||
                (v.nameTe?.toLowerCase().contains(q) ?? false),
          );
    return [...list]..sort((a, b) => a.name.compareTo(b.name));
  }

  bool get _queryMatchesExisting => widget.vendors.any(
    (v) => v.name.toLowerCase() == _query.trim().toLowerCase(),
  );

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
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: kCardBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Select Vendor',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: kEyebrow),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: AdminSearchField(
                  hint: 'Search vendors…',
                  onChanged: (v) => setState(() => _query = v),
                ),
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
                          MaterialPageRoute(
                            builder: (_) => AdminAddEditVendorScreen(
                              initialName: _query.trim(),
                            ),
                          ),
                        );
                        if (created != null && context.mounted) {
                          Navigator.pop(context, created.name);
                        }
                      },
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: Text(
                        'Add "${_query.trim()}" as new vendor',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAdminPrimary,
                        side: const BorderSide(color: kAdminPrimary),
                      ),
                    ),
                  ),
                ),
              const Divider(height: 1),
              Expanded(
                child: _filtered.isEmpty
                    ? Center(
                        child: Text(
                          _query.trim().isEmpty
                              ? 'No vendors yet'
                              : 'No vendor matches "${_query.trim()}"',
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
                          final hasRealTelugu =
                              widget.preferTelugu &&
                              v.nameTe != null &&
                              v.nameTe!.trim().isNotEmpty &&
                              v.nameTe!.trim().toLowerCase() !=
                                  v.name.trim().toLowerCase();
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: kAdminPrimary.withValues(
                                alpha: 0.12,
                              ),
                              child: Text(
                                v.name.isNotEmpty
                                    ? v.name[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  color: kAdminPrimary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            title: Text(
                              hasRealTelugu ? v.nameTe! : v.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: kInk,
                              ),
                            ),
                            subtitle: hasRealTelugu
                                ? Text(
                                    v.name,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: kEyebrow,
                                    ),
                                  )
                                : null,
                            trailing: isCurrent
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: kAdminPrimary,
                                  )
                                : null,
                            onTap: () => Navigator.pop(context, v.name),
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

/// Modal vendor picker that returns the selected [AdminVendorOption] itself
/// (id + name), not just a name — for callers that need a real `vendorId`
/// FK (e.g. a preorder rule scoped to a vendor) rather than the Products
/// form's auto-create-by-name field, which is what [showVendorPicker]
/// above is for. No "add new vendor" affordance here — scoping a rule to a
/// vendor implies the vendor already exists.
Future<AdminVendorOption?> showVendorOptionPicker(
  BuildContext context, {
  required List<AdminVendorOption> vendors,
  int? selectedId,
}) {
  return showModalBottomSheet<AdminVendorOption>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        _VendorOptionPickerSheet(vendors: vendors, selectedId: selectedId),
  );
}

class _VendorOptionPickerSheet extends StatefulWidget {
  final List<AdminVendorOption> vendors;
  final int? selectedId;
  const _VendorOptionPickerSheet({required this.vendors, this.selectedId});

  @override
  State<_VendorOptionPickerSheet> createState() =>
      _VendorOptionPickerSheetState();
}

class _VendorOptionPickerSheetState extends State<_VendorOptionPickerSheet> {
  String _query = '';

  List<AdminVendorOption> get _filtered {
    final q = _query.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.vendors
        : widget.vendors.where(
            (v) =>
                v.name.toLowerCase().contains(q) ||
                (v.nameTe?.toLowerCase().contains(q) ?? false),
          );
    return [...list]..sort((a, b) => a.name.compareTo(b.name));
  }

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
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: kCardBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Select Vendor',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: kEyebrow),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: AdminSearchField(
                  hint: 'Search vendors…',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _filtered.isEmpty
                    ? Center(
                        child: Text(
                          _query.trim().isEmpty
                              ? 'No vendors yet'
                              : 'No vendor matches "${_query.trim()}"',
                          style: const TextStyle(fontSize: 13, color: kEyebrow),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _filtered.length,
                        itemBuilder: (ctx, i) {
                          final v = _filtered[i];
                          final isCurrent = v.id == widget.selectedId;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: kAdminPrimary.withValues(
                                alpha: 0.12,
                              ),
                              child: Text(
                                v.name.isNotEmpty
                                    ? v.name[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  color: kAdminPrimary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            title: Text(
                              v.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: kInk,
                              ),
                            ),
                            trailing: isCurrent
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: kAdminPrimary,
                                  )
                                : null,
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

  // Newest-first by default — "what just got added" is the common admin
  // workflow; alphabetical is opt-in via the sort menu.
  String _sort = 'newest';
  static const _sortLabels = {
    'newest': 'Newest first',
    'oldest': 'Oldest first',
    'name_asc': 'Name A–Z',
    'name_desc': 'Name Z–A',
  };

  @override
  void initState() {
    super.initState();
    _load();
    _loadStats();
    _api
        .getMyPermissions()
        .then((v) {
          if (mounted)
            setState(() => _canWrite = v['vendors']?.canWrite ?? false);
        })
        .catchError((_) {});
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
        areaIds: AdminAreaScope.selectedAreaIds,
        sort: _sort,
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

  /// Dashboard stats give the "X/Y Active" badge without a second endpoint
  /// dedicated to it — best-effort, ignore failure. Re-called (not just
  /// fetched once in initState) after anything that changes the vendor
  /// count or active-status (add, edit, toggle) so the badge never goes
  /// stale until the admin happens to leave and re-enter this screen.
  Future<void> _loadStats() async {
    try {
      final d = await _api.getDashboard(areaIds: AdminAreaScope.selectedAreaIds);
      if (mounted) setState(() => _stats = d.stats);
    } catch (_) {}
  }

  void _onSearchChanged(String v) {
    _search = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _pickSort() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SortPickerSheet(options: _sortLabels, selected: _sort),
    );
    if (result != null && result != _sort) {
      setState(() => _sort = result);
      _load();
    }
  }

  Future<void> _toggleActive(AdminVendor vendor) async {
    final next = !vendor.active;
    try {
      await _api.updateVendorStatus(vendor.id, next);
      if (!mounted) return;
      setState(() => vendor.active = next);
      _showSnack(
        next ? '${vendor.name} activated' : '${vendor.name} deactivated',
      );
      _loadStats();
      AdminStatsRefreshSignal.markDirty();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? kDanger : kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<void> _openVendorForm({AdminVendor? vendor}) async {
    final result = await Navigator.push<AdminVendor>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminAddEditVendorScreen(vendor: vendor),
      ),
    );
    if (result == null || !mounted) return;
    _showSnack(
      vendor == null ? '"${result.name}" added' : '"${result.name}" updated',
    );
    _load();
    _loadStats();
    // The Dashboard tab's own vendor count is a separate fetch that already
    // happened before this vendor existed — it won't notice on its own
    // since it lives in an IndexedStack and is never re-initState'd on tab
    // switch. See AdminStatsRefreshSignal.
    AdminStatsRefreshSignal.markDirty();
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
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: kAdminPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(
              AdminSpace.lg,
              0,
              AdminSpace.lg,
              AdminSpace.md,
            ),
            child: Column(
              children: [
                AdminSearchField(
                  hint: 'Search vendors or city…',
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: AdminSpace.sm),
                Row(
                  children: [
                    Expanded(
                      child: Align(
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
                    ),
                    Material(
                      color: kAdminPrimarySoft,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _pickSort,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          child: Icon(Icons.sort_rounded, size: 18, color: kAdminPrimary),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: kAdminPrimary),
                  )
                : _accessDenied
                ? AdminAccessDeniedState(onRefresh: _load)
                : _error != null
                ? AdminErrorState(message: _error!, onRetry: _load)
                : _vendors.isEmpty
                ? const AdminEmptyState(
                    icon: Icons.storefront_outlined,
                    title: 'No vendors found',
                  )
                : RefreshIndicator(
                    color: kAdminPrimary,
                    onRefresh: _load,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (!_loadingMore &&
                            _meta.hasMore &&
                            n.metrics.pixels >
                                n.metrics.maxScrollExtent - 200) {
                          _load(append: true);
                        }
                        return false;
                      },
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AdminSpace.lg,
                          AdminSpace.lg,
                          AdminSpace.lg,
                          100,
                        ),
                        itemCount: _vendors.length + (_loadingMore ? 1 : 0),
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AdminSpace.sm),
                        itemBuilder: (ctx, i) {
                          if (i >= _vendors.length) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: CircularProgressIndicator(
                                  color: kAdminPrimary,
                                ),
                              ),
                            );
                          }
                          return _VendorCard(
                            vendor: _vendors[i],
                            canWrite: _canWrite,
                            onTap: () =>
                                Navigator.of(context, rootNavigator: true).push(
                                  MaterialPageRoute(
                                    builder: (_) => AdminVendorDetailScreen(
                                      vendorId: _vendors[i].id,
                                    ),
                                  ),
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
              label: const Text(
                'Add Vendor',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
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
  const _VendorCard({
    required this.vendor,
    required this.canWrite,
    required this.onTap,
    required this.onToggle,
    required this.onEdit,
  });

  String _fmt(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  // Same manual dd/MM/yyyy + hh:mm AM/PM style as
  // AdminOrderDetailScreen._fmtDate, kept consistent across the admin module.
  String _fmtJoined(DateTime d) {
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    final hour12 = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
    final hh = hour12.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '$day/$month/${d.year} at $hh:$mm $period';
  }

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AdminThumb(
            url: null,
            size: 56,
            fallbackIcon: Icons.storefront_rounded,
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        vendor.name,
                        style: AdminText.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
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
                if (vendor.sortOrder != 0) ...[
                  const SizedBox(height: 4),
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
                if (vendor.city.isNotEmpty || vendor.rating > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (vendor.city.isNotEmpty) vendor.city,
                      if (vendor.rating > 0) '★ ${vendor.rating.toStringAsFixed(1)}',
                    ].join(' · '),
                    style: AdminText.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  '${vendor.products} products · ${vendor.orders} orders · ${_fmt(vendor.revenue)}',
                  style: AdminText.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (vendor.phone.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    vendor.phone,
                    style: AdminText.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.event_rounded, size: 12, color: kMuted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Joined ${_fmtJoined(vendor.joinedAt)}',
                        style: AdminText.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                vendor.areas.isEmpty
                    ? const StatusPill(label: 'Not visible in any area yet', color: kDanger, dense: true)
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final area in vendor.areas) _AreaChip(area.name),
                        ],
                      ),
              ],
            ),
          ),
          if (canWrite)
            Column(
              children: [
                AdminIconAction(
                  icon: Icons.edit_outlined,
                  color: kAdminPrimary,
                  onTap: onEdit,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Small pill for one area a vendor serves — a location pin + name, so a
/// vendor's coverage reads at a glance instead of blending into a plain
/// caption line. Wrapped alongside its siblings in [_VendorCard] so several
/// areas stay scannable rather than truncating into one comma-joined string.
class _AreaChip extends StatelessWidget {
  final String name;
  const _AreaChip(this.name);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: kAdminPrimarySoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_on_rounded, size: 11, color: kAdminPrimary),
          const SizedBox(width: 3),
          Text(name, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kAdminPrimary)),
        ],
      ),
    );
  }
}

/// Sort-option picker — same bottom-sheet shape as [showAreaPicker]'s
/// single-select mode (drag handle, title + close row, divider, radio
/// `ListTile`s) rather than a default-Material `PopupMenuButton`, so it
/// looks like it belongs to this app instead of stock Flutter chrome.
class _SortPickerSheet extends StatelessWidget {
  final Map<String, String> options;
  final String selected;
  const _SortPickerSheet({required this.options, required this.selected});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: kCardBorder, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Sort by', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: kInk)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final e in options.entries)
                    ListTile(
                      leading: Icon(
                        e.key == selected ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: e.key == selected ? kAdminPrimary : kEyebrow,
                      ),
                      title: Text(e.value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
                      onTap: () => Navigator.pop(context, e.key),
                    ),
                ],
              ),
            ),
          ],
        ),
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
  State<AdminAddEditVendorScreen> createState() =>
      _AdminAddEditVendorScreenState();
}

class _AdminAddEditVendorScreenState extends State<AdminAddEditVendorScreen>
    with SingleTickerProviderStateMixin {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _nameTeCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _sortOrderCtrl;
  late TabController _localeTabController;
  late bool _active;
  late List<int> _selectedAreaIds;
  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  bool _saving = false;
  String? _saveError;

  // Fail-closed: every write control stays disabled/hidden until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    final v = widget.vendor;
    _nameCtrl = TextEditingController(
      text: v?.name ?? widget.initialName ?? '',
    );
    _nameTeCtrl = TextEditingController(text: v?.nameTe ?? '');
    _phoneCtrl = TextEditingController(text: v?.phone ?? '');
    _addressCtrl = TextEditingController(text: v?.address ?? '');
    _sortOrderCtrl = TextEditingController(
      text: v == null || v.sortOrder == 0 ? '' : '${v.sortOrder}',
    );
    _localeTabController = TabController(length: 2, vsync: this)
      ..addListener(() => setState(() {}));
    _active = v?.active ?? true;
    _selectedAreaIds = v?.areas.map((a) => a.id).toList() ?? [];
    _api
        .getMyPermissions()
        .then((p) {
          if (mounted)
            setState(() => _canWrite = p['vendors']?.canWrite ?? false);
        })
        .catchError((_) {});
    _api.getAreaOptions().then((areas) {
      if (mounted) setState(() {
        // Merge in this vendor's own current areas (with their real names,
        // straight from the vendor record) alongside whatever the picker's
        // scoped option list returned. Without this, editing a vendor while
        // the admin dashboard's area filter is narrowed to a subset (e.g.
        // "Podili" only) makes getAreaOptions() silently drop any area the
        // vendor already has outside that filter (e.g. "Darsi") — the chip
        // for it then has nothing to match against and falls back to the
        // generic "Area #<id>" placeholder instead of the real name, even
        // though the vendor genuinely still belongs to that area.
        final merged = {for (final a in areas) a.id: a};
        for (final a in v?.areas ?? const <AdminAreaOption>[]) {
          merged.putIfAbsent(a.id, () => a);
        }
        _areas = merged.values.toList();
        _loadingAreas = false;
        // New vendor, no area chosen yet: default to Darsi instead of
        // leaving it "not visible in any area" until an admin remembers to
        // pick one — matches the same default new-arrivals backfill applies
        // to pre-existing vendors on the backend.
        if (v == null && _selectedAreaIds.isEmpty) {
          for (final area in areas) {
            if (area.name.trim().toLowerCase() == 'darsi') {
              _selectedAreaIds = [area.id];
              break;
            }
          }
        }
      });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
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
          areaIds: _selectedAreaIds,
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
          areaIds: _selectedAreaIds,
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
                decoration: BoxDecoration(
                  color: kAdminPrimarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.visibility_outlined,
                      size: 16,
                      color: kAdminPrimary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You have view-only access to Vendors.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: kAdminPrimary,
                        ),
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
                decoration: BoxDecoration(
                  color: kDangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _saveError!,
                  style: const TextStyle(fontSize: 13, color: kDanger),
                ),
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
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                tabs: const [
                  Tab(text: 'English'),
                  Tab(text: 'తెలుగు'),
                ],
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
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Name is required'
                      : null,
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: kAdminPrimarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: kAdminPrimary,
                    ),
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
                decoration: adminInputDecoration(
                  '10-digit mobile number',
                ).copyWith(counterText: ''),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return null;
                  return t.length == 10
                      ? null
                      : 'Mobile number must be 10 digits';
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
                  Switch.adaptive(
                    value: _active,
                    activeThumbColor: kAdminPrimary,
                    onChanged: !_canWrite
                        ? null
                        : (v) => setState(() => _active = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Areas',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: (!_canWrite || _loadingAreas) ? null : () async {
                  final result = await showMultiAreaPicker(
                    context,
                    areas: _areas,
                    title: 'Select Areas This Vendor Serves',
                    initialSelectedIds: _selectedAreaIds,
                  );
                  if (result == null) return;
                  setState(() => _selectedAreaIds = result.map((a) => a.id).toList());
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kCardBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedAreaIds.isEmpty ? Icons.map_outlined : Icons.map_rounded,
                        size: 18,
                        color: _selectedAreaIds.isEmpty ? kEyebrow : kAdminPrimary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _loadingAreas
                            ? const Text('Loading areas…', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                            : Text(
                                _selectedAreaIds.isEmpty
                                    ? 'Not visible in any area yet'
                                    : '${_selectedAreaIds.length} area${_selectedAreaIds.length == 1 ? '' : 's'} selected',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: _selectedAreaIds.isEmpty ? FontWeight.w500 : FontWeight.w700,
                                  color: _selectedAreaIds.isEmpty ? kEyebrow : kInk,
                                ),
                              ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
                    ],
                  ),
                ),
              ),
            ),
            if (_selectedAreaIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _selectedAreaIds.map((id) {
                  final match = _areas.where((a) => a.id == id);
                  final name = match.isEmpty ? 'Area #$id' : match.first.name;
                  return Chip(
                    label: Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    backgroundColor: kAdminPrimarySoft,
                    deleteIcon: _canWrite ? const Icon(Icons.close_rounded, size: 16) : null,
                    onDeleted: !_canWrite ? null : () => setState(() => _selectedAreaIds.remove(id)),
                  );
                }).toList(),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'This vendor\'s products won\'t show to any customer until at least one area is selected.',
                  style: AdminText.caption,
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
            if (isEdit) ...[
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  await Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute(
                      builder: (_) => AdminVendorCategoryPrioritiesScreen(
                        vendorId: widget.vendor!.id,
                        vendorName: widget.vendor!.name,
                        canWrite: _canWrite,
                      ),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: kAdminPrimarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.category_rounded,
                        size: 18,
                        color: kAdminPrimary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Set priority or areas per category',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: kAdminPrimary,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: kAdminPrimary,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Override the priority above, or restrict this vendor to specific areas, for individual categories — e.g. rank first in "Vegetables" while a different vendor ranks first in "Dairy", or keep "Groceries" Darsi-only.',
                style: AdminText.caption,
              ),
            ],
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

/// Manages one vendor's per-category priority overrides — reached from the
/// vendor Add/Edit form's "Set a different priority per category" link.
/// A category with no override here keeps using the vendor's global
/// [AdminVendor.sortOrder]; see VendorCategorySortOrder on the backend.
class AdminVendorCategoryPrioritiesScreen extends StatefulWidget {
  final int vendorId;
  final String vendorName;
  final bool canWrite;
  const AdminVendorCategoryPrioritiesScreen({
    super.key,
    required this.vendorId,
    required this.vendorName,
    required this.canWrite,
  });

  @override
  State<AdminVendorCategoryPrioritiesScreen> createState() =>
      _AdminVendorCategoryPrioritiesScreenState();
}

class _AdminVendorCategoryPrioritiesScreenState
    extends State<AdminVendorCategoryPrioritiesScreen> {
  final _api = AdminApiService();
  List<AdminVendorCategorySortOrder> _all = [];
  bool _loading = true;
  String? _error;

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
      final overrides = await _api.getVendorCategoryPriorities(widget.vendorId);
      if (!mounted) return;
      setState(() {
        _all = overrides;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  /// Groups overrides created together via the "scope to several categories
  /// at once" bulk-add (same non-null `groupId`) so the list shows one card
  /// per logical priority instead of N nearly-identical ones. An override
  /// with no groupId (a normal single add) is always its own singleton
  /// group, keyed by its own id so unrelated overrides that happen to share
  /// a priority never get merged.
  List<List<AdminVendorCategorySortOrder>> get _groups {
    final byKey = <String, List<AdminVendorCategorySortOrder>>{};
    final order = <String>[];
    for (final o in _all) {
      final key = o.groupId ?? 'single-${o.id}';
      if (!byKey.containsKey(key)) {
        byKey[key] = [];
        order.add(key);
      }
      byKey[key]!.add(o);
    }
    return order.map((k) => byKey[k]!).toList();
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? kDanger : kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _openAddEdit({AdminVendorCategorySortOrder? override}) async {
    // Always a (created, skipped) pair, even for a plain single edit/add —
    // simpler for the caller than branching on "was this a bulk save or
    // not". `skipped` is only ever non-empty for a bulk multi-category add
    // where some categories already had a priority for this vendor.
    final result = await Navigator.of(context, rootNavigator: true)
        .push<
          ({
            List<AdminVendorCategorySortOrder> created,
            List<(int, String)> skipped,
          })
        >(
          MaterialPageRoute(
            builder: (_) => _AdminAddEditVendorCategoryPriorityScreen(
              vendorId: widget.vendorId,
              existing: override,
              canWrite: widget.canWrite,
            ),
          ),
        );
    if (result != null && mounted) {
      setState(() {
        for (final created in result.created) {
          _all.removeWhere((o) => o.id == created.id);
        }
        _all.addAll(result.created);
      });
      if (result.skipped.isNotEmpty) {
        final names = result.skipped.map((s) => s.$2).join(', ');
        _showSnack(
          '${result.created.length} added; skipped ${result.skipped.length} already prioritized: $names',
        );
      }
    }
  }

  /// Extends a bulk-created group with more categories — the alternative to
  /// re-adding the whole priority from scratch just to cover categories
  /// missed the first time.
  Future<void> _addToGroup(List<AdminVendorCategorySortOrder> group) async {
    final groupId = group.first.groupId;
    if (groupId == null) return;
    List<AdminCategory> categories;
    try {
      // Scoped to this vendor's own categories, not the global tree — a
      // priority override only makes sense for a category this vendor
      // actually sells in.
      categories = await _api.getVendorCategories(widget.vendorId);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
      return;
    }
    if (!mounted) return;
    final excludeIds = group.map((o) => o.categoryId).toSet();
    final picked = await showMultiCategoryPicker(
      context,
      categories: categories,
      excludeIds: excludeIds,
      title: 'Add Categories',
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    try {
      final result = await _api.addCategoriesToVendorPriorityGroup(
        widget.vendorId,
        groupId,
        picked.map((r) => r.id).whereType<int>().toList(),
      );
      if (!mounted) return;
      setState(() {
        for (final created in result.created) {
          _all.removeWhere((o) => o.id == created.id);
        }
        _all.addAll(result.created);
      });
      if (result.skipped.isNotEmpty) {
        final names = result.skipped.map((s) => s.$2).join(', ');
        _showSnack(
          '${result.created.length} added; skipped ${result.skipped.length} already prioritized: $names',
        );
      } else {
        _showSnack(
          'Added ${result.created.length} categor${result.created.length == 1 ? 'y' : 'ies'}',
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _toggleActive(
    AdminVendorCategorySortOrder override,
    bool active,
  ) async {
    final prev = override.active;
    setState(() => override.active = active);
    try {
      await _api.setVendorCategoryPriorityStatus(
        widget.vendorId,
        override.id,
        active,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => override.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminVendorCategorySortOrder override) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Category Priority',
      message:
          'Remove the "${override.categoryName ?? 'Category #${override.categoryId}'}" priority override? That category will fall back to this vendor\'s global priority.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteVendorCategoryPriority(widget.vendorId, override.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((o) => o.id == override.id));
      _showSnack('Category priority removed');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('${widget.vendorName} — Category Priority & Areas'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _error != null
          ? AdminErrorState(message: _error!, onRetry: _load)
          : RefreshIndicator(
              color: kAdminPrimary,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AdminSpace.lg,
                  AdminSpace.lg,
                  AdminSpace.lg,
                  100,
                ),
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: kAdminPrimarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'In a category with a priority set here, this vendor ranks by that number instead of its global priority — lower shows first. '
                      'Categories with no override below keep using the global priority set on the vendor\'s own page.',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: kAdminPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: AdminSpace.md),
                  if (_all.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: AdminEmptyState(
                        icon: Icons.category_outlined,
                        title: 'No category overrides',
                        message:
                            'Every category uses this vendor\'s global priority.',
                      ),
                    )
                  else
                    ...(() {
                      final groups = _groups;
                      return List.generate(groups.length, (i) {
                        final group = groups[i];
                        if (group.length == 1) {
                          final override = group.first;
                          return Padding(
                            padding: const EdgeInsets.only(
                              bottom: AdminSpace.sm,
                            ),
                            child: _VendorCategoryPriorityCard(
                              priorityOverride: override,
                              canWrite: widget.canWrite,
                              onToggleActive: (v) => _toggleActive(override, v),
                              onEdit: () => _openAddEdit(override: override),
                              onDelete: () => _delete(override),
                            ),
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                          child: _GroupedVendorCategoryPriorityCard(
                            overrides: group,
                            canWrite: widget.canWrite,
                            onToggleActive: _toggleActive,
                            onEdit: (o) => _openAddEdit(override: o),
                            onDelete: _delete,
                            onAddCategories: () => _addToGroup(group),
                          ),
                        );
                      });
                    })(),
                ],
              ),
            ),
      floatingActionButton: !widget.canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddEdit(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Add Category Priority',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
    );
  }
}

class _VendorCategoryPriorityCard extends StatelessWidget {
  final AdminVendorCategorySortOrder priorityOverride;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _VendorCategoryPriorityCard({
    required this.priorityOverride,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: kAdminPrimarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.category_rounded,
              color: kAdminPrimary,
              size: 18,
            ),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        priorityOverride.categoryName ??
                            'Category #${priorityOverride.categoryId}',
                        style: AdminText.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      'Priority ${priorityOverride.sortOrder}',
                      style: AdminText.title.copyWith(color: kAdminPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Switch.adaptive(
                      value: priorityOverride.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: canWrite ? onToggleActive : null,
                    ),
                    Text(
                      priorityOverride.active ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: priorityOverride.active
                            ? kAdminPrimary
                            : kEyebrow,
                      ),
                    ),
                    const Spacer(),
                    if (canWrite) ...[
                      AdminIconAction(
                        icon: Icons.edit_outlined,
                        color: kAdminPrimary,
                        onTap: onEdit,
                      ),
                      AdminIconAction(
                        icon: Icons.delete_outline_rounded,
                        color: kDanger.withValues(alpha: 0.75),
                        onTap: onDelete,
                      ),
                    ],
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

/// One card for every override sharing a bulk-add's `groupId` — same
/// priority, collapsed by default with just an "N categories" summary, and
/// an expandable list of the individual category rows underneath. Each row
/// stays fully independent (its own Active switch, edit, delete) once
/// expanded — the grouping is display-only.
class _GroupedVendorCategoryPriorityCard extends StatefulWidget {
  final List<AdminVendorCategorySortOrder> overrides;
  final bool canWrite;
  final void Function(AdminVendorCategorySortOrder override, bool active)
  onToggleActive;
  final void Function(AdminVendorCategorySortOrder override) onEdit;
  final void Function(AdminVendorCategorySortOrder override) onDelete;
  final VoidCallback onAddCategories;
  const _GroupedVendorCategoryPriorityCard({
    required this.overrides,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
    required this.onAddCategories,
  });

  @override
  State<_GroupedVendorCategoryPriorityCard> createState() =>
      _GroupedVendorCategoryPriorityCardState();
}

class _GroupedVendorCategoryPriorityCardState
    extends State<_GroupedVendorCategoryPriorityCard> {
  bool _expanded = false;

  AdminVendorCategorySortOrder get _first => widget.overrides.first;

  @override
  Widget build(BuildContext context) {
    final activeCount = widget.overrides.where((o) => o.active).length;
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: kAdminPrimarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.category_rounded,
                    color: kAdminPrimary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: AdminSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Category priority override',
                              style: AdminText.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            'Priority ${_first.sortOrder}',
                            style: AdminText.title.copyWith(
                              color: kAdminPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: kAdminPrimarySoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.category_outlined,
                                  size: 11,
                                  color: kAdminPrimary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${widget.overrides.length} categories',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: kAdminPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$activeCount active',
                            style: const TextStyle(
                              fontSize: 11,
                              color: kEyebrow,
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            _expanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            color: kEyebrow,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: kCardBorder),
            ...widget.overrides.map(
              (o) => Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        o.categoryName ?? 'Category #${o.categoryId}',
                        style: AdminText.body.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Switch.adaptive(
                      value: o.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: widget.canWrite
                          ? (v) => widget.onToggleActive(o, v)
                          : null,
                    ),
                    if (widget.canWrite) ...[
                      AdminIconAction(
                        icon: Icons.edit_outlined,
                        color: kAdminPrimary,
                        onTap: () => widget.onEdit(o),
                      ),
                      AdminIconAction(
                        icon: Icons.delete_outline_rounded,
                        color: kDanger.withValues(alpha: 0.75),
                        onTap: () => widget.onDelete(o),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.canWrite) ...[
              const SizedBox(height: 10),
              const Divider(height: 1, color: kCardBorder),
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: widget.onAddCategories,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_circle_outline_rounded,
                        size: 16,
                        color: kAdminPrimary,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Add Category',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: kAdminPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _AdminAddEditVendorCategoryPriorityScreen extends StatefulWidget {
  final int vendorId;
  final AdminVendorCategorySortOrder? existing;
  final bool canWrite;
  const _AdminAddEditVendorCategoryPriorityScreen({
    required this.vendorId,
    this.existing,
    required this.canWrite,
  });

  @override
  State<_AdminAddEditVendorCategoryPriorityScreen> createState() =>
      _AdminAddEditVendorCategoryPriorityScreenState();
}

class _AdminAddEditVendorCategoryPriorityScreenState
    extends State<_AdminAddEditVendorCategoryPriorityScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _sortOrderCtrl;
  late bool _active;
  int? _categoryId;
  String? _categoryName;
  // Only used when adding new overrides (not editing an existing one) — lets
  // the admin apply the same priority to several categories at once via
  // showMultiCategoryPicker; the backend fans it out into one independent
  // override row per category (skipping any that already have one).
  List<CategoryPickResult> _selectedCategories = [];
  List<AdminCategory> _categories = [];
  bool _loadingCategories = true;
  bool _saving = false;
  String? _saveError;
  // Area narrowing (separate from priority/rank above) — see
  // Models/Catalog/VendorCategoryArea.cs on the backend. Empty = no
  // override, this category follows the vendor's own areas.
  List<int> _selectedAreaIds = [];
  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  // Guards against a race on Save: in edit mode, the existing area override
  // loads asynchronously in initState — until it lands, _selectedAreaIds is
  // still its empty initial value, and saving early would wrongly CLEAR a
  // real override the admin never touched. True immediately for a new/bulk
  // override, since there's nothing pre-existing there to lose.
  late bool _categoryAreasReady;

  @override
  void initState() {
    super.initState();
    final o = widget.existing;
    _sortOrderCtrl = TextEditingController(
      text: o != null ? '${o.sortOrder}' : '',
    );
    _active = o?.active ?? true;
    _categoryId = o?.categoryId;
    _categoryName = o?.categoryName;
    // Scoped to this vendor's own categories, not the global tree — a
    // priority override only makes sense for a category this vendor
    // actually sells in.
    _api
        .getVendorCategories(widget.vendorId)
        .then((cats) {
          if (mounted)
            setState(() {
              _categories = cats;
              _loadingCategories = false;
            });
        })
        .catchError((_) {
          if (mounted) setState(() => _loadingCategories = false);
        });
    // Scoped to this vendor's own serviceable areas, not every area
    // system-wide — a category area override can only ever narrow BELOW
    // the vendor's own areas, never outside them (same reasoning as the
    // product form's own "Restrict to Areas" picker).
    _api.getVendorDetail(widget.vendorId).then((detail) {
      if (mounted) setState(() {
        _areas = detail.areas;
        _loadingAreas = false;
      });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
    // Edit mode: prefill this category's existing area override, if any.
    _categoryAreasReady = !(_isEdit && _categoryId != null);
    if (_isEdit && _categoryId != null) {
      _api.getVendorCategoryAreas(widget.vendorId).then((byCategory) {
        if (mounted) {
          setState(() {
            _selectedAreaIds = (byCategory[_categoryId] ?? const [])
                .map((a) => a.id)
                .toList();
            _categoryAreasReady = true;
          });
        }
      }).catchError((_) {
        // Failed to load the existing override — leave _categoryAreasReady
        // false so Save skips touching areas rather than risk clearing one
        // it never actually saw.
      });
    }
  }

  @override
  void dispose() {
    _sortOrderCtrl.dispose();
    super.dispose();
  }

  bool get _isEdit => widget.existing != null;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isEdit && _categoryId == null) {
      setState(() => _saveError = 'Please select a category.');
      return;
    }
    if (!_isEdit && _selectedCategories.isEmpty) {
      setState(() => _saveError = 'Please select at least one category.');
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final sortOrder = int.tryParse(_sortOrderCtrl.text.trim()) ?? 0;

    try {
      if (_isEdit) {
        final saved = await _api.updateVendorCategoryPriority(
          widget.vendorId,
          widget.existing!.id,
          categoryId: _categoryId!,
          sortOrder: sortOrder,
          active: _active,
        );
        if (_categoryAreasReady) {
          await _api.setVendorCategoryAreas(widget.vendorId, _categoryId!, _selectedAreaIds);
        }
        if (!mounted) return;
        Navigator.pop(context, (created: [saved], skipped: <(int, String)>[]));
      } else {
        final result = await _api.createVendorCategoryPrioritiesBulk(
          widget.vendorId,
          categoryIds: _selectedCategories.map((c) => c.id!).toList(),
          sortOrder: sortOrder,
          active: _active,
        );
        // Same area restriction applies to every category just created in
        // this batch — mirrors how sortOrder/active are shared across them.
        for (final row in result.created) {
          await _api.setVendorCategoryAreas(widget.vendorId, row.categoryId, _selectedAreaIds);
        }
        if (!mounted) return;
        Navigator.pop(context, result);
      }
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
    final isEdit = widget.existing != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Category Priority' : 'Add Category Priority',
        actions: [
          if (widget.canWrite)
            TextButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: kAdminPrimary,
                      ),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(
                        color: kAdminPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AdminSpace.lg),
            children: [
              if (_saveError != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: kDangerSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _saveError!,
                    style: const TextStyle(fontSize: 13, color: kDanger),
                  ),
                ),
                const SizedBox(height: AdminSpace.md),
              ],
              AdminFieldLabel(
                label: _isEdit ? 'Category *' : 'Categories *',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: (!widget.canWrite || _loadingCategories || _saving)
                      ? null
                      : () async {
                          if (_isEdit) {
                            final result = await showCategoryPicker(
                              context,
                              categories: _categories,
                              title: 'Scope Priority to Category',
                              selectedId: _categoryId,
                            );
                            if (result == null) return;
                            setState(() {
                              _categoryId = result.id;
                              _categoryName = result.name;
                            });
                          } else {
                            // Multi-select for a new override — the backend fans
                            // this out into one independent row per category,
                            // skipping any that already have a priority.
                            final result = await showMultiCategoryPicker(
                              context,
                              categories: _categories,
                              title: 'Scope Priority to Categories',
                              initialSelected: _selectedCategories,
                            );
                            if (result == null) return;
                            setState(() => _selectedCategories = result);
                          }
                        },
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kCardBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          (_isEdit
                                  ? _categoryId != null
                                  : _selectedCategories.isNotEmpty)
                              ? Icons.category_rounded
                              : Icons.category_outlined,
                          size: 18,
                          color:
                              (_isEdit
                                  ? _categoryId != null
                                  : _selectedCategories.isNotEmpty)
                              ? kAdminPrimary
                              : kEyebrow,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _loadingCategories
                              ? const Text(
                                  'Loading categories…',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: kEyebrow,
                                  ),
                                )
                              : Text(
                                  _isEdit
                                      ? (_categoryId != null
                                            ? (_categoryName ??
                                                  'Category #$_categoryId')
                                            : 'Select a category')
                                      : (_selectedCategories.isEmpty
                                            ? 'Select categories'
                                            : '${_selectedCategories.length} categor${_selectedCategories.length == 1 ? 'y' : 'ies'} selected'),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight:
                                        (_isEdit
                                            ? _categoryId != null
                                            : _selectedCategories.isNotEmpty)
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color:
                                        (_isEdit
                                            ? _categoryId != null
                                            : _selectedCategories.isNotEmpty)
                                        ? kInk
                                        : kEyebrow,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: kEyebrow,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!_isEdit && _selectedCategories.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _selectedCategories
                      .map(
                        (c) => Chip(
                          label: Text(
                            c.name,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          backgroundColor: kAdminPrimarySoft,
                          deleteIcon: const Icon(Icons.close_rounded, size: 14),
                          onDeleted: !widget.canWrite
                              ? null
                              : () => setState(
                                  () =>
                                      _selectedCategories = _selectedCategories
                                          .where((s) => s.id != c.id)
                                          .toList(),
                                ),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Applies the same priority to each selected category as an independent override — categories that already have one for this vendor are skipped.',
                  style: TextStyle(fontSize: 11.5, color: kEyebrow),
                ),
              ],
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Priority *',
                child: TextFormField(
                  controller: _sortOrderCtrl,
                  enabled: widget.canWrite,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: adminInputDecoration(
                    'e.g. 1 (lower shows first)',
                  ),
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '');
                    if (n == null || n < 1) return 'Enter a positive number';
                    return null;
                  },
                ),
              ),
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Restrict to Areas (optional)',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: (!widget.canWrite || _loadingAreas) ? null : () async {
                    final result = await showMultiAreaPicker(
                      context,
                      areas: _areas,
                      title: 'Restrict This Category to Areas',
                      initialSelectedIds: _selectedAreaIds,
                    );
                    if (result == null) return;
                    setState(() => _selectedAreaIds = result.map((a) => a.id).toList());
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kCardBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _selectedAreaIds.isEmpty ? Icons.map_outlined : Icons.map_rounded,
                          size: 18,
                          color: _selectedAreaIds.isEmpty ? kEyebrow : kAdminPrimary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _loadingAreas
                              ? const Text('Loading areas…', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                              : Text(
                                  _selectedAreaIds.isEmpty
                                      ? "No override — follows the vendor's own areas"
                                      : '${_selectedAreaIds.length} area${_selectedAreaIds.length == 1 ? '' : 's'} only',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: _selectedAreaIds.isEmpty ? FontWeight.w500 : FontWeight.w700,
                                    color: _selectedAreaIds.isEmpty ? kEyebrow : kInk,
                                  ),
                                ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AdminSpace.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Active', style: AdminText.title),
                  Switch.adaptive(
                    value: _active,
                    activeThumbColor: kAdminPrimary,
                    onChanged: !widget.canWrite
                        ? null
                        : (v) => setState(() => _active = v),
                  ),
                ],
              ),
              const SizedBox(height: AdminSpace.xl),
              if (widget.canWrite)
                AdminFilledButton(
                  label: 'Save Category Priority',
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
