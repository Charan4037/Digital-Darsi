import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk, kCardBorder;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';
import 'admin_categories_screen.dart' show showCategoryPicker, showMultiCategoryPicker, CategoryPickResult;

class AdminExtraChargesScreen extends StatefulWidget {
  const AdminExtraChargesScreen({super.key});

  @override
  State<AdminExtraChargesScreen> createState() => _AdminExtraChargesScreenState();
}

class _AdminExtraChargesScreenState extends State<AdminExtraChargesScreen> {
  final _api = AdminApiService();

  List<AdminExtraCharge> _all = [];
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
      if (mounted) setState(() => _canWrite = v['extra_charges']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final charges = await _api.getExtraCharges(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _all = charges;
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

  /// Groups rows created together via the "scope to several categories at
  /// once" bulk-add (same non-null `groupId`) so the list shows one card per
  /// logical charge instead of N nearly-identical ones — without this, a
  /// charge scoped to 100 categories would render as 100 full-height cards.
  /// A row with no groupId (a normal single/cart-wide add) is always its
  /// own singleton group, keyed by its own id so unrelated charges that
  /// happen to share a name/amount never get merged.
  List<List<AdminExtraCharge>> get _groups {
    final byKey = <String, List<AdminExtraCharge>>{};
    final order = <String>[];
    for (final c in _all) {
      final key = c.groupId ?? 'single-${c.id}';
      if (!byKey.containsKey(key)) {
        byKey[key] = [];
        order.add(key);
      }
      byKey[key]!.add(c);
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

  void _openAddEdit({AdminExtraCharge? charge}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => _AdminAddEditExtraChargeScreen(charge: charge)),
    );
    if (result == true && mounted) _load();
  }

  /// Extends a bulk-created group with more categories — the alternative to
  /// re-adding the whole charge from scratch just to cover categories missed
  /// the first time.
  Future<void> _addToGroup(List<AdminExtraCharge> group) async {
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
    final excludeIds = group.map((c) => c.categoryId).whereType<int>().toSet();
    final picked = await showMultiCategoryPicker(
      context,
      categories: categories,
      excludeIds: excludeIds,
      title: 'Add Categories',
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    try {
      await _api.addCategoriesToExtraChargeGroup(
        groupId,
        picked.map((r) => r.id).whereType<int>().toList(),
      );
      if (!mounted) return;
      _showSnack('Added ${picked.length} categor${picked.length == 1 ? 'y' : 'ies'}');
      _load();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _toggleActive(AdminExtraCharge charge, bool active) async {
    final prev = charge.active;
    setState(() => charge.active = active);
    try {
      await _api.setExtraChargeStatus(charge.id, active);
    } catch (e) {
      if (!mounted) return;
      setState(() => charge.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminExtraCharge charge) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Charge',
      message: 'Remove "${charge.name}"? It will stop applying to customer carts immediately.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteExtraCharge(charge.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((c) => c.id == charge.id));
      _showSnack('Charge removed');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Extra Charges'),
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
                                  icon: Icons.receipt_long_outlined,
                                  title: 'No extra charges yet',
                                  message: 'Add charges like Handling or Processing Fee — they apply to every customer\'s cart automatically.',
                                ),
                              ],
                            )
                          : Builder(builder: (context) {
                              final groups = _groups;
                              return ListView.separated(
                                // 100 alone assumes no system nav inset — on
                                // gesture-nav devices that inset stacks on
                                // top of the FAB's own height, leaving the
                                // last card's bottom row (switch/edit/delete)
                                // still hidden behind it.
                                padding: EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, 100 + MediaQuery.of(context).padding.bottom),
                                itemCount: groups.length,
                                separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                                itemBuilder: (ctx, i) {
                                  final group = groups[i];
                                  if (group.length == 1) {
                                    final charge = group.first;
                                    return _ExtraChargeCard(
                                      charge: charge,
                                      canWrite: _canWrite,
                                      onToggleActive: (v) => _toggleActive(charge, v),
                                      onEdit: () => _openAddEdit(charge: charge),
                                      onDelete: () => _delete(charge),
                                    );
                                  }
                                  return _GroupedExtraChargeCard(
                                    charges: group,
                                    canWrite: _canWrite,
                                    onToggleActive: _toggleActive,
                                    onEdit: (c) => _openAddEdit(charge: c),
                                    onDelete: _delete,
                                    onAddCategories: () => _addToGroup(group),
                                  );
                                },
                              );
                            }),
                    ),
      floatingActionButton: !_canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddEdit(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Charge', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _ExtraChargeCard extends StatelessWidget {
  final AdminExtraCharge charge;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ExtraChargeCard({
    required this.charge,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
  });

  String get _amountLabel => charge.isPercentage
      ? '${charge.amount.toStringAsFixed(charge.amount.truncateToDouble() == charge.amount ? 0 : 2)}%'
      : '₹${charge.amount.toStringAsFixed(charge.amount.truncateToDouble() == charge.amount ? 0 : 2)}';

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Row(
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
            child: Icon(
              charge.isPercentage ? Icons.percent_rounded : Icons.currency_rupee_rounded,
              color: kAdminPrimary,
              size: 20,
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
                      child: Text(charge.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    Text(_amountLabel, style: AdminText.title.copyWith(color: kAdminPrimary)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  charge.isPercentage
                      ? (charge.isCategoryScoped
                          ? 'Percentage of "${charge.categoryName}" items in cart'
                          : 'Percentage of cart subtotal')
                      : 'Fixed amount',
                  style: AdminText.subtitle,
                ),
                if (charge.areaName != null || charge.isCategoryScoped || charge.hasCartValueRange) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (charge.areaName != null)
                        _ChargeTag(icon: Icons.location_on_rounded, label: charge.areaName!),
                      if (charge.isCategoryScoped)
                        _ChargeTag(icon: Icons.category_outlined, label: charge.categoryName ?? 'Category #${charge.categoryId}'),
                      if (charge.hasCartValueRange)
                        _ChargeTag(icon: Icons.price_change_outlined, label: charge.cartValueRangeLabel!),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    Switch.adaptive(
                      value: charge.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: canWrite ? onToggleActive : null,
                    ),
                    Text(
                      charge.active ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: charge.active ? kAdminPrimary : kEyebrow,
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

/// Small pill used for a charge card's category/cart-value-range badges.
class _ChargeTag extends StatelessWidget {
  final IconData icon;
  final String label;
  const _ChargeTag({required this.icon, required this.label});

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

/// One card for every row sharing a bulk-add's `groupId` — same charge name/
/// amount, collapsed by default with just an "N categories" summary, and an
/// expandable list of the individual category rows underneath. Each row
/// stays fully independent (its own Active switch, edit, delete) once
/// expanded — the grouping is display-only.
class _GroupedExtraChargeCard extends StatefulWidget {
  final List<AdminExtraCharge> charges;
  final bool canWrite;
  final void Function(AdminExtraCharge charge, bool active) onToggleActive;
  final void Function(AdminExtraCharge charge) onEdit;
  final void Function(AdminExtraCharge charge) onDelete;
  final VoidCallback onAddCategories;
  const _GroupedExtraChargeCard({
    required this.charges,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
    required this.onAddCategories,
  });

  @override
  State<_GroupedExtraChargeCard> createState() => _GroupedExtraChargeCardState();
}

class _GroupedExtraChargeCardState extends State<_GroupedExtraChargeCard> {
  bool _expanded = false;

  AdminExtraCharge get _first => widget.charges.first;

  String get _amountLabel => _first.isPercentage
      ? '${_first.amount.toStringAsFixed(_first.amount.truncateToDouble() == _first.amount ? 0 : 2)}%'
      : '₹${_first.amount.toStringAsFixed(_first.amount.truncateToDouble() == _first.amount ? 0 : 2)}';

  @override
  Widget build(BuildContext context) {
    final activeCount = widget.charges.where((c) => c.active).length;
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
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(12)),
                  child: Icon(
                    _first.isPercentage ? Icons.percent_rounded : Icons.currency_rupee_rounded,
                    color: kAdminPrimary,
                    size: 20,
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
                            child: Text(_first.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                          Text(_amountLabel, style: AdminText.title.copyWith(color: kAdminPrimary)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (_first.areaName != null)
                            _ChargeTag(icon: Icons.location_on_rounded, label: _first.areaName!),
                          _ChargeTag(icon: Icons.category_outlined, label: '${widget.charges.length} categories'),
                          if (_first.hasCartValueRange)
                            _ChargeTag(icon: Icons.price_change_outlined, label: _first.cartValueRangeLabel!),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            '$activeCount active',
                            style: const TextStyle(fontSize: 11, color: kEyebrow),
                          ),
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
            ...widget.charges.map((c) => Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.categoryName ?? 'Category #${c.categoryId}',
                          style: AdminText.body.copyWith(fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Switch.adaptive(
                        value: c.active,
                        activeThumbColor: kAdminPrimary,
                        onChanged: widget.canWrite ? (v) => widget.onToggleActive(c, v) : null,
                      ),
                      if (widget.canWrite) ...[
                        AdminIconAction(icon: Icons.edit_outlined, color: kAdminPrimary, onTap: () => widget.onEdit(c)),
                        AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: () => widget.onDelete(c)),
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

class _AdminAddEditExtraChargeScreen extends StatefulWidget {
  final AdminExtraCharge? charge;
  const _AdminAddEditExtraChargeScreen({this.charge});

  @override
  State<_AdminAddEditExtraChargeScreen> createState() => _AdminAddEditExtraChargeScreenState();
}

class _AdminAddEditExtraChargeScreenState extends State<_AdminAddEditExtraChargeScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _amountCtrl;
  late TextEditingController _sortOrderCtrl;
  late TextEditingController _minCartValueCtrl;
  late TextEditingController _maxCartValueCtrl;
  late String _chargeType;
  late bool _active;
  int? _categoryId;
  String? _categoryName;
  // Only used when adding a new charge (not editing) — lets the admin scope
  // one charge to several categories at once via showMultiCategoryPicker,
  // which the backend fans out into one independent row per category.
  List<CategoryPickResult> _selectedCategories = [];
  List<AdminCategory> _categories = [];
  bool _loadingCategories = true;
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
    final c = widget.charge;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _amountCtrl = TextEditingController(
        text: c != null ? (c.amount == c.amount.truncateToDouble() ? c.amount.toStringAsFixed(0) : c.amount.toString()) : '');
    _sortOrderCtrl = TextEditingController(text: '${c?.sortOrder ?? 0}');
    _minCartValueCtrl = TextEditingController(text: c?.minCartValue == null ? '' : _formatAmount(c!.minCartValue!));
    _maxCartValueCtrl = TextEditingController(text: c?.maxCartValue == null ? '' : _formatAmount(c!.maxCartValue!));
    _chargeType = c?.chargeType ?? 'fixed';
    _active = c?.active ?? true;
    _categoryId = c?.categoryId;
    _categoryName = c?.categoryName;
    _areaId = c?.areaId;
    _areaName = c?.areaName;
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['extra_charges']?.canWrite ?? false);
    }).catchError((_) {});
    _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds).then((cats) {
      if (mounted) setState(() { _categories = cats; _loadingCategories = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingCategories = false);
    });
    _api.getAreaOptions().then((areas) {
      if (mounted) setState(() { _areas = areas; _loadingAreas = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
  }

  static String _formatAmount(double v) => v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _sortOrderCtrl.dispose();
    _minCartValueCtrl.dispose();
    _maxCartValueCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final name = _nameCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final sortOrder = int.tryParse(_sortOrderCtrl.text.trim()) ?? 0;
    final minCartValue = _minCartValueCtrl.text.trim().isEmpty ? null : double.tryParse(_minCartValueCtrl.text.trim());
    final maxCartValue = _maxCartValueCtrl.text.trim().isEmpty ? null : double.tryParse(_maxCartValueCtrl.text.trim());

    try {
      if (widget.charge != null) {
        await _api.updateExtraCharge(
          widget.charge!.id,
          name: name,
          chargeType: _chargeType,
          amount: amount,
          categoryId: _categoryId,
          areaId: _areaId,
          minCartValue: minCartValue,
          maxCartValue: maxCartValue,
          sortOrder: sortOrder,
          active: _active,
        );
      } else if (_selectedCategories.isNotEmpty) {
        await _api.createExtraChargesBulk(
          name: name,
          chargeType: _chargeType,
          amount: amount,
          categoryIds: _selectedCategories.map((c) => c.id!).toList(),
          areaId: _areaId,
          minCartValue: minCartValue,
          maxCartValue: maxCartValue,
          sortOrder: sortOrder,
          active: _active,
        );
      } else {
        await _api.createExtraCharge(
          name: name,
          chargeType: _chargeType,
          amount: amount,
          categoryId: _categoryId,
          areaId: _areaId,
          minCartValue: minCartValue,
          maxCartValue: maxCartValue,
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
    final isEdit = widget.charge != null;
    final isPercentage = _chargeType == 'percentage';
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Charge' : 'Add Charge',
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
                        'You have view-only access to Extra Charges.',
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
              label: 'Charge Name *',
              child: TextFormField(
                controller: _nameCtrl,
                enabled: _canWrite,
                decoration: adminInputDecoration('e.g. Handling Charges'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Charge Type *',
              child: DropdownButtonFormField<String>(
                initialValue: _chargeType,
                isExpanded: true,
                decoration: adminInputDecoration('Select type'),
                borderRadius: BorderRadius.circular(14),
                dropdownColor: Colors.white,
                elevation: 3,
                icon: const Icon(Icons.keyboard_arrow_down_rounded, color: kAdminPrimary),
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kInk),
                items: const [
                  DropdownMenuItem(
                    value: 'fixed',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.currency_rupee_rounded, size: 16, color: kAdminPrimary),
                        SizedBox(width: 8),
                        Text('Fixed amount (₹)'),
                      ],
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'percentage',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.percent_rounded, size: 16, color: kAdminPrimary),
                        SizedBox(width: 8),
                        Text('Percentage of cart subtotal (%)'),
                      ],
                    ),
                  ),
                ],
                onChanged: !_canWrite ? null : (v) => setState(() => _chargeType = v ?? _chargeType),
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: isPercentage ? 'Percentage (%) *' : 'Amount (₹) *',
              child: TextFormField(
                controller: _amountCtrl,
                enabled: _canWrite,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                decoration: adminInputDecoration(isPercentage ? 'e.g. 2' : 'e.g. 20'),
                validator: (v) {
                  final n = double.tryParse(v?.trim() ?? '');
                  if (n == null) return 'Required';
                  if (n < 0) return 'Cannot be negative';
                  if (isPercentage && n > 100) return 'Cannot exceed 100%';
                  return null;
                },
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: isEdit ? 'Category (optional)' : 'Categories (optional)',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                // Also locked while saving — a tap here during the in-flight
                // save would push this picker's route on top of the screen,
                // and _save()'s own pop (once the request completes) closes
                // whichever route is topmost — this picker, not the form —
                // handing it a bool where it expected a CategoryPickResult.
                onTap: (!_canWrite || _loadingCategories || _saving) ? null : () async {
                  if (isEdit) {
                    final result = await showCategoryPicker(
                      context,
                      categories: _categories,
                      title: 'Scope Charge to Category',
                      selectedId: _categoryId,
                    );
                    if (result == null) return;
                    setState(() {
                      _categoryId = result.id;
                      _categoryName = result.name;
                    });
                  } else {
                    // Multi-select for a brand-new charge — the backend fans
                    // this out into one independent row per category.
                    final result = await showMultiCategoryPicker(
                      context,
                      categories: _categories,
                      title: 'Scope Charge to Categories',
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
                        (isEdit ? _categoryId != null : _selectedCategories.isNotEmpty)
                            ? Icons.category_rounded
                            : Icons.category_outlined,
                        size: 18,
                        color: (isEdit ? _categoryId != null : _selectedCategories.isNotEmpty) ? kAdminPrimary : kEyebrow,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _loadingCategories
                            ? const Text('Loading categories…', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                            : Text(
                                isEdit
                                    ? (_categoryId != null ? (_categoryName ?? 'Category #$_categoryId') : 'All categories (cart-wide)')
                                    : (_selectedCategories.isEmpty
                                        ? 'All categories (cart-wide)'
                                        : '${_selectedCategories.length} categor${_selectedCategories.length == 1 ? 'y' : 'ies'} selected'),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: (isEdit ? _categoryId != null : _selectedCategories.isNotEmpty) ? FontWeight.w700 : FontWeight.w500,
                                  color: (isEdit ? _categoryId != null : _selectedCategories.isNotEmpty) ? kInk : kEyebrow,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                      ),
                      if (isEdit && _categoryId != null && _canWrite)
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() {
                            _categoryId = null;
                            _categoryName = null;
                          }),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.close_rounded, size: 16, color: kEyebrow),
                          ),
                        )
                      else if (!isEdit && _selectedCategories.isNotEmpty && _canWrite)
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => _selectedCategories = []),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.close_rounded, size: 16, color: kEyebrow),
                          ),
                        )
                      else
                        const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
                    ],
                  ),
                ),
              ),
            ),
            if (!isEdit && _selectedCategories.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _selectedCategories.map((c) => Chip(
                  label: Text(c.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  backgroundColor: kAdminPrimarySoft,
                  deleteIcon: const Icon(Icons.close_rounded, size: 14),
                  onDeleted: !_canWrite ? null : () => setState(() => _selectedCategories = _selectedCategories.where((s) => s.id != c.id).toList()),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                )).toList(),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              (isEdit ? _categoryId != null : _selectedCategories.isNotEmpty)
                  ? (isEdit
                      ? 'Only applies when the cart contains a product from this category or its subcategories.'
                      : 'Creates one independent charge for each selected category — you can edit or remove them individually afterwards.')
                  : 'Leave unset to apply this charge to every cart.',
              style: const TextStyle(fontSize: 11.5, color: kEyebrow),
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
                emptyLabel: 'All areas',
                pickerTitle: 'Scope Charge to Area',
                onChanged: (area) => setState(() {
                  _areaId = area?.id;
                  _areaName = area?.name;
                }),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Leave unset to apply this charge in every area.',
              style: TextStyle(fontSize: 11.5, color: kEyebrow),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Cart Value Range (optional)',
              child: Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _minCartValueCtrl,
                      enabled: _canWrite,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                      decoration: adminInputDecoration('Min ₹ (e.g. 1000)'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final n = double.tryParse(v.trim());
                        if (n == null) return 'Invalid';
                        if (n < 0) return 'Cannot be negative';
                        final max = double.tryParse(_maxCartValueCtrl.text.trim());
                        if (max != null && n > max) return 'Must be ≤ max';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: AdminSpace.md),
                  Expanded(
                    child: TextFormField(
                      controller: _maxCartValueCtrl,
                      enabled: _canWrite,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                      decoration: adminInputDecoration('Max ₹ (e.g. 1000)'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final n = double.tryParse(v.trim());
                        if (n == null) return 'Invalid';
                        if (n < 0) return 'Cannot be negative';
                        final min = double.tryParse(_minCartValueCtrl.text.trim());
                        if (min != null && n < min) return 'Must be ≥ min';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Leave both blank to apply regardless of cart value. Set only Min to apply above that amount, only Max to apply below it, or both for a range — e.g. Min 1000 charges only carts of ₹1000 or more.',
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
              AdminFilledButton(label: 'Save Charge', loading: _saving, onPressed: _saving ? null : _save),
          ],
        ),
        ),
      ),
    );
  }
}
