import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';

/// Lets an admin set the refund window — how many days after an order is
/// delivered the customer's "Request Refund" and the admin's "Issue Refund"
/// buttons stay available — per area, see Models/RefundWindowRule.cs /
/// AccountService.GetRefundWindowDaysAsync on the API side. A rule with no
/// area applies to any area that has no more specific rule of its own.
class AdminRefundSettingsScreen extends StatefulWidget {
  const AdminRefundSettingsScreen({super.key});

  @override
  State<AdminRefundSettingsScreen> createState() => _AdminRefundSettingsScreenState();
}

class _AdminRefundSettingsScreenState extends State<AdminRefundSettingsScreen> {
  final _api = AdminApiService();

  List<AdminRefundWindowRule> _all = [];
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
      if (mounted) setState(() => _canWrite = v['refund_window']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final rules = await _api.getRefundWindowRules(areaIds: AdminAreaScope.selectedAreaIds);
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

  void _openAddEdit({AdminRefundWindowRule? rule}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => _AdminAddEditRefundWindowRuleScreen(rule: rule)),
    );
    if (result == true && mounted) _load();
  }

  Future<void> _toggleActive(AdminRefundWindowRule rule, bool active) async {
    final prev = rule.active;
    setState(() => rule.active = active);
    try {
      await _api.updateRefundWindowRule(
        rule.id,
        windowDays: rule.windowDays,
        areaId: rule.areaId,
        active: active,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => rule.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminRefundWindowRule rule) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Rule',
      message: 'Remove the refund window rule for "${rule.areaName ?? 'every area'}"? Refund eligibility there will fall back to the default (7 days) immediately.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteRefundWindowRule(rule.id);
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
      appBar: adminAppBar('Refund Window'),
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
                                  icon: Icons.event_busy_rounded,
                                  title: 'No refund window rules yet',
                                  message: 'Set how many days after delivery a refund can still be requested — per area, or leave the area unset to cover any area without its own rule.',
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
                                return _RefundWindowRuleCard(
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

class _RefundWindowRuleCard extends StatelessWidget {
  final AdminRefundWindowRule rule;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _RefundWindowRuleCard({
    required this.rule,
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
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: kAdminPrimarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.event_busy_rounded, color: kAdminPrimary, size: 20),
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
                    Text(
                      '${rule.windowDays} day${rule.windowDays == 1 ? '' : 's'}',
                      style: AdminText.title.copyWith(color: kAdminPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  rule.areaName != null
                      ? 'Refund window in ${rule.areaName}'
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

class _AdminAddEditRefundWindowRuleScreen extends StatefulWidget {
  final AdminRefundWindowRule? rule;
  const _AdminAddEditRefundWindowRuleScreen({this.rule});

  @override
  State<_AdminAddEditRefundWindowRuleScreen> createState() => _AdminAddEditRefundWindowRuleScreenState();
}

class _AdminAddEditRefundWindowRuleScreenState extends State<_AdminAddEditRefundWindowRuleScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _daysCtrl;
  late bool _active;
  int? _areaId;
  String? _areaName;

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
    _daysCtrl = TextEditingController(text: r != null ? '${r.windowDays}' : '');
    _active = r?.active ?? true;
    _areaId = r?.areaId;
    _areaName = r?.areaName;
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['refund_window']?.canWrite ?? false);
    }).catchError((_) {});
    _api.getAreaOptions().then((areas) {
      if (mounted) setState(() { _areas = areas; _loadingAreas = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
  }

  @override
  void dispose() {
    _daysCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final days = int.tryParse(_daysCtrl.text.trim()) ?? 0;

    try {
      if (widget.rule != null) {
        await _api.updateRefundWindowRule(
          widget.rule!.id,
          windowDays: days,
          areaId: _areaId,
          active: _active,
        );
      } else {
        await _api.createRefundWindowRule(
          windowDays: days,
          areaId: _areaId,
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
              label: 'Refund Window (days) *',
              child: TextFormField(
                controller: _daysCtrl,
                enabled: _canWrite,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: adminInputDecoration('e.g. 7').copyWith(suffixText: 'days'),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null) return 'Required';
                  if (n < 1) return 'Must be 1 or more';
                  return null;
                },
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Once an order is delivered, "Request Refund" (customer app) and '
              '"Issue Refund" (this app) only stay available for this many days.',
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
