import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';

class AdminServiceAreasScreen extends StatefulWidget {
  const AdminServiceAreasScreen({super.key});

  @override
  State<AdminServiceAreasScreen> createState() => _AdminServiceAreasScreenState();
}

class _AdminServiceAreasScreenState extends State<AdminServiceAreasScreen> {
  final _api = AdminApiService();

  List<AdminServiceablePincode> _all = [];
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
      if (mounted) setState(() => _canWrite = v['service_areas']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final areas = await _api.getServiceAreas(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _all = areas;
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

  void _openAddEdit({AdminServiceablePincode? pincode}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => _AdminAddEditServiceAreaScreen(pincode: pincode)),
    );
    if (result == true && mounted) _load();
  }

  Future<void> _toggleActive(AdminServiceablePincode pincode, bool active) async {
    final prev = pincode.active;
    setState(() => pincode.active = active);
    try {
      await _api.setServiceAreaStatus(pincode.id, active);
    } catch (e) {
      if (!mounted) return;
      setState(() => pincode.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _delete(AdminServiceablePincode pincode) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Remove Pincode',
      message: 'Stop delivering to ${pincode.town} (${pincode.pincode})? Customers will no longer be able to order to this pincode.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await _api.deleteServiceArea(pincode.id);
      if (!mounted) return;
      setState(() => _all.removeWhere((p) => p.id == pincode.id));
      _showSnack('Pincode removed');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Service Areas'),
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
                                  icon: Icons.location_on_outlined,
                                  title: 'No serviceable pincodes yet',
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
                                final pincode = _all[i];
                                return _ServiceAreaCard(
                                  pincode: pincode,
                                  canWrite: _canWrite,
                                  onToggleActive: (v) => _toggleActive(pincode, v),
                                  onEdit: () => _openAddEdit(pincode: pincode),
                                  onDelete: () => _delete(pincode),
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
              label: const Text('Add Pincode', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _ServiceAreaCard extends StatelessWidget {
  final AdminServiceablePincode pincode;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ServiceAreaCard({
    required this.pincode,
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
            child: const Icon(Icons.location_on_rounded, color: kAdminPrimary, size: 22),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(pincode.town, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    Text(pincode.pincode, style: AdminText.title.copyWith(color: kAdminPrimary)),
                  ],
                ),
                if ((pincode.district ?? '').isNotEmpty || (pincode.postalDivision ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    [pincode.district, pincode.postalDivision].where((s) => (s ?? '').isNotEmpty).join(' · '),
                    style: AdminText.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  pincode.areaName != null ? 'Area: ${pincode.areaName}' : 'No area linked yet',
                  style: AdminText.subtitle.copyWith(
                    color: pincode.areaName != null ? kAdminPrimary : kEyebrow,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Switch.adaptive(
                      value: pincode.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: canWrite ? onToggleActive : null,
                    ),
                    Text(
                      pincode.active ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: pincode.active ? kAdminPrimary : kEyebrow,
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

class _AdminAddEditServiceAreaScreen extends StatefulWidget {
  final AdminServiceablePincode? pincode;
  const _AdminAddEditServiceAreaScreen({this.pincode});

  @override
  State<_AdminAddEditServiceAreaScreen> createState() => _AdminAddEditServiceAreaScreenState();
}

class _AdminAddEditServiceAreaScreenState extends State<_AdminAddEditServiceAreaScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _pincodeCtrl;
  late TextEditingController _townCtrl;
  late TextEditingController _districtCtrl;
  late TextEditingController _postalDivisionCtrl;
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
    final p = widget.pincode;
    _pincodeCtrl = TextEditingController(text: p?.pincode ?? '');
    _townCtrl = TextEditingController(text: p?.town ?? '');
    _districtCtrl = TextEditingController(text: p?.district ?? '');
    _postalDivisionCtrl = TextEditingController(text: p?.postalDivision ?? '');
    _active = p?.active ?? true;
    _areaId = p?.areaId;
    _areaName = p?.areaName;
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['service_areas']?.canWrite ?? false);
    }).catchError((_) {});
    _api.getAreaOptions().then((areas) {
      if (mounted) setState(() {
        _areas = areas;
        _loadingAreas = false;
      });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
  }

  @override
  void dispose() {
    _pincodeCtrl.dispose();
    _townCtrl.dispose();
    _districtCtrl.dispose();
    _postalDivisionCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final pincode = _pincodeCtrl.text.trim();
    final town = _townCtrl.text.trim();
    final district = _districtCtrl.text.trim().isEmpty ? null : _districtCtrl.text.trim();
    final postalDivision = _postalDivisionCtrl.text.trim().isEmpty ? null : _postalDivisionCtrl.text.trim();

    try {
      if (widget.pincode != null) {
        await _api.updateServiceArea(
          widget.pincode!.id,
          pincode: pincode,
          town: town,
          district: district,
          postalDivision: postalDivision,
          active: _active,
          areaId: _areaId,
        );
      } else {
        await _api.createServiceArea(
          pincode: pincode,
          town: town,
          district: district,
          postalDivision: postalDivision,
          active: _active,
          areaId: _areaId,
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
    final isEdit = widget.pincode != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Pincode' : 'Add Pincode',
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
                        'You have view-only access to Service Areas.',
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
              label: 'Pincode *',
              child: TextFormField(
                controller: _pincodeCtrl,
                enabled: _canWrite,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: adminInputDecoration('e.g. 523247'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Town *',
              child: TextFormField(
                controller: _townCtrl,
                enabled: _canWrite,
                decoration: adminInputDecoration('e.g. Darsi'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'District',
              child: TextFormField(
                controller: _districtCtrl,
                enabled: _canWrite,
                decoration: adminInputDecoration('e.g. Prakasam'),
              ),
            ),
            const SizedBox(height: AdminSpace.md),
            AdminFieldLabel(
              label: 'Postal Division',
              child: TextFormField(
                controller: _postalDivisionCtrl,
                enabled: _canWrite,
                decoration: adminInputDecoration('e.g. Markapur Division'),
              ),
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
                emptyLabel: 'No area linked (won\'t resolve area-scoped data)',
                pickerTitle: 'Link Pincode to Area',
                onChanged: (area) => setState(() {
                  _areaId = area?.id;
                  _areaName = area?.name;
                }),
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
              AdminFilledButton(label: 'Save Pincode', loading: _saving, onPressed: _saving ? null : _save),
          ],
        ),
        ),
      ),
    );
  }
}
