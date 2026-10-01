import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk, kCardBorder;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';

/// Lets an admin set the minimum cart total required before a customer can
/// check out, per area — see Models/MinimumOrderRule.cs /
/// MinimumOrderService on the API side. A rule with no area applies to any
/// area that has no more specific rule of its own; 0 means no minimum is
/// enforced for that area.
class AdminMinOrderScreen extends StatefulWidget {
  const AdminMinOrderScreen({super.key});

  @override
  State<AdminMinOrderScreen> createState() => _AdminMinOrderScreenState();
}

class _AdminMinOrderScreenState extends State<AdminMinOrderScreen> {
  final _api = AdminApiService();

  List<AdminMinOrderRule> _all = [];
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
      if (mounted) setState(() => _canWrite = v['min_order']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final rules = await _api.getMinOrderRules(areaIds: AdminAreaScope.selectedAreaIds);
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

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? kDanger : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  void _openAddEdit({AdminMinOrderRule? rule}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => _AdminAddEditMinOrderRuleScreen(rule: rule)),
    );
    if (result == true && mounted) _load();
  }

  Future<void> _toggleActive(AdminMinOrderRule rule, bool active) async {
    final prev = rule.active;
    setState(() => rule.active = active);
    try {
      await _api.updateMinOrderRule(
        rule.id,
        minimumOrderValue: rule.minimumOrderValue,
        areaId: rule.areaId,
        active: active,
        // Without this, the API's default ('regular') would silently
        // overwrite a preorder rule's scope on every toggle.
        scopeType: rule.scopeType,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => rule.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminMinOrderRule rule) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Rule',
      message: 'Remove the minimum order rule for "${rule.areaName ?? 'every area'}"? Checkout will stop enforcing a minimum there immediately.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteMinOrderRule(rule.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((r) => r.id == rule.id));
      _showSnack('Rule removed');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Minimum Order'),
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
                                  icon: Icons.shopping_cart_checkout_rounded,
                                  title: 'No minimum order rules yet',
                                  message: 'Set the smallest cart total a customer must reach before checking out — per area, or leave the area unset to cover any area without its own rule.',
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
                                final rule = _all[i];
                                return _MinOrderRuleCard(
                                  rule: rule,
                                  canWrite: _canWrite,
                                  onToggleActive: (v) => _toggleActive(rule, v),
                                  onEdit: () => _openAddEdit(rule: rule),
                                  onDelete: () => _delete(rule),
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
              label: const Text('Add Rule', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _MinOrderRuleCard extends StatelessWidget {
  final AdminMinOrderRule rule;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _MinOrderRuleCard({
    required this.rule,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
  });

  String get _amountLabel =>
      '₹${rule.minimumOrderValue.toStringAsFixed(rule.minimumOrderValue.truncateToDouble() == rule.minimumOrderValue ? 0 : 2)}';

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
            child: const Icon(Icons.shopping_cart_checkout_rounded, color: kAdminPrimary, size: 20),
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
                        rule.areaName ?? 'Every other area',
                        style: AdminText.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(_amountLabel, style: AdminText.title.copyWith(color: kAdminPrimary)),
                  ],
                ),
                const SizedBox(height: 4),
                // An area can now have both a "regular" and a "preorder" rule
                // side by side (see MinimumOrderRule.ScopeType) — this badge
                // is the only thing telling those two cards apart.
                StatusPill(
                  label: rule.isPreorder ? 'Preorder' : 'Regular',
                  color: rule.isPreorder ? kAdminPrimary : kEyebrow,
                  dense: true,
                ),
                const SizedBox(height: 4),
                Text(
                  rule.minimumOrderValue == 0
                      ? 'No minimum enforced'
                      : rule.areaName != null
                          ? 'Minimum cart total in ${rule.areaName}'
                          : 'Fallback for any area without its own rule',
                  style: AdminText.subtitle,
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

class _AdminAddEditMinOrderRuleScreen extends StatefulWidget {
  final AdminMinOrderRule? rule;
  const _AdminAddEditMinOrderRuleScreen({this.rule});

  @override
  State<_AdminAddEditMinOrderRuleScreen> createState() => _AdminAddEditMinOrderRuleScreenState();
}

class _AdminAddEditMinOrderRuleScreenState extends State<_AdminAddEditMinOrderRuleScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _amountCtrl;
  late bool _active;
  int? _areaId;
  String? _areaName;
  late String _scopeType;

  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  bool _saving = false;
  String? _saveError;

  // Fail-closed: the Save button stays hidden until the server confirms
  // write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    _amountCtrl = TextEditingController(
        text: r != null ? _formatAmount(r.minimumOrderValue) : '');
    _active = r?.active ?? true;
    _areaId = r?.areaId;
    _areaName = r?.areaName;
    _scopeType = r?.scopeType ?? 'regular';
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['min_order']?.canWrite ?? false);
    }).catchError((_) {});
    _api.getAreaOptions().then((areas) {
      if (mounted) setState(() { _areas = areas; _loadingAreas = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
  }

  static String _formatAmount(double v) => v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;

    try {
      if (widget.rule != null) {
        await _api.updateMinOrderRule(
          widget.rule!.id,
          minimumOrderValue: amount,
          areaId: _areaId,
          active: _active,
          scopeType: _scopeType,
        );
      } else {
        await _api.createMinOrderRule(
          minimumOrderValue: amount,
          areaId: _areaId,
          active: _active,
          scopeType: _scopeType,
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
    final isEdit = widget.rule != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Rule' : 'Add Rule',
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
      body: Form(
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
                child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: kDanger)),
              ),
              const SizedBox(height: AdminSpace.md),
            ],
            AdminFieldLabel(
              label: 'Applies To *',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ('regular', 'Regular items', Icons.shopping_bag_outlined),
                  ('preorder', 'Preorder items', Icons.event_available_outlined),
                ].map((opt) {
                  final (value, label, icon) = opt;
                  final selected = _scopeType == value;
                  return ChoiceChip(
                    label: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : kInk,
                      ),
                    ),
                    avatar: Icon(icon, size: 15, color: selected ? Colors.white : kAdminPrimary),
                    selected: selected,
                    selectedColor: kAdminPrimary,
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                      side: const BorderSide(color: kCardBorder),
                    ),
                    // Locked once created — changing it after the fact would
                    // effectively move this rule into the other bucket,
                    // which is confusing when a rule for that (area, scope)
                    // pair may already exist; delete and re-add instead.
                    onSelected: (!_canWrite || isEdit)
                        ? null
                        : (_) => setState(() => _scopeType = value),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              isEdit
                  ? 'Locked after creation — remove and re-add this rule to change it.'
                  : 'Regular items use this at normal checkout; preorder items use it when placing preorder-scheduled orders.',
              style: const TextStyle(fontSize: 11.5, color: kEyebrow),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Minimum Order Value (₹) *',
              child: TextFormField(
                controller: _amountCtrl,
                enabled: _canWrite,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                decoration: adminInputDecoration('e.g. 199'),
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
              'Set to 0 to allow checkout at any cart value for this area.',
              style: TextStyle(fontSize: 11.5, color: kEyebrow),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Area',
              child: AdminAreaField(
                areas: _areas,
                loadingAreas: _loadingAreas,
                selectedId: _areaId,
                selectedName: _areaName,
                enabled: _canWrite,
                emptyLabel: 'Defaults to Darsi',
                pickerTitle: 'Select Area for This Rule',
                onChanged: (area) => setState(() {
                  _areaId = area?.id;
                  _areaName = area?.name;
                }),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Leave unset to default this rule to Darsi. To cover every area that has no rule of its own, edit an existing rule and clear its area.',
              style: TextStyle(fontSize: 11.5, color: kEyebrow),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Status',
              child: Row(
                children: [
                  Switch.adaptive(
                    value: _active,
                    activeThumbColor: kAdminPrimary,
                    onChanged: _canWrite ? (v) => setState(() => _active = v) : null,
                  ),
                  Text(
                    _active ? 'Active' : 'Inactive',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _active ? kAdminPrimary : kEyebrow,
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
