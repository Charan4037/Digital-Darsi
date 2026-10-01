import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk, kCardBorder;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';
import 'admin_categories_screen.dart' show showCategoryPicker, showMultiCategoryPicker, CategoryPickResult;

/// Admin CRUD for delivery/shipping tiers (Express, Normal, Free, or
/// whatever the admin configures) and their optional per-category price
/// overrides. A tier with no overrides always charges its global default
/// price; with overrides, whichever category in the customer's cart has the
/// highest applicable rate for that tier is what gets charged — see
/// DeliveryChargeService on the API side.
class AdminDeliveryTypesScreen extends StatefulWidget {
  const AdminDeliveryTypesScreen({super.key});

  @override
  State<AdminDeliveryTypesScreen> createState() => _AdminDeliveryTypesScreenState();
}

class _AdminDeliveryTypesScreenState extends State<AdminDeliveryTypesScreen> {
  final _api = AdminApiService();

  List<AdminDeliveryType> _all = [];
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
      if (mounted) setState(() => _canWrite = v['delivery_types']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final types = await _api.getDeliveryTypes(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _all = types;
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

  void _openAddEdit({AdminDeliveryType? deliveryType}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => _AdminAddEditDeliveryTypeScreen(deliveryType: deliveryType)),
    );
    if (result == true && mounted) _load();
  }

  void _openCategoryPrices(AdminDeliveryType deliveryType) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => AdminDeliveryTypeCategoryPricesScreen(deliveryType: deliveryType, canWrite: _canWrite)),
    );
    if (mounted) _load();
  }

  Future<void> _toggleActive(AdminDeliveryType deliveryType, bool active) async {
    final prev = deliveryType.active;
    setState(() => deliveryType.active = active);
    try {
      await _api.setDeliveryTypeStatus(deliveryType.id, active);
    } catch (e) {
      if (!mounted) return;
      setState(() => deliveryType.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminDeliveryType deliveryType) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Delivery Option',
      message: 'Remove "${deliveryType.name}"? It will stop appearing at checkout immediately, along with any category price overrides.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteDeliveryType(deliveryType.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((d) => d.id == deliveryType.id));
      _showSnack('Delivery option removed');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Delivery Charges'),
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
                              children: const [
                                AdminEmptyState(
                                  icon: Icons.local_shipping_outlined,
                                  title: 'No delivery options yet',
                                  message: 'Add options like Express or Normal Delivery — customers pick one at checkout.',
                                ),
                              ],
                            )
                          : ListView.separated(
                              // 100 alone assumes no system nav inset — on
                              // gesture-nav devices that inset stacks on top
                              // of the FAB's own height, leaving the last
                              // card partly hidden behind it.
                              padding: EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, 100 + MediaQuery.of(context).padding.bottom),
                              itemCount: _all.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                              itemBuilder: (ctx, i) {
                                final deliveryType = _all[i];
                                return _DeliveryTypeCard(
                                  deliveryType: deliveryType,
                                  canWrite: _canWrite,
                                  onToggleActive: (v) => _toggleActive(deliveryType, v),
                                  onEdit: () => _openAddEdit(deliveryType: deliveryType),
                                  onDelete: () => _delete(deliveryType),
                                  onCategoryPrices: () => _openCategoryPrices(deliveryType),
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
              label: const Text('Add Option', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _DeliveryTypeCard extends StatelessWidget {
  final AdminDeliveryType deliveryType;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onCategoryPrices;
  const _DeliveryTypeCard({
    required this.deliveryType,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
    required this.onCategoryPrices,
  });

  String get _priceLabel =>
      '₹${deliveryType.price.toStringAsFixed(deliveryType.price.truncateToDouble() == deliveryType.price ? 0 : 2)}';

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: kAdminPrimarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.local_shipping_outlined, color: kAdminPrimary, size: 20),
              ),
              const SizedBox(width: AdminSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(deliveryType.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        Text(_priceLabel, style: AdminText.title.copyWith(color: kAdminPrimary)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Delivers in ~${deliveryType.deliveryHours}h',
                      style: AdminText.subtitle,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (deliveryType.areaName != null)
                _DeliveryTypeTag(icon: Icons.location_on_rounded, label: deliveryType.areaName!),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onCategoryPrices,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: kAdminPrimarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.category_outlined, size: 11, color: kAdminPrimary),
                      const SizedBox(width: 4),
                      Text(
                        deliveryType.hasCategoryPrices
                            ? '${deliveryType.categoryPrices.length} category price override${deliveryType.categoryPrices.length == 1 ? '' : 's'}'
                            : 'No category overrides — tap to add',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kAdminPrimary),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.chevron_right_rounded, size: 13, color: kAdminPrimary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Switch.adaptive(
                value: deliveryType.active,
                activeThumbColor: kAdminPrimary,
                onChanged: canWrite ? onToggleActive : null,
              ),
              Text(
                deliveryType.active ? 'Active' : 'Inactive',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: deliveryType.active ? kAdminPrimary : kEyebrow,
                ),
              ),
              const Spacer(),
              if (canWrite) ...[
                AdminIconAction(icon: Icons.edit_outlined, color: kAdminPrimary, onTap: onEdit),
                AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: onDelete),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Small pill for a tier's area — same shape/styling as every other
/// area chip in the admin app (see AdminVendorsScreen's `_AreaChip`).
class _DeliveryTypeTag extends StatelessWidget {
  final IconData icon;
  final String label;
  const _DeliveryTypeTag({required this.icon, required this.label});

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
          ),
        ],
      ),
    );
  }
}

class _AdminAddEditDeliveryTypeScreen extends StatefulWidget {
  final AdminDeliveryType? deliveryType;
  const _AdminAddEditDeliveryTypeScreen({this.deliveryType});

  @override
  State<_AdminAddEditDeliveryTypeScreen> createState() => _AdminAddEditDeliveryTypeScreenState();
}

class _AdminAddEditDeliveryTypeScreenState extends State<_AdminAddEditDeliveryTypeScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _codeCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _descriptionCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _deliveryHoursCtrl;
  late TextEditingController _sortOrderCtrl;
  late bool _active;
  int? _areaId;
  String? _areaName;
  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  bool _saving = false;
  String? _saveError;

  // Fail-closed: every write control stays disabled until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    final d = widget.deliveryType;
    _codeCtrl = TextEditingController(text: d?.code ?? '');
    _nameCtrl = TextEditingController(text: d?.name ?? '');
    _descriptionCtrl = TextEditingController(text: d?.description ?? '');
    _priceCtrl = TextEditingController(
        text: d != null ? (d.price == d.price.truncateToDouble() ? d.price.toStringAsFixed(0) : d.price.toString()) : '');
    _deliveryHoursCtrl = TextEditingController(text: '${d?.deliveryHours ?? ''}');
    _sortOrderCtrl = TextEditingController(text: '${d?.sortOrder ?? 0}');
    _active = d?.active ?? true;
    _areaId = d?.areaId;
    _areaName = d?.areaName;
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['delivery_types']?.canWrite ?? false);
    }).catchError((_) {});
    _api.getAreaOptions().then((areas) {
      if (mounted) setState(() { _areas = areas; _loadingAreas = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _descriptionCtrl.dispose();
    _priceCtrl.dispose();
    _deliveryHoursCtrl.dispose();
    _sortOrderCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final code = _codeCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    final description = _descriptionCtrl.text.trim();
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    final deliveryHours = int.tryParse(_deliveryHoursCtrl.text.trim()) ?? 0;
    final sortOrder = int.tryParse(_sortOrderCtrl.text.trim()) ?? 0;

    try {
      if (widget.deliveryType != null) {
        await _api.updateDeliveryType(
          widget.deliveryType!.id,
          code: code,
          name: name,
          description: description.isEmpty ? null : description,
          price: price,
          deliveryHours: deliveryHours,
          areaId: _areaId,
          sortOrder: sortOrder,
          active: _active,
        );
      } else {
        await _api.createDeliveryType(
          code: code,
          name: name,
          description: description.isEmpty ? null : description,
          price: price,
          deliveryHours: deliveryHours,
          areaId: _areaId,
          sortOrder: sortOrder,
          active: _active,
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

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.deliveryType != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Delivery Option' : 'Add Delivery Option',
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
                        'You have view-only access to Delivery Charges.',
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
              label: 'Code *',
              child: TextFormField(
                controller: _codeCtrl,
                enabled: _canWrite,
                decoration: adminInputDecoration('e.g. express (unique, lowercase)'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Name *',
              child: TextFormField(
                controller: _nameCtrl,
                enabled: _canWrite,
                decoration: adminInputDecoration('e.g. Express Delivery'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Description',
              child: TextFormField(
                controller: _descriptionCtrl,
                enabled: _canWrite,
                decoration: adminInputDecoration('e.g. Orders deliver in 2 hours'),
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Global Default Price (₹) *',
              child: TextFormField(
                controller: _priceCtrl,
                enabled: _canWrite,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                decoration: adminInputDecoration('e.g. 20'),
                validator: (v) {
                  final n = double.tryParse(v?.trim() ?? '');
                  if (n == null) return 'Required';
                  if (n < 0) return 'Cannot be negative';
                  return null;
                },
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Charged when the cart has no item in a category with its own price override for this option.',
              style: TextStyle(fontSize: 11.5, color: kEyebrow),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Delivery Time (hours) *',
              child: TextFormField(
                controller: _deliveryHoursCtrl,
                enabled: _canWrite,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: adminInputDecoration('e.g. 2'),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null || n <= 0) return 'Required';
                  return null;
                },
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Area (optional)',
              child: AdminAreaField(
                areas: _areas,
                loadingAreas: _loadingAreas,
                selectedId: _areaId,
                selectedName: _areaName,
                enabled: _canWrite,
                emptyLabel: 'Offered in every area',
                pickerTitle: 'Restrict Tier to Area',
                onChanged: (area) => setState(() {
                  _areaId = area?.id;
                  _areaName = area?.name;
                }),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Leave unset to offer this delivery option everywhere.',
              style: TextStyle(fontSize: 11.5, color: kEyebrow),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Sort Order',
              child: TextFormField(
                controller: _sortOrderCtrl,
                enabled: _canWrite,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: adminInputDecoration('Lower shows first — default 0'),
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
                  onChanged: !_canWrite ? null : (v) => setState(() => _active = v),
                ),
              ],
            ),
            const SizedBox(height: AdminSpace.xl),
            if (_canWrite)
              AdminFilledButton(label: 'Save Delivery Option', loading: _saving, onPressed: _saving ? null : _save),
          ],
        ),
        ),
      ),
    );
  }
}

/// Manages a single delivery tier's per-category price overrides — reached
/// by tapping the "N category price overrides" chip on its card.
class AdminDeliveryTypeCategoryPricesScreen extends StatefulWidget {
  final AdminDeliveryType deliveryType;
  final bool canWrite;
  const AdminDeliveryTypeCategoryPricesScreen({super.key, required this.deliveryType, required this.canWrite});

  @override
  State<AdminDeliveryTypeCategoryPricesScreen> createState() => _AdminDeliveryTypeCategoryPricesScreenState();
}

class _AdminDeliveryTypeCategoryPricesScreenState extends State<AdminDeliveryTypeCategoryPricesScreen> {
  final _api = AdminApiService();
  List<AdminDeliveryTypeCategoryPrice> _all = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _all = List.of(widget.deliveryType.categoryPrices);
    _loading = false;
  }

  /// Groups overrides created together via the "scope to several categories
  /// at once" bulk-add (same non-null `groupId`) so the list shows one card
  /// per logical price policy instead of N nearly-identical ones — without
  /// this, one price applied to 100 categories would render as 100 full-
  /// height cards. An override with no groupId (a normal single add) is
  /// always its own singleton group, keyed by its own id so unrelated
  /// overrides that happen to share a price never get merged.
  List<List<AdminDeliveryTypeCategoryPrice>> get _groups {
    final byKey = <String, List<AdminDeliveryTypeCategoryPrice>>{};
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? kDanger : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  void _openAddEdit({AdminDeliveryTypeCategoryPrice? override}) async {
    // Always a (created, skipped) pair, even for a plain single edit/add —
    // simpler for the caller than branching on "was this a bulk save or
    // not". `skipped` is only ever non-empty for a bulk multi-category add
    // where some categories already had an override for this tier.
    final result = await Navigator.of(context, rootNavigator: true)
        .push<({List<AdminDeliveryTypeCategoryPrice> created, List<(int, String)> skipped})>(
      MaterialPageRoute(
        builder: (_) => _AdminAddEditCategoryPriceScreen(
          deliveryTypeId: widget.deliveryType.id,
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
          '${result.created.length} added; skipped ${result.skipped.length} already overridden: $names',
          error: false,
        );
      }
    }
  }

  /// Extends a bulk-created group with more categories — the alternative to
  /// re-adding the whole price override from scratch just to cover
  /// categories missed the first time.
  Future<void> _addToGroup(List<AdminDeliveryTypeCategoryPrice> group) async {
    final groupId = group.first.groupId;
    if (groupId == null) return;
    List<AdminCategory> categories;
    try {
      categories = await _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
      return;
    }
    if (!mounted) return;
    final excludeIds = group.map((o) => o.categoryId).whereType<int>().toSet();
    final picked = await showMultiCategoryPicker(
      context,
      categories: categories,
      excludeIds: excludeIds,
      title: 'Add Categories',
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    try {
      final result = await _api.addCategoriesToDeliveryTypePriceGroup(
        widget.deliveryType.id,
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
        _showSnack('${result.created.length} added; skipped ${result.skipped.length} already overridden: $names');
      } else {
        _showSnack('Added ${result.created.length} categor${result.created.length == 1 ? 'y' : 'ies'}');
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _toggleActive(AdminDeliveryTypeCategoryPrice override, bool active) async {
    final prev = override.active;
    setState(() => override.active = active);
    try {
      await _api.setDeliveryTypeCategoryPriceStatus(widget.deliveryType.id, override.id, active);
    } catch (e) {
      if (!mounted) return;
      setState(() => override.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminDeliveryTypeCategoryPrice override) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Category Price',
      message: 'Remove the "${override.categoryName ?? 'Category #${override.categoryId}'}" price override? That category will fall back to the global default price.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteDeliveryTypeCategoryPrice(widget.deliveryType.id, override.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((o) => o.id == override.id));
      _showSnack('Category price removed');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('${widget.deliveryType.name} — Category Prices'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _error != null
              ? AdminErrorState(message: _error!, onRetry: () => setState(() => _error = null))
              : ListView(
                  padding: const EdgeInsets.all(AdminSpace.lg),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(12)),
                      child: Text(
                        'When a cart has items from more than one of these categories, the highest applicable price is charged. '
                        'Items with no matching category use the global default (₹${widget.deliveryType.price.toStringAsFixed(0)}).',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kAdminPrimary),
                      ),
                    ),
                    const SizedBox(height: AdminSpace.md),
                    if (_all.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 60),
                        child: AdminEmptyState(
                          icon: Icons.category_outlined,
                          title: 'No category overrides',
                          message: 'Every category uses the global default price for this delivery option.',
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
                              padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                              child: _CategoryPriceCard(
                                priceOverride: override,
                                canWrite: widget.canWrite,
                                onToggleActive: (v) => _toggleActive(override, v),
                                onEdit: () => _openAddEdit(override: override),
                                onDelete: () => _delete(override),
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                            child: _GroupedCategoryPriceCard(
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
      floatingActionButton: !widget.canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddEdit(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Category Price', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _CategoryPriceCard extends StatelessWidget {
  final AdminDeliveryTypeCategoryPrice priceOverride;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _CategoryPriceCard({
    required this.priceOverride,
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
            decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.category_rounded, color: kAdminPrimary, size: 18),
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
                        priceOverride.categoryName ?? 'Category #${priceOverride.categoryId}',
                        style: AdminText.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '₹${priceOverride.price.toStringAsFixed(priceOverride.price.truncateToDouble() == priceOverride.price ? 0 : 2)}',
                      style: AdminText.title.copyWith(color: kAdminPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Switch.adaptive(
                      value: priceOverride.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: canWrite ? onToggleActive : null,
                    ),
                    Text(
                      priceOverride.active ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: priceOverride.active ? kAdminPrimary : kEyebrow,
                      ),
                    ),
                    const Spacer(),
                    if (canWrite) ...[
                      AdminIconAction(icon: Icons.edit_outlined, color: kAdminPrimary, onTap: onEdit),
                      AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: onDelete),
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

/// One card for every override sharing a bulk-add's `groupId` — same price,
/// collapsed by default with just an "N categories" summary, and an
/// expandable list of the individual category rows underneath. Each row
/// stays fully independent (its own Active switch, edit, delete) once
/// expanded — the grouping is display-only.
class _GroupedCategoryPriceCard extends StatefulWidget {
  final List<AdminDeliveryTypeCategoryPrice> overrides;
  final bool canWrite;
  final void Function(AdminDeliveryTypeCategoryPrice override, bool active) onToggleActive;
  final void Function(AdminDeliveryTypeCategoryPrice override) onEdit;
  final void Function(AdminDeliveryTypeCategoryPrice override) onDelete;
  final VoidCallback onAddCategories;
  const _GroupedCategoryPriceCard({
    required this.overrides,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
    required this.onAddCategories,
  });

  @override
  State<_GroupedCategoryPriceCard> createState() => _GroupedCategoryPriceCardState();
}

class _GroupedCategoryPriceCardState extends State<_GroupedCategoryPriceCard> {
  bool _expanded = false;

  AdminDeliveryTypeCategoryPrice get _first => widget.overrides.first;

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
                  decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.category_rounded, color: kAdminPrimary, size: 18),
                ),
                const SizedBox(width: AdminSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('Category price override', style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                          Text(
                            '₹${_first.price.toStringAsFixed(_first.price.truncateToDouble() == _first.price ? 0 : 2)}',
                            style: AdminText.title.copyWith(color: kAdminPrimary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(999)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.category_outlined, size: 11, color: kAdminPrimary),
                                const SizedBox(width: 4),
                                Text(
                                  '${widget.overrides.length} categories',
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kAdminPrimary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('$activeCount active', style: const TextStyle(fontSize: 11, color: kEyebrow)),
                          const Spacer(),
                          Icon(
                            _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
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
            ...widget.overrides.map((o) => Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          o.categoryName ?? 'Category #${o.categoryId}',
                          style: AdminText.body.copyWith(fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Switch.adaptive(
                        value: o.active,
                        activeThumbColor: kAdminPrimary,
                        onChanged: widget.canWrite ? (v) => widget.onToggleActive(o, v) : null,
                      ),
                      if (widget.canWrite) ...[
                        AdminIconAction(icon: Icons.edit_outlined, color: kAdminPrimary, onTap: () => widget.onEdit(o)),
                        AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: () => widget.onDelete(o)),
                      ],
                    ],
                  ),
                )),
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
                      Icon(Icons.add_circle_outline_rounded, size: 16, color: kAdminPrimary),
                      SizedBox(width: 6),
                      Text(
                        'Add Category',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kAdminPrimary),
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

class _AdminAddEditCategoryPriceScreen extends StatefulWidget {
  final int deliveryTypeId;
  final AdminDeliveryTypeCategoryPrice? existing;
  final bool canWrite;
  const _AdminAddEditCategoryPriceScreen({required this.deliveryTypeId, this.existing, required this.canWrite});

  @override
  State<_AdminAddEditCategoryPriceScreen> createState() => _AdminAddEditCategoryPriceScreenState();
}

class _AdminAddEditCategoryPriceScreenState extends State<_AdminAddEditCategoryPriceScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _priceCtrl;
  late bool _active;
  int? _categoryId;
  String? _categoryName;
  // Only used when adding new overrides (not editing an existing one) — lets
  // the admin apply the same price to several categories at once via
  // showMultiCategoryPicker; the backend fans it out into one independent
  // override row per category (skipping any that already have one).
  List<CategoryPickResult> _selectedCategories = [];
  List<AdminCategory> _categories = [];
  bool _loadingCategories = true;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final o = widget.existing;
    _priceCtrl = TextEditingController(
        text: o != null ? (o.price == o.price.truncateToDouble() ? o.price.toStringAsFixed(0) : o.price.toString()) : '');
    _active = o?.active ?? true;
    _categoryId = o?.categoryId;
    _categoryName = o?.categoryName;
    _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds).then((cats) {
      if (mounted) setState(() { _categories = cats; _loadingCategories = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingCategories = false);
    });
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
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

    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0;

    try {
      if (_isEdit) {
        final saved = await _api.updateDeliveryTypeCategoryPrice(
          widget.deliveryTypeId,
          widget.existing!.id,
          categoryId: _categoryId!,
          price: price,
          active: _active,
        );
        if (!mounted) return;
        Navigator.pop(context, (created: [saved], skipped: <(int, String)>[]));
      } else {
        final result = await _api.createDeliveryTypeCategoryPricesBulk(
          widget.deliveryTypeId,
          categoryIds: _selectedCategories.map((c) => c.id!).toList(),
          price: price,
          active: _active,
        );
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
        isEdit ? 'Edit Category Price' : 'Add Category Price',
        actions: [
          if (widget.canWrite)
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
            if (_saveError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: kDangerSoft, borderRadius: BorderRadius.circular(12)),
                child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: kDanger)),
              ),
              const SizedBox(height: AdminSpace.md),
            ],
            AdminFieldLabel(
              label: _isEdit ? 'Category *' : 'Categories *',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: (!widget.canWrite || _loadingCategories || _saving) ? null : () async {
                  if (_isEdit) {
                    final result = await showCategoryPicker(
                      context,
                      categories: _categories,
                      title: 'Scope Price to Category',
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
                    // skipping any that already have an override.
                    final result = await showMultiCategoryPicker(
                      context,
                      categories: _categories,
                      title: 'Scope Price to Categories',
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
                        (_isEdit ? _categoryId != null : _selectedCategories.isNotEmpty) ? Icons.category_rounded : Icons.category_outlined,
                        size: 18,
                        color: (_isEdit ? _categoryId != null : _selectedCategories.isNotEmpty) ? kAdminPrimary : kEyebrow,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _loadingCategories
                            ? const Text('Loading categories…', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                            : Text(
                                _isEdit
                                    ? (_categoryId != null ? (_categoryName ?? 'Category #$_categoryId') : 'Select a category')
                                    : (_selectedCategories.isEmpty
                                        ? 'Select categories'
                                        : '${_selectedCategories.length} categor${_selectedCategories.length == 1 ? 'y' : 'ies'} selected'),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: (_isEdit ? _categoryId != null : _selectedCategories.isNotEmpty) ? FontWeight.w700 : FontWeight.w500,
                                  color: (_isEdit ? _categoryId != null : _selectedCategories.isNotEmpty) ? kInk : kEyebrow,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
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
                children: _selectedCategories.map((c) => Chip(
                  label: Text(c.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  backgroundColor: kAdminPrimarySoft,
                  deleteIcon: const Icon(Icons.close_rounded, size: 14),
                  onDeleted: !widget.canWrite ? null : () => setState(() => _selectedCategories = _selectedCategories.where((s) => s.id != c.id).toList()),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                )).toList(),
              ),
              const SizedBox(height: 4),
              const Text(
                'Applies the same price to each selected category as an independent override — categories that already have one for this tier are skipped.',
                style: TextStyle(fontSize: 11.5, color: kEyebrow),
              ),
            ],
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Price (₹) *',
              child: TextFormField(
                controller: _priceCtrl,
                enabled: widget.canWrite,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                decoration: adminInputDecoration('e.g. 50'),
                validator: (v) {
                  final n = double.tryParse(v?.trim() ?? '');
                  if (n == null) return 'Required';
                  if (n < 0) return 'Cannot be negative';
                  return null;
                },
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
                  onChanged: !widget.canWrite ? null : (v) => setState(() => _active = v),
                ),
              ],
            ),
            const SizedBox(height: AdminSpace.xl),
            if (widget.canWrite)
              AdminFilledButton(label: 'Save Category Price', loading: _saving, onPressed: _saving ? null : _save),
          ],
        ),
        ),
      ),
    );
  }
}
