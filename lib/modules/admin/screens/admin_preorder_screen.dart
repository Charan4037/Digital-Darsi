import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kEyebrow, kInk, kCardBorder;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';
import 'admin_categories_screen.dart'
    show showCategoryPicker, showMultiCategoryPicker, CategoryPickResult;
import 'admin_vendors_screen.dart' show showVendorOptionPicker;

/// Scope type keys in precedence order (most specific first) — matches
/// PreorderService.ResolveAsync on the API side exactly.
const _scopeLabels = <String, String>{
  'product': 'Product',
  'vendor': 'Vendor',
  'category': 'Category',
  'location': 'Location',
  'global': 'Global',
};

IconData _scopeIcon(String scopeType) => switch (scopeType) {
  'product' => Icons.inventory_2_rounded,
  'vendor' => Icons.storefront_rounded,
  'category' => Icons.category_rounded,
  'location' => Icons.location_on_rounded,
  _ => Icons.public_rounded,
};

/// What the add/edit screen hands back on a successful save — always a
/// (created, skipped) pair, even for a plain single create/edit, same
/// convention as the delivery-charges category-price screen. `skipped` is
/// only ever non-empty for a bulk product/category add where some targets
/// already had an active rule for that scope.
typedef _PreorderSaveResult = ({
  List<AdminPreorderRule> created,
  List<(int, String)> skipped,
});

/// Admin CRUD for preorder targeting rules (which products/vendors/
/// categories/locations are currently under preorder) and each rule's own
/// delivery time slots. When rules overlap, the most specific one wins —
/// Product > Vendor > Category > Location > Global — see
/// PreorderService.ResolveAsync on the API side. This is the admin-
/// configuration half of the feature; cart/checkout wiring is separate.
class AdminPreorderScreen extends StatefulWidget {
  const AdminPreorderScreen({super.key});

  @override
  State<AdminPreorderScreen> createState() => _AdminPreorderScreenState();
}

class _AdminPreorderScreenState extends State<AdminPreorderScreen> {
  final _api = AdminApiService();

  List<AdminPreorderRule> _all = [];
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
    _api
        .getMyPermissions()
        .then((v) {
          if (mounted)
            setState(() => _canWrite = v['preorder']?.canWrite ?? false);
        })
        .catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final rules = await _api.getPreorderRules(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _all = rules;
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

  /// Groups rules created together via a bulk endpoint (same non-null
  /// `groupId`) so the list shows one card per logical rule instead of N
  /// nearly-identical ones. A rule with no groupId (a normal single add) is
  /// always its own singleton group, keyed by its own id so unrelated rules
  /// that happen to share settings never get merged.
  List<List<AdminPreorderRule>> get _groups {
    final byKey = <String, List<AdminPreorderRule>>{};
    final order = <String>[];
    for (final r in _all) {
      final key = r.groupId ?? 'single-${r.id}';
      if (!byKey.containsKey(key)) {
        byKey[key] = [];
        order.add(key);
      }
      byKey[key]!.add(r);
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

  void _openAddEdit({AdminPreorderRule? rule}) async {
    final result = await Navigator.of(context, rootNavigator: true)
        .push<_PreorderSaveResult>(
          MaterialPageRoute(
            builder: (_) => _AdminAddEditPreorderRuleScreen(rule: rule),
          ),
        );
    if (result != null && mounted) {
      setState(() {
        for (final created in result.created) {
          _all.removeWhere((r) => r.id == created.id);
        }
        _all.addAll(result.created);
      });
      if (result.skipped.isNotEmpty) {
        final names = result.skipped.map((s) => s.$2).join(', ');
        _showSnack(
          '${result.created.length} added; skipped ${result.skipped.length} already under preorder: $names',
        );
      }
    }
  }

  /// Extends a bulk-created group (product- or category-scoped) with more
  /// targets — the alternative to re-adding the whole rule from scratch just
  /// to cover targets missed the first time.
  Future<void> _addToGroup(List<AdminPreorderRule> group) async {
    final groupId = group.first.groupId;
    if (groupId == null) return;
    final isProduct = group.first.scopeType == 'product';

    if (isProduct) {
      final excludeIds = group.map((r) => r.productId).whereType<int>().toSet();
      final picked = await showMultiProductPicker(
        context,
        excludeIds: excludeIds,
      );
      if (picked == null || picked.isEmpty || !mounted) return;
      try {
        final result = await _api.addProductsToPreorderGroup(
          groupId,
          picked.map((p) => p.id).toList(),
        );
        _mergeGroupResult(result, unit: 'product');
      } catch (e) {
        if (!mounted) return;
        _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    } else {
      List<AdminCategory> categories;
      try {
        categories = await _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds);
      } catch (e) {
        if (!mounted) return;
        _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
        return;
      }
      if (!mounted) return;
      final excludeIds = group
          .map((r) => r.categoryId)
          .whereType<int>()
          .toSet();
      final picked = await showMultiCategoryPicker(
        context,
        categories: categories,
        excludeIds: excludeIds,
        title: 'Add Categories',
      );
      if (picked == null || picked.isEmpty || !mounted) return;
      try {
        final result = await _api.addCategoriesToPreorderGroup(
          groupId,
          picked.map((r) => r.id).whereType<int>().toList(),
        );
        _mergeGroupResult(result, unit: 'category');
      } catch (e) {
        if (!mounted) return;
        _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    }
  }

  void _mergeGroupResult(
    ({List<AdminPreorderRule> created, List<(int, String)> skipped}) result, {
    required String unit,
  }) {
    if (!mounted) return;
    setState(() {
      for (final created in result.created) {
        _all.removeWhere((r) => r.id == created.id);
      }
      _all.addAll(result.created);
    });
    if (result.skipped.isNotEmpty) {
      final names = result.skipped.map((s) => s.$2).join(', ');
      _showSnack(
        '${result.created.length} added; skipped ${result.skipped.length} already under preorder: $names',
      );
    } else {
      final n = result.created.length;
      final noun = unit == 'category'
          ? (n == 1 ? 'category' : 'categories')
          : (n == 1 ? 'product' : 'products');
      _showSnack('Added $n $noun');
    }
  }

  void _openSlots(AdminPreorderRule rule) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) =>
            AdminPreorderSlotsScreen(rule: rule, canWrite: _canWrite),
      ),
    );
    if (mounted) _load();
  }

  /// Manages time slots for every rule in a bulk-created group as one unit
  /// — see AdminPreorderSlotsScreen's groupId doc. Uses the first rule as
  /// the representative whose slots seed the initial list.
  void _openGroupSlots(List<AdminPreorderRule> group) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => AdminPreorderSlotsScreen(
          rule: group.first,
          canWrite: _canWrite,
          groupId: group.first.groupId,
          groupSize: group.length,
        ),
      ),
    );
    if (mounted) _load();
  }

  void _openResolveTool() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const AdminPreorderResolveScreen()),
    );
  }

  Future<void> _toggleActive(AdminPreorderRule rule, bool active) async {
    final prev = rule.active;
    setState(() => rule.active = active);
    try {
      await _api.setPreorderRuleStatus(rule.id, active);
    } catch (e) {
      if (!mounted) return;
      setState(() => rule.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminPreorderRule rule) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Preorder Rule',
      message:
          'Remove the "${_scopeLabels[rule.scopeType]}" rule for "${rule.targetLabel}"? It will stop applying immediately, along with its time slots.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deletePreorderRule(rule.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((r) => r.id == rule.id));
      _showSnack('Preorder rule removed');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        'Preorder',
        actions: [
          IconButton(
            icon: const Icon(Icons.fact_check_outlined),
            tooltip: 'Check a product',
            onPressed: _openResolveTool,
          ),
        ],
      ),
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
                          icon: Icons.event_available_outlined,
                          title: 'No preorder rules yet',
                          message:
                              'Mark a product, vendor, category, location, or the whole catalog as under preorder.',
                        ),
                      ],
                    )
                  : ListView(
                      // 100 alone assumes no system nav inset — on
                      // gesture-nav devices that inset stacks on top of the
                      // FAB's own height, leaving the last card partly
                      // hidden behind it.
                      padding: EdgeInsets.fromLTRB(
                        AdminSpace.lg,
                        AdminSpace.lg,
                        AdminSpace.lg,
                        100 + MediaQuery.of(context).padding.bottom,
                      ),
                      children: (() {
                        final groups = _groups;
                        return List.generate(groups.length, (i) {
                          final group = groups[i];
                          if (group.length == 1) {
                            final rule = group.first;
                            return Padding(
                              padding: const EdgeInsets.only(
                                bottom: AdminSpace.sm,
                              ),
                              child: _PreorderRuleCard(
                                rule: rule,
                                canWrite: _canWrite,
                                onToggleActive: (v) => _toggleActive(rule, v),
                                onEdit: () => _openAddEdit(rule: rule),
                                onDelete: () => _delete(rule),
                                onSlots: () => _openSlots(rule),
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.only(
                              bottom: AdminSpace.sm,
                            ),
                            child: _GroupedPreorderRuleCard(
                              rules: group,
                              canWrite: _canWrite,
                              onToggleActive: _toggleActive,
                              onEdit: (r) => _openAddEdit(rule: r),
                              onDelete: _delete,
                              onGroupSlots: () => _openGroupSlots(group),
                              onAddMore: () => _addToGroup(group),
                            ),
                          );
                        });
                      })(),
                    ),
            ),
      floatingActionButton: !_canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddEdit(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Add Rule',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
    );
  }
}

class _PreorderRuleCard extends StatelessWidget {
  final AdminPreorderRule rule;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onSlots;
  const _PreorderRuleCard({
    required this.rule,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
    required this.onSlots,
  });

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
                child: Icon(
                  _scopeIcon(rule.scopeType),
                  color: kAdminPrimary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AdminSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.targetLabel,
                      style: AdminText.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_scopeLabels[rule.scopeType] ?? rule.scopeType} scope · window ${rule.windowDays ?? 6} day${(rule.windowDays ?? 6) == 1 ? '' : 's'} · ${rule.minLeadHours ?? 12}h notice',
                      style: AdminText.subtitle,
                    ),
                    if (rule.scopeType == 'vendor' &&
                        (rule.vendorCategoryFilters.isNotEmpty ||
                            rule.vendorProductFilters.isNotEmpty)) ...[
                      const SizedBox(height: 2),
                      Text(
                        '+ ${[if (rule.vendorCategoryFilters.isNotEmpty) '${rule.vendorCategoryFilters.length} categor${rule.vendorCategoryFilters.length == 1 ? 'y' : 'ies'}', if (rule.vendorProductFilters.isNotEmpty) '${rule.vendorProductFilters.length} product${rule.vendorProductFilters.length == 1 ? '' : 's'}'].join(', ')}',
                        style: const TextStyle(fontSize: 11, color: kEyebrow),
                      ),
                    ],
                    if (rule.note != null && rule.note!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        rule.note!,
                        style: const TextStyle(fontSize: 11.5, color: kEyebrow),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onSlots,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: kAdminPrimarySoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 11,
                    color: kAdminPrimary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    rule.hasSlots
                        ? '${rule.slots.length} time slot${rule.slots.length == 1 ? '' : 's'}'
                        : 'No time slots — tap to add',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: kAdminPrimary,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 13,
                    color: kAdminPrimary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Switch.adaptive(
                value: rule.active,
                activeThumbColor: kAdminPrimary,
                onChanged: canWrite ? onToggleActive : null,
              ),
              Text(
                rule.active ? 'Active' : 'Inactive',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: rule.active ? kAdminPrimary : kEyebrow,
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
    );
  }
}

/// One card for every rule sharing a bulk-add's `groupId` — same window/
/// lead-time/note settings, collapsed by default with an "N products" or
/// "N categories" summary, expandable to the individual target rows. Each
/// row stays fully independent (its own Active switch, edit, delete, time
/// slots) once expanded — the grouping is display-only.
class _GroupedPreorderRuleCard extends StatefulWidget {
  final List<AdminPreorderRule> rules;
  final bool canWrite;
  final void Function(AdminPreorderRule rule, bool active) onToggleActive;
  final void Function(AdminPreorderRule rule) onEdit;
  final void Function(AdminPreorderRule rule) onDelete;

  /// Opens time-slot management for the WHOLE group at once — the only way
  /// to manage slots for a bulk-created group, so an admin never has to
  /// re-enter the same delivery windows once per product/category.
  final VoidCallback onGroupSlots;
  final VoidCallback onAddMore;
  const _GroupedPreorderRuleCard({
    required this.rules,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
    required this.onGroupSlots,
    required this.onAddMore,
  });

  @override
  State<_GroupedPreorderRuleCard> createState() =>
      _GroupedPreorderRuleCardState();
}

class _GroupedPreorderRuleCardState extends State<_GroupedPreorderRuleCard> {
  bool _expanded = false;

  AdminPreorderRule get _first => widget.rules.first;
  bool get _isProduct => _first.scopeType == 'product';

  @override
  Widget build(BuildContext context) {
    final activeCount = widget.rules.where((r) => r.active).length;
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
                  child: Icon(
                    _scopeIcon(_first.scopeType),
                    color: kAdminPrimary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: AdminSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_isProduct ? 'Product' : 'Category'} preorder rule',
                        style: AdminText.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'window ${_first.windowDays ?? 6} day${(_first.windowDays ?? 6) == 1 ? '' : 's'} · ${_first.minLeadHours ?? 12}h notice',
                        style: AdminText.subtitle,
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
                                Icon(
                                  _isProduct
                                      ? Icons.inventory_2_outlined
                                      : Icons.category_outlined,
                                  size: 11,
                                  color: kAdminPrimary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${widget.rules.length} ${_isProduct ? 'products' : 'categories'}',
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
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: widget.onGroupSlots,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: kAdminPrimarySoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 16,
                    color: kAdminPrimary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _first.hasSlots
                          ? '${_first.slots.length} time slot${_first.slots.length == 1 ? '' : 's'} — applies to all ${widget.rules.length} ${_isProduct ? 'products' : 'categories'}'
                          : 'No time slots — tap to add (applies to all ${widget.rules.length} ${_isProduct ? 'products' : 'categories'})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: kAdminPrimary,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: kAdminPrimary,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: kCardBorder),
            ...widget.rules.map(
              (r) => Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.targetLabel,
                            style: AdminText.body.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (r.note != null && r.note!.trim().isNotEmpty)
                            Text(
                              r.note!,
                              style: const TextStyle(
                                fontSize: 11,
                                color: kEyebrow,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: r.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: widget.canWrite
                          ? (v) => widget.onToggleActive(r, v)
                          : null,
                    ),
                    if (widget.canWrite) ...[
                      AdminIconAction(
                        icon: Icons.edit_outlined,
                        color: kAdminPrimary,
                        onTap: () => widget.onEdit(r),
                      ),
                      AdminIconAction(
                        icon: Icons.delete_outline_rounded,
                        color: kDanger.withValues(alpha: 0.75),
                        onTap: () => widget.onDelete(r),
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
                onTap: widget.onAddMore,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 16,
                        color: kAdminPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isProduct ? 'Add Product' : 'Add Category',
                        style: const TextStyle(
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

class _AdminAddEditPreorderRuleScreen extends StatefulWidget {
  final AdminPreorderRule? rule;
  const _AdminAddEditPreorderRuleScreen({this.rule});

  @override
  State<_AdminAddEditPreorderRuleScreen> createState() =>
      _AdminAddEditPreorderRuleScreenState();
}

class _AdminAddEditPreorderRuleScreenState
    extends State<_AdminAddEditPreorderRuleScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _windowDaysCtrl;
  late TextEditingController _minLeadHoursCtrl;
  late TextEditingController _noteCtrl;
  late bool _active;
  late String _scopeType;

  int? _productId;
  String? _productName;
  int? _vendorId;
  String? _vendorName;
  int? _categoryId;
  String? _categoryName;
  String? _pincode;
  String? _town;
  int? _areaId;
  String? _areaName;
  List<AdminAreaOption> _areas = [];

  // Only used when adding new product/category rules (not editing an
  // existing one) — lets the admin scope the same rule settings to several
  // products/categories at once via showMultiProductPicker /
  // showMultiCategoryPicker; the backend fans it out into one independent
  // rule per target (skipping any that already have one).
  List<ProductPickResult> _selectedProducts = [];
  List<CategoryPickResult> _selectedCategories = [];

  // Vendor-scope optional narrowing filters — empty means the rule applies
  // to the vendor's whole catalog. Only sent when _scopeType == 'vendor'.
  List<CategoryPickResult> _vendorCategoryFilters = [];
  List<ProductPickResult> _vendorProductFilters = [];

  List<AdminCategory> _categories = [];
  List<AdminVendorOption> _vendors = [];
  List<AdminServiceablePincode> _pincodes = [];
  bool _loadingPickerData = true;

  bool _saving = false;
  String? _saveError;

  // Fail-closed: every write control stays disabled until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    _scopeType = r?.scopeType ?? 'category';
    _windowDaysCtrl = TextEditingController(
      text: r?.windowDays == null ? '' : '${r!.windowDays}',
    );
    _minLeadHoursCtrl = TextEditingController(
      text: r?.minLeadHours == null ? '' : '${r!.minLeadHours}',
    );
    _noteCtrl = TextEditingController(text: r?.note ?? '');
    _active = r?.active ?? true;
    _productId = r?.productId;
    _productName = r?.productName;
    _vendorId = r?.vendorId;
    _vendorName = r?.vendorName;
    _categoryId = r?.categoryId;
    _categoryName = r?.categoryName;
    _pincode = r?.pincode;
    _town = r?.town;
    _areaId = r?.areaId;
    _areaName = r?.areaName;
    // A brand-new rule defaults to whichever single area the admin is
    // currently working in (the dashboard's area-selection gate) — e.g.
    // creating a vendor-scoped rule while viewing Podili only takes effect
    // in Podili, even if that vendor also serves other areas, rather than
    // silently applying everywhere the vendor is reachable. Left unset when
    // "All areas" is selected (no single area to default to) or when
    // editing an existing rule (its own saved area always wins).
    if (r == null && _areaId == null) {
      final selected = AdminAreaScope.selectedAreaIds;
      if (selected != null && selected.length == 1) {
        _areaId = selected.first;
      }
    }
    _vendorCategoryFilters = (r?.vendorCategoryFilters ?? const [])
        .map(
          (f) => CategoryPickResult(
            id: f.categoryId,
            name: f.categoryName ?? 'Category #${f.categoryId}',
          ),
        )
        .toList();
    _vendorProductFilters = (r?.vendorProductFilters ?? const [])
        .map(
          (f) => ProductPickResult(
            id: f.productId,
            name: f.productName ?? 'Product #${f.productId}',
            sku: '',
          ),
        )
        .toList();

    Future.wait([
          _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds),
          _api.getVendorOptions(areaIds: AdminAreaScope.selectedAreaIds),
          _api.getServiceAreas(),
          _api.getAreaOptions(),
        ])
        .then((results) {
          if (!mounted) return;
          setState(() {
            _categories = results[0] as List<AdminCategory>;
            _vendors = results[1] as List<AdminVendorOption>;
            _pincodes = results[2] as List<AdminServiceablePincode>;
            _areas = results[3] as List<AdminAreaOption>;
            if (_areaId != null && _areaName == null) {
              final match = _areas.where((a) => a.id == _areaId);
              if (match.isNotEmpty) _areaName = match.first.name;
            }
            _loadingPickerData = false;
          });
        })
        .catchError((_) {
          if (mounted) setState(() => _loadingPickerData = false);
        });

    _api
        .getMyPermissions()
        .then((v) {
          if (mounted)
            setState(() => _canWrite = v['preorder']?.canWrite ?? false);
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    _windowDaysCtrl.dispose();
    _minLeadHoursCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  bool get _isEdit => widget.rule != null;

  bool get _hasTarget {
    switch (_scopeType) {
      case 'product':
        return _isEdit ? _productId != null : _selectedProducts.isNotEmpty;
      case 'vendor':
        return _vendorId != null;
      case 'category':
        return _isEdit ? _categoryId != null : _selectedCategories.isNotEmpty;
      case 'location':
        return _pincode != null || _areaId != null;
      default:
        return true;
    }
  }

  /// Field label above the target picker — plural on create for the two
  /// scopes that support multi-select ("Products *"/"Categories *"),
  /// singular everywhere else (locked-to-one-target scopes, and always when
  /// editing an existing single rule).
  String get _scopeFieldLabel {
    switch (_scopeType) {
      case 'product':
        return _isEdit ? 'Product *' : 'Products *';
      case 'category':
        return _isEdit ? 'Category *' : 'Categories *';
      default:
        return '${_scopeLabels[_scopeType]} *';
    }
  }

  Future<void> _pickTarget() async {
    switch (_scopeType) {
      case 'product':
        if (_isEdit) {
          final result = await showProductPicker(context);
          if (result == null) return;
          setState(() {
            _productId = result.id;
            _productName = result.name;
          });
        } else {
          final result = await showMultiProductPicker(
            context,
            initialSelected: _selectedProducts,
          );
          if (result == null) return;
          setState(() => _selectedProducts = result);
        }
        break;
      case 'vendor':
        final result = await showVendorOptionPicker(
          context,
          vendors: _vendors,
          selectedId: _vendorId,
        );
        if (result == null) return;
        setState(() {
          _vendorId = result.id;
          _vendorName = result.name;
        });
        break;
      case 'category':
        if (_isEdit) {
          final result = await showCategoryPicker(
            context,
            categories: _categories,
            title: 'Select Category',
            selectedId: _categoryId,
          );
          if (result == null) return;
          setState(() {
            _categoryId = result.id;
            _categoryName = result.name;
          });
        } else {
          final result = await showMultiCategoryPicker(
            context,
            categories: _categories,
            title: 'Select Categories',
            initialSelected: _selectedCategories,
          );
          if (result == null) return;
          setState(() => _selectedCategories = result);
        }
        break;
      case 'location':
        final result = await showPincodePicker(context, pincodes: _pincodes);
        if (result == null) return;
        setState(() {
          _pincode = result.pincode;
          _town = result.town;
        });
        break;
    }
  }

  Future<void> _pickVendorCategoryFilters() async {
    final vendorId = _vendorId;
    if (vendorId == null) return;
    // Scoped to categories this vendor actually has products in — not the
    // whole platform tree, which would let the admin "narrow" to a category
    // the vendor has nothing in.
    List<AdminCategory> vendorCategories;
    try {
      vendorCategories = await _api.getVendorCategories(vendorId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saveError = e.toString().replaceFirst('Exception: ', ''));
      return;
    }
    if (!mounted) return;
    final result = await showMultiCategoryPicker(
      context,
      categories: vendorCategories,
      title: 'Narrow to Categories',
      initialSelected: _vendorCategoryFilters,
    );
    if (result == null) return;
    setState(() => _vendorCategoryFilters = result);
  }

  Future<void> _pickVendorProductFilters() async {
    final vendorId = _vendorId;
    if (vendorId == null) return;
    final result = await showMultiProductPicker(
      context,
      vendorId: vendorId,
      initialSelected: _vendorProductFilters,
    );
    if (result == null) return;
    setState(() => _vendorProductFilters = result);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_hasTarget) {
      setState(
        () => _saveError =
            'Please select a ${_scopeLabels[_scopeType]!.toLowerCase()}.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final windowDaysText = _windowDaysCtrl.text.trim();
    final windowDays = windowDaysText.isEmpty
        ? null
        : int.tryParse(windowDaysText);
    final minLeadHoursText = _minLeadHoursCtrl.text.trim();
    final minLeadHours = minLeadHoursText.isEmpty
        ? null
        : int.tryParse(minLeadHoursText);
    final note = _noteCtrl.text.trim();

    try {
      // Scoping the same rule settings to several products/categories at
      // once only applies to a brand-new rule — editing an existing single
      // row (of any scope) always goes through the plain update call below.
      if (!_isEdit && _scopeType == 'product') {
        final result = await _api.createPreorderRulesBulkProducts(
          productIds: _selectedProducts.map((p) => p.id).toList(),
          areaId: _areaId,
          windowDays: windowDays,
          minLeadHours: minLeadHours,
          note: note.isEmpty ? null : note,
          active: _active,
        );
        if (!mounted) return;
        Navigator.pop(context, result);
        return;
      }
      if (!_isEdit && _scopeType == 'category') {
        final result = await _api.createPreorderRulesBulkCategories(
          categoryIds: _selectedCategories.map((c) => c.id!).toList(),
          areaId: _areaId,
          windowDays: windowDays,
          minLeadHours: minLeadHours,
          note: note.isEmpty ? null : note,
          active: _active,
        );
        if (!mounted) return;
        Navigator.pop(context, result);
        return;
      }

      // Narrowing filters are only ever sent for a vendor-scoped rule —
      // null for every other scope, which the API forwards as "omitted".
      final categoryIds = _scopeType == 'vendor'
          ? _vendorCategoryFilters.map((c) => c.id!).toList()
          : null;
      final productIds = _scopeType == 'vendor'
          ? _vendorProductFilters.map((p) => p.id).toList()
          : null;

      final AdminPreorderRule saved;
      if (widget.rule != null) {
        saved = await _api.updatePreorderRule(
          widget.rule!.id,
          scopeType: _scopeType,
          productId: _scopeType == 'product' ? _productId : null,
          vendorId: _scopeType == 'vendor' ? _vendorId : null,
          categoryId: _scopeType == 'category' ? _categoryId : null,
          pincode: _scopeType == 'location' ? _pincode : null,
          // Area applies to every scope except "global" (which must never
          // carry one — see ValidateAsync on the API side) — an optional
          // narrowing for vendor/product/category, the primary target for
          // location.
          areaId: _scopeType == 'global' ? null : _areaId,
          windowDays: windowDays,
          minLeadHours: minLeadHours,
          note: note.isEmpty ? null : note,
          active: _active,
          categoryIds: categoryIds,
          productIds: productIds,
        );
      } else {
        saved = await _api.createPreorderRule(
          scopeType: _scopeType,
          productId: _scopeType == 'product' ? _productId : null,
          vendorId: _scopeType == 'vendor' ? _vendorId : null,
          categoryId: _scopeType == 'category' ? _categoryId : null,
          pincode: _scopeType == 'location' ? _pincode : null,
          areaId: _scopeType == 'global' ? null : _areaId,
          windowDays: windowDays,
          minLeadHours: minLeadHours,
          note: note.isEmpty ? null : note,
          active: _active,
          categoryIds: categoryIds,
          productIds: productIds,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, (created: [saved], skipped: <(int, String)>[]));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String get _targetPickerLabel {
    switch (_scopeType) {
      case 'product':
        if (!_isEdit) {
          return _selectedProducts.isEmpty
              ? 'Select products'
              : '${_selectedProducts.length} product${_selectedProducts.length == 1 ? '' : 's'} selected';
        }
        return _productId != null
            ? (_productName ?? 'Product #$_productId')
            : 'Select a product';
      case 'vendor':
        return _vendorId != null
            ? (_vendorName ?? 'Vendor #$_vendorId')
            : 'Select a vendor';
      case 'category':
        if (!_isEdit) {
          return _selectedCategories.isEmpty
              ? 'Select categories'
              : '${_selectedCategories.length} categor${_selectedCategories.length == 1 ? 'y' : 'ies'} selected';
        }
        return _categoryId != null
            ? (_categoryName ?? 'Category #$_categoryId')
            : 'Select a category';
      case 'location':
        if (_pincode != null) {
          return '${_town != null ? '$_town — ' : ''}$_pincode';
        }
        return _areaId != null ? 'Using Area instead (see below)' : 'Select a pincode';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.rule != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Preorder Rule' : 'Add Preorder Rule',
        actions: [
          if (_canWrite)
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
              if (!_canWrite) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: kAdminPrimarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 16,
                        color: kAdminPrimary,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'You have view-only access to Preorder.',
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
                const SizedBox(height: AdminSpace.md),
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
                const SizedBox(height: AdminSpace.md),
              ],
              AdminFieldLabel(
                label: 'Scope *',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  // Location/global are hidden from new-rule creation — product,
                  // vendor, and category cover what's needed today. A rule
                  // already created with one of those scopes still shows its
                  // own chip here (disabled, like every scope is on edit) so
                  // editing it doesn't render with nothing selected.
                  children: _scopeLabels.entries
                      .where(
                        (e) =>
                            e.key == 'product' ||
                            e.key == 'vendor' ||
                            e.key == 'category' ||
                            (isEdit && e.key == _scopeType),
                      )
                      .map((e) {
                        final selected = _scopeType == e.key;
                        return ChoiceChip(
                          label: Text(
                            e.value,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : kInk,
                            ),
                          ),
                          avatar: Icon(
                            _scopeIcon(e.key),
                            size: 15,
                            color: selected ? Colors.white : kAdminPrimary,
                          ),
                          selected: selected,
                          selectedColor: kAdminPrimary,
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                            side: const BorderSide(color: kCardBorder),
                          ),
                          onSelected: (!_canWrite || isEdit)
                              ? null
                              : (_) => setState(() {
                                  _scopeType = e.key;
                                  _saveError = null;
                                }),
                        );
                      })
                      .toList(),
                ),
              ),
              if (isEdit) ...[
                const SizedBox(height: 4),
                const Text(
                  'Scope can\'t be changed after creation — remove this rule and add a new one instead.',
                  style: TextStyle(fontSize: 11.5, color: kEyebrow),
                ),
              ],
              if (_scopeType != 'global') ...[
                const SizedBox(height: AdminSpace.md),
                AdminFieldLabel(
                  label: _scopeFieldLabel,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: (!_canWrite || _loadingPickerData || _saving)
                        ? null
                        : _pickTarget,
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
                            _hasTarget
                                ? _scopeIcon(_scopeType)
                                : Icons.add_circle_outline,
                            size: 18,
                            color: _hasTarget ? kAdminPrimary : kEyebrow,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _loadingPickerData
                                  ? 'Loading…'
                                  : _targetPickerLabel,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: _hasTarget
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _hasTarget ? kInk : kEyebrow,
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
                if (_scopeType != 'global') ...[
                  const SizedBox(height: AdminSpace.md),
                  AdminFieldLabel(
                    label: _scopeType == 'location'
                        ? 'Area (preferred over pincode)'
                        : 'Area (optional)',
                    child: AdminAreaField(
                      areas: _areas,
                      loadingAreas: _loadingPickerData,
                      selectedId: _areaId,
                      selectedName: _areaName,
                      enabled: _canWrite,
                      emptyLabel: _scopeType == 'location'
                          ? 'No area selected'
                          : 'Applies everywhere this is sold',
                      pickerTitle: 'Select Area',
                      onChanged: (area) => setState(() {
                        _areaId = area?.id;
                        _areaName = area?.name;
                      }),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _scopeType == 'location'
                        ? 'Set either a pincode or an Area — Area is used when both are set, and is the recommended choice going forward.'
                        : 'Narrows this rule to just one area — e.g. a vendor selling in both Darsi and Podili can be put under preorder in only one of them. Leave unset to apply everywhere this ${_scopeType == 'vendor' ? 'vendor sells' : _scopeType == 'product' ? 'product is sold' : 'category is sold'}.',
                    style: TextStyle(fontSize: 11.5, color: kEyebrow),
                  ),
                ],
                if (!_isEdit &&
                    _scopeType == 'category' &&
                    _selectedCategories.isNotEmpty) ...[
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
                            deleteIcon: const Icon(
                              Icons.close_rounded,
                              size: 14,
                            ),
                            onDeleted: !_canWrite
                                ? null
                                : () => setState(
                                    () => _selectedCategories =
                                        _selectedCategories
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
                    'Creates this rule as an independent copy for each selected category — categories that already have an active category rule are skipped.',
                    style: TextStyle(fontSize: 11.5, color: kEyebrow),
                  ),
                ],
                if (!_isEdit &&
                    _scopeType == 'product' &&
                    _selectedProducts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _selectedProducts
                        .map(
                          (p) => Chip(
                            label: Text(
                              p.name,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            backgroundColor: kAdminPrimarySoft,
                            deleteIcon: const Icon(
                              Icons.close_rounded,
                              size: 14,
                            ),
                            onDeleted: !_canWrite
                                ? null
                                : () => setState(
                                    () => _selectedProducts = _selectedProducts
                                        .where((s) => s.id != p.id)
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
                    'Creates this rule as an independent copy for each selected product — products that already have an active product rule are skipped.',
                    style: TextStyle(fontSize: 11.5, color: kEyebrow),
                  ),
                ],
              ],
              if (_scopeType == 'vendor' && _vendorId != null) ...[
                const SizedBox(height: AdminSpace.md),
                AdminFieldLabel(
                  label: 'Categories (optional)',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: (!_canWrite || _loadingPickerData || _saving)
                        ? null
                        : _pickVendorCategoryFilters,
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
                            _vendorCategoryFilters.isNotEmpty
                                ? Icons.category_rounded
                                : Icons.category_outlined,
                            size: 18,
                            color: _vendorCategoryFilters.isNotEmpty
                                ? kAdminPrimary
                                : kEyebrow,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _vendorCategoryFilters.isEmpty
                                  ? 'Whole vendor catalog'
                                  : '${_vendorCategoryFilters.length} categor${_vendorCategoryFilters.length == 1 ? 'y' : 'ies'} selected',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: _vendorCategoryFilters.isNotEmpty
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _vendorCategoryFilters.isNotEmpty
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
                if (_vendorCategoryFilters.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _vendorCategoryFilters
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
                            deleteIcon: const Icon(
                              Icons.close_rounded,
                              size: 14,
                            ),
                            onDeleted: !_canWrite
                                ? null
                                : () => setState(
                                    () => _vendorCategoryFilters =
                                        _vendorCategoryFilters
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
                ],
                const SizedBox(height: 4),
                const Text(
                  'Leave empty to apply to every category from this vendor.',
                  style: TextStyle(fontSize: 11.5, color: kEyebrow),
                ),
                const SizedBox(height: AdminSpace.md),
                AdminFieldLabel(
                  label: 'Products (optional)',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: (!_canWrite || _saving)
                        ? null
                        : _pickVendorProductFilters,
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
                            _vendorProductFilters.isNotEmpty
                                ? Icons.inventory_2_rounded
                                : Icons.inventory_2_outlined,
                            size: 18,
                            color: _vendorProductFilters.isNotEmpty
                                ? kAdminPrimary
                                : kEyebrow,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _vendorProductFilters.isEmpty
                                  ? 'Whole vendor catalog'
                                  : '${_vendorProductFilters.length} product${_vendorProductFilters.length == 1 ? '' : 's'} selected',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: _vendorProductFilters.isNotEmpty
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _vendorProductFilters.isNotEmpty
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
                if (_vendorProductFilters.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _vendorProductFilters
                        .map(
                          (p) => Chip(
                            label: Text(
                              p.name,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            backgroundColor: kAdminPrimarySoft,
                            deleteIcon: const Icon(
                              Icons.close_rounded,
                              size: 14,
                            ),
                            onDeleted: !_canWrite
                                ? null
                                : () => setState(
                                    () => _vendorProductFilters =
                                        _vendorProductFilters
                                            .where((s) => s.id != p.id)
                                            .toList(),
                                  ),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 4),
                const Text(
                  'Leave empty to apply to every product from this vendor.',
                  style: TextStyle(fontSize: 11.5, color: kEyebrow),
                ),
              ],
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Window Days',
                child: TextFormField(
                  controller: _windowDaysCtrl,
                  enabled: _canWrite,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: adminInputDecoration(
                    'Defaults to 6 days if left blank',
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'How many days a customer can choose from, starting today (whether today itself is actually pickable also depends on Minimum Lead Time below).',
                style: TextStyle(fontSize: 11.5, color: kEyebrow),
              ),
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Minimum Lead Time (hours)',
                child: TextFormField(
                  controller: _minLeadHoursCtrl,
                  enabled: _canWrite,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: adminInputDecoration(
                    'Defaults to 12 hours if left blank',
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'How much notice a slot needs before its start time — e.g. 12 means a customer can book an evening slot the same morning, but not a slot starting in the next 12 hours. Set to 0 for no minimum.',
                style: TextStyle(fontSize: 11.5, color: kEyebrow),
              ),
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Note',
                child: TextFormField(
                  controller: _noteCtrl,
                  enabled: _canWrite,
                  decoration: adminInputDecoration(
                    'e.g. Restocking, ships next week',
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
                    onChanged: !_canWrite
                        ? null
                        : (v) => setState(() => _active = v),
                  ),
                ],
              ),
              const SizedBox(height: AdminSpace.xl),
              if (_canWrite)
                AdminFilledButton(
                  label: 'Save Rule',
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

// ─── Time slots (owned by a rule) ──────────────────────────────────────────

class AdminPreorderSlotsScreen extends StatefulWidget {
  final AdminPreorderRule rule;
  final bool canWrite;

  /// Non-null when managing time slots for a whole bulk-created group at
  /// once (see [AdminPreorderSlotsScreen] doc above) — every add/edit/
  /// toggle/delete fans out across all [groupSize] rules sharing this id
  /// instead of touching only [rule].
  final String? groupId;
  final int groupSize;

  const AdminPreorderSlotsScreen({
    super.key,
    required this.rule,
    required this.canWrite,
    this.groupId,
    this.groupSize = 1,
  });

  @override
  State<AdminPreorderSlotsScreen> createState() =>
      _AdminPreorderSlotsScreenState();
}

class _AdminPreorderSlotsScreenState extends State<AdminPreorderSlotsScreen> {
  final _api = AdminApiService();
  List<AdminPreorderSlot> _all = [];
  bool get _isGroup => widget.groupId != null;

  @override
  void initState() {
    super.initState();
    _all = List.of(widget.rule.slots)
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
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

  /// Group mode has no single canonical slot id (each rule in the group got
  /// its own row) — re-fetching the representative rule's own rows after
  /// every mutation is simpler and safer than trying to reconstruct local
  /// state from a fan-out response, and guarantees the list matches what the
  /// backend actually has.
  Future<void> _reloadSlots() async {
    try {
      final slots = await _api.getPreorderSlots(widget.rule.id);
      if (!mounted) return;
      setState(() {
        _all = slots..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      });
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _openAddEdit({AdminPreorderSlot? slot}) async {
    final result = await Navigator.of(context, rootNavigator: true)
        .push<AdminPreorderSlot>(
          MaterialPageRoute(
            builder: (_) => _AdminAddEditPreorderSlotScreen(
              ruleId: widget.rule.id,
              groupId: widget.groupId,
              existing: slot,
              canWrite: widget.canWrite,
            ),
          ),
        );
    if (result == null || !mounted) return;
    if (_isGroup) {
      await _reloadSlots();
    } else {
      setState(() {
        _all.removeWhere((s) => s.id == result.id);
        _all.add(result);
        _all.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      });
    }
  }

  Future<void> _toggleActive(AdminPreorderSlot slot, bool active) async {
    final prev = slot.active;
    setState(() => slot.active = active);
    try {
      if (_isGroup) {
        await _api.setGroupPreorderSlotStatus(
          widget.groupId!,
          startTime: slot.startTime,
          endTime: slot.endTime,
          active: active,
        );
      } else {
        await _api.setPreorderSlotStatus(widget.rule.id, slot.id, active);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => slot.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminPreorderSlot slot) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Time Slot',
      message: _isGroup
          ? 'Remove the "${slot.label}" slot from all ${widget.groupSize} rules in this group?'
          : 'Remove the "${slot.label}" slot?',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      if (_isGroup) {
        await _api.deleteGroupPreorderSlot(
          widget.groupId!,
          startTime: slot.startTime,
          endTime: slot.endTime,
        );
      } else {
        await _api.deletePreorderSlot(widget.rule.id, slot.id);
      }
      if (!mounted) return;
      setState(() => _all.removeWhere((s) => s.id == slot.id));
      _showSnack('Time slot removed');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isGroup
        ? '${widget.groupSize} ${widget.rule.scopeType == 'product' ? 'Products' : 'Categories'} — Time Slots'
        : '${widget.rule.targetLabel} — Time Slots';
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(title),
      body: ListView(
        // Bottom padding must clear the "Add Slot" FAB plus the device's
        // system nav inset — plain AdminSpace.lg on all sides left the last
        // slot card's edit/delete row sitting right behind the FAB.
        padding: EdgeInsets.fromLTRB(
          AdminSpace.lg,
          AdminSpace.lg,
          AdminSpace.lg,
          100 + MediaQuery.of(context).padding.bottom,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kAdminPrimarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _isGroup
                  ? 'These time-of-day windows apply to all ${widget.groupSize} ${widget.rule.scopeType == 'product' ? 'products' : 'categories'} in this group — add, edit, or remove a slot once and it updates everywhere.'
                  : 'Customers scheduling delivery for this rule choose one of these time-of-day windows.',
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
                icon: Icons.schedule_outlined,
                title: 'No time slots',
                message:
                    'Add at least one delivery window, e.g. "9 AM - 12 PM".',
              ),
            )
          else
            ...List.generate(_all.length, (i) {
              final slot = _all[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                child: _PreorderSlotCard(
                  slot: slot,
                  canWrite: widget.canWrite,
                  onToggleActive: (v) => _toggleActive(slot, v),
                  onEdit: () => _openAddEdit(slot: slot),
                  onDelete: () => _delete(slot),
                ),
              );
            }),
        ],
      ),
      floatingActionButton: !widget.canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddEdit(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Add Slot',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
    );
  }
}

class _PreorderSlotCard extends StatelessWidget {
  final AdminPreorderSlot slot;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _PreorderSlotCard({
    required this.slot,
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
              Icons.schedule_rounded,
              color: kAdminPrimary,
              size: 18,
            ),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  slot.label,
                  style: AdminText.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${slot.startTime} – ${slot.endTime}',
                  style: AdminText.subtitle,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Switch.adaptive(
                      value: slot.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: canWrite ? onToggleActive : null,
                    ),
                    Text(
                      slot.active ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: slot.active ? kAdminPrimary : kEyebrow,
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

class _AdminAddEditPreorderSlotScreen extends StatefulWidget {
  final int ruleId;
  final AdminPreorderSlot? existing;
  final bool canWrite;

  /// Non-null => save fans this slot out across every rule sharing this
  /// group id instead of touching only [ruleId]. On edit, the slot being
  /// edited is matched on the OTHER rules by its current (start, end) time.
  final String? groupId;

  const _AdminAddEditPreorderSlotScreen({
    required this.ruleId,
    this.existing,
    required this.canWrite,
    this.groupId,
  });

  @override
  State<_AdminAddEditPreorderSlotScreen> createState() =>
      _AdminAddEditPreorderSlotScreenState();
}

class _AdminAddEditPreorderSlotScreenState
    extends State<_AdminAddEditPreorderSlotScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _labelCtrl;
  late TextEditingController _sortOrderCtrl;
  late bool _active;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  bool _saving = false;
  String? _saveError;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    _labelCtrl = TextEditingController(text: s?.label ?? '');
    _sortOrderCtrl = TextEditingController(text: '${s?.sortOrder ?? 0}');
    _active = s?.active ?? true;
    _startTime = s == null ? null : _parseTimeOfDay(s.startTime);
    _endTime = s == null ? null : _parseTimeOfDay(s.endTime);
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _sortOrderCtrl.dispose();
    super.dispose();
  }

  static TimeOfDay? _parseTimeOfDay(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  static String _fmtTimeOfDay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          (isStart ? _startTime : _endTime) ??
          const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_startTime == null || _endTime == null) {
      setState(() => _saveError = 'Please select both a start and end time.');
      return;
    }
    final startMinutes = _startTime!.hour * 60 + _startTime!.minute;
    final endMinutes = _endTime!.hour * 60 + _endTime!.minute;
    if (endMinutes <= startMinutes) {
      setState(() => _saveError = 'End time must be after start time.');
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final label = _labelCtrl.text.trim();
    final sortOrder = int.tryParse(_sortOrderCtrl.text.trim()) ?? 0;

    try {
      final AdminPreorderSlot saved;
      final groupId = widget.groupId;
      if (groupId != null) {
        if (_isEdit) {
          await _api.updateGroupPreorderSlot(
            groupId,
            matchStartTime: widget.existing!.startTime,
            matchEndTime: widget.existing!.endTime,
            label: label,
            startTime: _fmtTimeOfDay(_startTime!),
            endTime: _fmtTimeOfDay(_endTime!),
            sortOrder: sortOrder,
            active: _active,
          );
        } else {
          await _api.createGroupPreorderSlot(
            groupId,
            label: label,
            startTime: _fmtTimeOfDay(_startTime!),
            endTime: _fmtTimeOfDay(_endTime!),
            sortOrder: sortOrder,
            active: _active,
          );
        }
        // Group mode has no single canonical row — the caller reloads the
        // representative rule's slots wholesale, this placeholder just
        // signals "something changed, go reload".
        saved = AdminPreorderSlot(
          id: widget.existing?.id ?? -1,
          preorderRuleId: widget.ruleId,
          label: label,
          startTime: _fmtTimeOfDay(_startTime!),
          endTime: _fmtTimeOfDay(_endTime!),
          sortOrder: sortOrder,
          active: _active,
        );
      } else if (_isEdit) {
        saved = await _api.updatePreorderSlot(
          widget.ruleId,
          widget.existing!.id,
          label: label,
          startTime: _fmtTimeOfDay(_startTime!),
          endTime: _fmtTimeOfDay(_endTime!),
          sortOrder: sortOrder,
          active: _active,
        );
      } else {
        saved = await _api.createPreorderSlot(
          widget.ruleId,
          label: label,
          startTime: _fmtTimeOfDay(_startTime!),
          endTime: _fmtTimeOfDay(_endTime!),
          sortOrder: sortOrder,
          active: _active,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Widget _timeField(String label, TimeOfDay? value, VoidCallback onTap) {
    return AdminFieldLabel(
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.canWrite ? onTap : null,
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
                Icons.access_time_rounded,
                size: 18,
                color: value != null ? kAdminPrimary : kEyebrow,
              ),
              const SizedBox(width: 10),
              Text(
                value != null ? value.format(context) : 'Select time',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: value != null ? FontWeight.w700 : FontWeight.w500,
                  color: value != null ? kInk : kEyebrow,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        widget.groupId != null
            ? (_isEdit
                  ? 'Edit Time Slot (Whole Group)'
                  : 'Add Time Slot (Whole Group)')
            : (_isEdit ? 'Edit Time Slot' : 'Add Time Slot'),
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
                label: 'Label *',
                child: TextFormField(
                  controller: _labelCtrl,
                  enabled: widget.canWrite,
                  decoration: adminInputDecoration('e.g. 9 AM - 12 PM'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
              ),
              const SizedBox(height: AdminSpace.md),
              Row(
                children: [
                  Expanded(
                    child: _timeField(
                      'Start Time *',
                      _startTime,
                      () => _pickTime(isStart: true),
                    ),
                  ),
                  const SizedBox(width: AdminSpace.md),
                  Expanded(
                    child: _timeField(
                      'End Time *',
                      _endTime,
                      () => _pickTime(isStart: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Sort Order',
                child: TextFormField(
                  controller: _sortOrderCtrl,
                  enabled: widget.canWrite,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: adminInputDecoration(
                    'Lower shows first — default 0',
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
                  label: 'Save Time Slot',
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

// ─── "Check a product" resolve tool ────────────────────────────────────────

class AdminPreorderResolveScreen extends StatefulWidget {
  const AdminPreorderResolveScreen({super.key});

  @override
  State<AdminPreorderResolveScreen> createState() =>
      _AdminPreorderResolveScreenState();
}

class _AdminPreorderResolveScreenState
    extends State<AdminPreorderResolveScreen> {
  final _api = AdminApiService();
  final _pincodeCtrl = TextEditingController();
  ProductPickResult? _product;
  bool _checked = false;
  bool _loading = false;
  String? _error;
  AdminPreorderRule? _result;

  @override
  void dispose() {
    _pincodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickProduct() async {
    final result = await showProductPicker(context);
    if (result == null) return;
    setState(() {
      _product = result;
      _checked = false;
      _result = null;
      _error = null;
    });
  }

  Future<void> _check() async {
    if (_product == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final pincode = _pincodeCtrl.text.trim();
      final result = await _api.resolvePreorder(
        productId: _product!.id,
        pincode: pincode.isEmpty ? null : pincode,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _checked = true;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Check a Product'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AdminSpace.lg),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kAdminPrimarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Pick a product (and optionally a pincode) to see which preorder rule, if any, applies to it right now.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: kAdminPrimary,
                ),
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Product *',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _pickProduct,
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
                        Icons.inventory_2_outlined,
                        size: 18,
                        color: _product != null ? kAdminPrimary : kEyebrow,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _product != null
                              ? '${_product!.name} (${_product!.sku})'
                              : 'Select a product',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: _product != null
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _product != null ? kInk : kEyebrow,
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
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Pincode (optional)',
              child: TextFormField(
                controller: _pincodeCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: adminInputDecoration(
                  'Narrow the check to a delivery pincode',
                ),
              ),
            ),
            const SizedBox(height: AdminSpace.lg),
            AdminFilledButton(
              label: 'Check',
              loading: _loading,
              onPressed: (_product == null || _loading) ? null : _check,
            ),
            const SizedBox(height: AdminSpace.lg),
            if (_error != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kDangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 13, color: kDanger),
                ),
              )
            else if (_checked)
              _result == null
                  ? Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: kAdminPrimarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: kAdminPrimary,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'This product is not under preorder.',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: kAdminPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : AdminCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _scopeIcon(_result!.scopeType),
                                color: kAdminPrimary,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${_scopeLabels[_result!.scopeType]} rule applies',
                                style: AdminText.title,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Target: ${_result!.targetLabel}',
                            style: AdminText.subtitle,
                          ),
                          Text(
                            'Window: ${_result!.windowDays ?? 6} day${(_result!.windowDays ?? 6) == 1 ? '' : 's'}',
                            style: AdminText.subtitle,
                          ),
                          Text(
                            'Minimum notice: ${_result!.minLeadHours ?? 12}h',
                            style: AdminText.subtitle,
                          ),
                          if (_result!.note != null &&
                              _result!.note!.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              _result!.note!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: kEyebrow,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            'Time Slots',
                            style: AdminText.title.copyWith(fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          if (_result!.slots.isEmpty)
                            const Text(
                              'None configured.',
                              style: TextStyle(fontSize: 12.5, color: kEyebrow),
                            )
                          else
                            ..._result!.slots.map(
                              (s) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '• ${s.label} (${s.startTime}–${s.endTime})',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: kInk,
                                  ),
                                ),
                              ),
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

// ─── Pincode picker (for the "location" scope) ─────────────────────────────

Future<AdminServiceablePincode?> showPincodePicker(
  BuildContext context, {
  required List<AdminServiceablePincode> pincodes,
  String? selectedPincode,
}) {
  return showModalBottomSheet<AdminServiceablePincode>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PincodePickerSheet(
      pincodes: pincodes,
      selectedPincode: selectedPincode,
    ),
  );
}

class _PincodePickerSheet extends StatefulWidget {
  final List<AdminServiceablePincode> pincodes;
  final String? selectedPincode;
  const _PincodePickerSheet({required this.pincodes, this.selectedPincode});

  @override
  State<_PincodePickerSheet> createState() => _PincodePickerSheetState();
}

class _PincodePickerSheetState extends State<_PincodePickerSheet> {
  String _query = '';

  List<AdminServiceablePincode> get _filtered {
    final q = _query.trim().toLowerCase();
    final list = q.isEmpty
        ? widget.pincodes
        : widget.pincodes.where(
            (p) =>
                p.pincode.toLowerCase().contains(q) ||
                p.town.toLowerCase().contains(q),
          );
    return [...list]..sort((a, b) => a.town.compareTo(b.town));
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
                        'Select Pincode',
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
                  hint: 'Search pincode or town…',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _filtered.isEmpty
                    ? Center(
                        child: Text(
                          widget.pincodes.isEmpty
                              ? 'No serviceable pincodes yet'
                              : 'No match for "${_query.trim()}"',
                          style: const TextStyle(fontSize: 13, color: kEyebrow),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _filtered.length,
                        itemBuilder: (ctx, i) {
                          final p = _filtered[i];
                          final isCurrent = p.pincode == widget.selectedPincode;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: kAdminPrimary.withValues(
                                alpha: 0.12,
                              ),
                              child: const Icon(
                                Icons.location_on_rounded,
                                color: kAdminPrimary,
                                size: 18,
                              ),
                            ),
                            title: Text(
                              p.town,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: kInk,
                              ),
                            ),
                            subtitle: Text(
                              p.pincode,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: kEyebrow,
                              ),
                            ),
                            trailing: isCurrent
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: kAdminPrimary,
                                  )
                                : null,
                            onTap: () => Navigator.pop(context, p),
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

// ─── Product picker (for the "product" scope) ──────────────────────────────

class ProductPickResult {
  final int id;
  final String name;
  final String sku;
  const ProductPickResult({
    required this.id,
    required this.name,
    required this.sku,
  });
}

Future<ProductPickResult?> showProductPicker(BuildContext context) {
  return showModalBottomSheet<ProductPickResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _ProductPickerSheet(),
  );
}

class _ProductPickerSheet extends StatefulWidget {
  const _ProductPickerSheet();

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final _api = AdminApiService();
  static const _pageSize = 50;
  List<AdminProduct> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String? _error;
  String _query = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
      _hasMore = true;
    });
    try {
      final result = await _api.getProducts(
        page: 1,
        limit: _pageSize,
        search: _query.isEmpty ? null : _query,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _hasMore = result.meta.currentPage < result.meta.lastPage;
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

  /// Loads the next page and appends it — without this, the picker only
  /// ever shows its first (`_pageSize`-capped) page, so an area/search with
  /// more products than that silently hides the rest behind whatever the
  /// default `createdAt desc` ordering happened to surface first (e.g. one
  /// vendor's recent bulk import crowding out every other vendor's catalog).
  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final result = await _api.getProducts(
        page: nextPage,
        limit: _pageSize,
        search: _query.isEmpty ? null : _query,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...result.items];
        _page = nextPage;
        _hasMore = result.meta.currentPage < result.meta.lastPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _onSearchChanged(String v) {
    _query = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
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
                        'Select Product',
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
                  hint: 'Search products by name or SKU…',
                  onChanged: _onSearchChanged,
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: kAdminPrimary),
                      )
                    : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(fontSize: 13, color: kDanger),
                        ),
                      )
                    : _items.isEmpty
                    ? Center(
                        child: Text(
                          _query.trim().isEmpty
                              ? 'No products yet'
                              : 'No product matches "${_query.trim()}"',
                          style: const TextStyle(fontSize: 13, color: kEyebrow),
                        ),
                      )
                    : NotificationListener<ScrollNotification>(
                        onNotification: (notification) {
                          if (notification.metrics.pixels >= notification.metrics.maxScrollExtent - 200) {
                            _loadMore();
                          }
                          return false;
                        },
                        child: ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: _items.length + (_hasMore ? 1 : 0),
                          itemBuilder: (ctx, i) {
                            if (i >= _items.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)),
                              );
                            }
                            final p = _items[i];
                            return ListTile(
                              leading: AdminThumb(
                                url: p.imageUrl,
                                size: 40,
                                fallbackIcon: Icons.inventory_2_outlined,
                              ),
                              title: Text(
                                p.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: kInk,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${p.sku} · ${p.categoryName}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: kEyebrow,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => Navigator.pop(
                                context,
                                ProductPickResult(
                                  id: p.id,
                                  name: p.name,
                                  sku: p.sku,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Multi-select product picker (for scoping a rule to several products at
// once, and for a vendor rule's optional product narrowing filter) ────────

/// Multi-select sibling of [showProductPicker] — same debounced server
/// search, but tapping a row toggles it into a running selection (shown via
/// a checkbox) instead of immediately closing the sheet. A persistent
/// bottom bar commits the selection. Returns `null` if dismissed without
/// confirming, or a (possibly empty, if "Done" was tapped with nothing
/// picked) list of [ProductPickResult] otherwise.
///
/// Pass [initialSelected] (whatever the field currently shows) when
/// reopening the picker to adjust an existing selection, and [excludeIds]
/// (already in a group) to gray those rows out — same conventions as
/// [showMultiCategoryPicker] in admin_categories_screen.dart. Kept local to
/// this file rather than promoted into a shared picker module — same
/// reasoning as why [showPincodePicker] stays local here: no other screen
/// needs a multi-select product picker yet.
///
/// Pass [vendorId] when narrowing a vendor-scoped preorder rule to some of
/// that vendor's own products — search is then scoped to just that vendor's
/// catalog (via the same endpoint the vendor detail screen's product list
/// uses) instead of the whole platform.
Future<List<ProductPickResult>?> showMultiProductPicker(
  BuildContext context, {
  List<ProductPickResult> initialSelected = const [],
  Set<int> excludeIds = const {},
  int? vendorId,
}) {
  return showModalBottomSheet<List<ProductPickResult>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MultiProductPickerSheet(
      initialSelected: initialSelected,
      excludeIds: excludeIds,
      vendorId: vendorId,
    ),
  );
}

class _MultiProductPickerSheet extends StatefulWidget {
  final List<ProductPickResult> initialSelected;
  final Set<int> excludeIds;
  final int? vendorId;
  const _MultiProductPickerSheet({
    this.initialSelected = const [],
    this.excludeIds = const {},
    this.vendorId,
  });

  @override
  State<_MultiProductPickerSheet> createState() =>
      _MultiProductPickerSheetState();
}

class _MultiProductPickerSheetState extends State<_MultiProductPickerSheet> {
  final _api = AdminApiService();
  static const _pageSize = 50;
  List<AdminProduct> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String? _error;
  String _query = '';
  Timer? _debounce;

  // Selection persists across search-query changes — typing a new search
  // term doesn't lose earlier picks, same convention as
  // _MultiCategoryPickerSheetState._selected in admin_categories_screen.dart.
  late final Map<int, ProductPickResult> _selected = {
    for (final r in widget.initialSelected) r.id: r,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
      _hasMore = true;
    });
    try {
      final vendorId = widget.vendorId;
      final result = vendorId != null
          ? await _api.getVendorProducts(
              vendorId,
              page: 1,
              limit: _pageSize,
              search: _query.isEmpty ? null : _query,
            )
          : await _api.getProducts(
              page: 1,
              limit: _pageSize,
              search: _query.isEmpty ? null : _query,
              areaIds: AdminAreaScope.selectedAreaIds,
            );
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _hasMore = result.meta.currentPage < result.meta.lastPage;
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

  /// See _ProductPickerSheetState._loadMore's matching comment — same
  /// "first page only" gap, same fix, for the multi-select picker.
  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final vendorId = widget.vendorId;
      final result = vendorId != null
          ? await _api.getVendorProducts(
              vendorId,
              page: nextPage,
              limit: _pageSize,
              search: _query.isEmpty ? null : _query,
            )
          : await _api.getProducts(
              page: nextPage,
              limit: _pageSize,
              search: _query.isEmpty ? null : _query,
              areaIds: AdminAreaScope.selectedAreaIds,
            );
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...result.items];
        _page = nextPage;
        _hasMore = result.meta.currentPage < result.meta.lastPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _onSearchChanged(String v) {
    _query = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  bool _isExcluded(AdminProduct p) => widget.excludeIds.contains(p.id);

  void _toggle(AdminProduct p) {
    if (_isExcluded(p)) return;
    setState(() {
      if (_selected.containsKey(p.id)) {
        _selected.remove(p.id);
      } else {
        _selected[p.id] = ProductPickResult(id: p.id, name: p.name, sku: p.sku);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        // Bottom-safe-area only — the top is the drag handle right at the
        // sheet's own edge, not the device's status bar. Without this the
        // "Done" button sits flush against the system nav/gesture bar on
        // phones with 3-button nav or an inset gesture area (it was cut off
        // entirely in some cases).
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
                        'Select Products',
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
                  hint: 'Search products by name or SKU…',
                  onChanged: _onSearchChanged,
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: kAdminPrimary),
                      )
                    : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(fontSize: 13, color: kDanger),
                        ),
                      )
                    : _items.isEmpty
                    ? Center(
                        child: Text(
                          _query.trim().isEmpty
                              ? 'No products yet'
                              : 'No product matches "${_query.trim()}"',
                          style: const TextStyle(fontSize: 13, color: kEyebrow),
                        ),
                      )
                    : NotificationListener<ScrollNotification>(
                        onNotification: (notification) {
                          if (notification.metrics.pixels >= notification.metrics.maxScrollExtent - 200) {
                            _loadMore();
                          }
                          return false;
                        },
                        child: ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _items.length + (_hasMore ? 1 : 0),
                        itemBuilder: (ctx, i) {
                          if (i >= _items.length) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)),
                            );
                          }
                          final p = _items[i];
                          final isSelected = _selected.containsKey(p.id);
                          final isExcluded = _isExcluded(p);
                          return ListTile(
                            // Checkbox + thumbnail together — the image
                            // is what makes similarly-named products
                            // easy to tell apart at a glance while
                            // multi-selecting.
                            leading: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Checkbox(
                                  value: isExcluded ? true : isSelected,
                                  activeColor: isExcluded
                                      ? kEyebrow
                                      : kAdminPrimary,
                                  onChanged: isExcluded
                                      ? null
                                      : (_) => _toggle(p),
                                ),
                                Opacity(
                                  opacity: isExcluded ? 0.4 : 1,
                                  child: AdminThumb(
                                    url: p.imageUrl,
                                    size: 36,
                                    fallbackIcon: Icons.inventory_2_outlined,
                                  ),
                                ),
                              ],
                            ),
                            title: Text(
                              p.name,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: isExcluded ? kEyebrow : kInk,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              isExcluded
                                  ? 'Already added · ${p.sku} · ${p.categoryName}'
                                  : '${p.sku} · ${p.categoryName}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: kEyebrow,
                                fontStyle: isExcluded
                                    ? FontStyle.italic
                                    : FontStyle.normal,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _toggle(p),
                          );
                        },
                        ),
                      ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _selected.isEmpty
                        ? null
                        : () =>
                              Navigator.pop(context, _selected.values.toList()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kAdminPrimary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: kAdminPrimary.withValues(
                        alpha: 0.4,
                      ),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _selected.isEmpty
                          ? 'Select products'
                          : 'Done (${_selected.length} selected)',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
