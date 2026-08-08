import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk, kCardBorder;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';
import 'admin_categories_screen.dart' show showCategoryPicker;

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
      final charges = await _api.getExtraCharges();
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
                          : ListView.separated(
                              padding: const EdgeInsets.all(AdminSpace.lg),
                              itemCount: _all.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                              itemBuilder: (ctx, i) {
                                final charge = _all[i];
                                return _ExtraChargeCard(
                                  charge: charge,
                                  canWrite: _canWrite,
                                  onToggleActive: (v) => _toggleActive(charge, v),
                                  onEdit: () => _openAddEdit(charge: charge),
                                  onDelete: () => _delete(charge),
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
                if (charge.isCategoryScoped) ...[
                  const SizedBox(height: 6),
                  Container(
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
                          charge.categoryName ?? 'Category #${charge.categoryId}',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kAdminPrimary),
                        ),
                      ],
                    ),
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
  late String _chargeType;
  late bool _active;
  int? _categoryId;
  String? _categoryName;
  List<AdminCategory> _categories = [];
  bool _loadingCategories = true;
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
    _chargeType = c?.chargeType ?? 'fixed';
    _active = c?.active ?? true;
    _categoryId = c?.categoryId;
    _categoryName = c?.categoryName;
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['extra_charges']?.canWrite ?? false);
    }).catchError((_) {});
    _api.getCategories().then((cats) {
      if (mounted) setState(() { _categories = cats; _loadingCategories = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingCategories = false);
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _sortOrderCtrl.dispose();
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

    try {
      if (widget.charge != null) {
        await _api.updateExtraCharge(
          widget.charge!.id,
          name: name,
          chargeType: _chargeType,
          amount: amount,
          categoryId: _categoryId,
          sortOrder: sortOrder,
          active: _active,
        );
      } else {
        await _api.createExtraCharge(
          name: name,
          chargeType: _chargeType,
          amount: amount,
          categoryId: _categoryId,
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
      body: Form(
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
              label: 'Category (optional)',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                // Also locked while saving — a tap here during the in-flight
                // save would push this picker's route on top of the screen,
                // and _save()'s own pop (once the request completes) closes
                // whichever route is topmost — this picker, not the form —
                // handing it a bool where it expected a CategoryPickResult.
                onTap: (!_canWrite || _loadingCategories || _saving) ? null : () async {
                  final result = await showCategoryPicker(
                    context,
                    categories: _categories,
                    title: 'Scope Charge to Category',
                  );
                  if (result == null) return;
                  setState(() {
                    _categoryId = result.id;
                    _categoryName = result.name;
                  });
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
                        _categoryId != null ? Icons.category_rounded : Icons.category_outlined,
                        size: 18,
                        color: _categoryId != null ? kAdminPrimary : kEyebrow,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _loadingCategories
                            ? const Text('Loading categories…', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                            : Text(
                                _categoryId != null ? (_categoryName ?? 'Category #$_categoryId') : 'All categories (cart-wide)',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: _categoryId != null ? FontWeight.w700 : FontWeight.w500,
                                  color: _categoryId != null ? kInk : kEyebrow,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                      ),
                      if (_categoryId != null && _canWrite)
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
                      else
                        const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _categoryId != null
                  ? 'Only applies when the cart contains a product from this category or its subcategories.'
                  : 'Leave unset to apply this charge to every cart.',
              style: const TextStyle(fontSize: 11.5, color: kEyebrow),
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
    );
  }
}
