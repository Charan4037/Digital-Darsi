import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';

/// Lets an admin set which payment methods (COD / online) are offered at
/// checkout, per area — see Models/PaymentMethodRule.cs /
/// PaymentSettingsService on the API side. A rule with no area applies to
/// any area that has no more specific rule of its own. Razorpay credentials
/// stay global (managed from AdminPaymentSettingsScreen) — one gateway
/// account for the whole platform, not something that varies by area.
class AdminPaymentMethodRulesScreen extends StatefulWidget {
  const AdminPaymentMethodRulesScreen({super.key});

  @override
  State<AdminPaymentMethodRulesScreen> createState() => _AdminPaymentMethodRulesScreenState();
}

class _AdminPaymentMethodRulesScreenState extends State<AdminPaymentMethodRulesScreen> {
  final _api = AdminApiService();

  List<AdminPaymentMethodRule> _all = [];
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
      if (mounted) setState(() => _canWrite = v['payment_settings']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final rules = await _api.getPaymentMethodRules(areaIds: AdminAreaScope.selectedAreaIds);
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

  void _openAddEdit({AdminPaymentMethodRule? rule}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => _AdminAddEditPaymentMethodRuleScreen(rule: rule)),
    );
    if (result == true && mounted) _load();
  }

  Future<void> _toggleActive(AdminPaymentMethodRule rule, bool active) async {
    final prev = rule.active;
    setState(() => rule.active = active);
    try {
      await _api.updatePaymentMethodRule(
        rule.id,
        codEnabled: rule.codEnabled,
        onlineEnabled: rule.onlineEnabled,
        areaId: rule.areaId,
        active: active,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => rule.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminPaymentMethodRule rule) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Rule',
      message: 'Remove the payment method rule for "${rule.areaName ?? 'every area'}"? Checkout there will fall back to the next matching rule (or the platform default) immediately.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deletePaymentMethodRule(rule.id);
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
      appBar: adminAppBar('Payment Method Rules'),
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
                                  icon: Icons.payments_outlined,
                                  title: 'No payment method rules yet',
                                  message: 'Choose which methods (COD / online) are offered at checkout — per area, or leave the area unset to cover any area without its own rule.',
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
                                return _PaymentMethodRuleCard(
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

class _PaymentMethodRuleCard extends StatelessWidget {
  final AdminPaymentMethodRule rule;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _PaymentMethodRuleCard({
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
            child: const Icon(Icons.payments_outlined, color: kAdminPrimary, size: 20),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rule.areaName ?? 'Every other area',
                  style: AdminText.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusPill(
                      label: rule.codEnabled ? 'COD on' : 'COD off',
                      color: rule.codEnabled ? kSuccess : kEyebrow,
                      dense: true,
                    ),
                    StatusPill(
                      label: rule.onlineUsable
                          ? 'Online on'
                          : rule.onlineEnabled
                              ? 'Online on (needs Razorpay keys)'
                              : 'Online off',
                      color: rule.onlineUsable ? kSuccess : kEyebrow,
                      dense: true,
                    ),
                  ],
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

class _AdminAddEditPaymentMethodRuleScreen extends StatefulWidget {
  final AdminPaymentMethodRule? rule;
  const _AdminAddEditPaymentMethodRuleScreen({this.rule});

  @override
  State<_AdminAddEditPaymentMethodRuleScreen> createState() => _AdminAddEditPaymentMethodRuleScreenState();
}

class _AdminAddEditPaymentMethodRuleScreenState extends State<_AdminAddEditPaymentMethodRuleScreen> {
  final _api = AdminApiService();
  late bool _codEnabled;
  late bool _onlineEnabled;
  late bool _active;
  int? _areaId;
  String? _areaName;

  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  bool _razorpayKeysConfigured = false;
  bool _saving = false;
  String? _saveError;

  // Fail-closed: the Save button stays hidden until the server confirms
  // write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    _codEnabled = r?.codEnabled ?? true;
    _onlineEnabled = r?.onlineEnabled ?? false;
    _active = r?.active ?? true;
    _areaId = r?.areaId;
    _areaName = r?.areaName;
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['payment_settings']?.canWrite ?? false);
    }).catchError((_) {});
    _api.getAreaOptions().then((areas) {
      if (mounted) setState(() { _areas = areas; _loadingAreas = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
    _api.getRazorpayKeyStatus().then((keys) {
      if (mounted) setState(() => _razorpayKeysConfigured = keys.hasSecret && keys.keyId.isNotEmpty);
    }).catchError((_) {});
  }

  Future<void> _save() async {
    if (_onlineEnabled && !_razorpayKeysConfigured) {
      setState(() => _saveError = 'Save Razorpay Key ID and Key Secret (Payment Settings screen) before enabling online payment.');
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      if (widget.rule != null) {
        await _api.updatePaymentMethodRule(
          widget.rule!.id,
          codEnabled: _codEnabled,
          onlineEnabled: _onlineEnabled,
          areaId: _areaId,
          active: _active,
        );
      } else {
        await _api.createPaymentMethodRule(
          codEnabled: _codEnabled,
          onlineEnabled: _onlineEnabled,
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
      body: ListView(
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
            label: 'Cash on Delivery',
            child: Row(
              children: [
                Switch.adaptive(
                  value: _codEnabled,
                  activeThumbColor: kAdminPrimary,
                  onChanged: _canWrite ? (v) => setState(() => _codEnabled = v) : null,
                ),
                Text(
                  _codEnabled ? 'Offered' : 'Not offered',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _codEnabled ? kAdminPrimary : kEyebrow),
                ),
              ],
            ),
          ),
          const SizedBox(height: AdminSpace.md),
          AdminFieldLabel(
            label: 'Online Payment (Razorpay)',
            child: Row(
              children: [
                Switch.adaptive(
                  value: _onlineEnabled,
                  activeThumbColor: kAdminPrimary,
                  onChanged: _canWrite ? (v) => setState(() => _onlineEnabled = v) : null,
                ),
                Text(
                  _onlineEnabled ? 'Offered' : 'Not offered',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _onlineEnabled ? kAdminPrimary : kEyebrow),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _razorpayKeysConfigured
                ? 'Razorpay keys are configured for this platform.'
                : 'Razorpay keys aren\'t saved yet — set them in Payment Settings before turning this on.',
            style: TextStyle(fontSize: 11.5, color: _razorpayKeysConfigured ? kEyebrow : kDanger),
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
    );
  }
}
