import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';

/// Admin CRUD for delivery Areas (backend `Area` via `/api/v1/admin/areas`)
/// — the top-level zone concept a vendor is assigned to (see the Areas field
/// on AdminAddEditVendorScreen) and a customer picks at signup. Structurally
/// mirrors AdminServiceAreasScreen (the older, distinct pincode-allowlist
/// screen) — same list/card/form shape, gated on the "areas" permission key.
class AdminAreasScreen extends StatefulWidget {
  const AdminAreasScreen({super.key});

  @override
  State<AdminAreasScreen> createState() => _AdminAreasScreenState();
}

class _AdminAreasScreenState extends State<AdminAreasScreen> {
  final _api = AdminApiService();

  List<AdminArea> _all = [];
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['areas']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final result = await _api.getAreas(limit: 200);
      if (!mounted) return;
      setState(() {
        _all = result.items;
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

  void _openAddEdit({AdminArea? area}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => _AdminAddEditAreaScreen(area: area)),
    );
    if (result == true && mounted) _load();
  }

  Future<void> _toggleActive(AdminArea area, bool active) async {
    final prev = area.active;
    setState(() => area.active = active);
    try {
      await _api.setAreaStatus(area.id, active);
    } catch (e) {
      if (!mounted) return;
      setState(() => area.active = prev);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Areas'),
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
                                  icon: Icons.map_outlined,
                                  title: 'No areas yet',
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
                                final area = _all[i];
                                return _AreaCard(
                                  area: area,
                                  canWrite: _canWrite,
                                  onToggleActive: (v) => _toggleActive(area, v),
                                  onEdit: () => _openAddEdit(area: area),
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
              label: const Text('Add Area', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }
}

class _AreaCard extends StatelessWidget {
  final AdminArea area;
  final bool canWrite;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onEdit;
  const _AreaCard({
    required this.area,
    required this.canWrite,
    required this.onToggleActive,
    required this.onEdit,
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
            child: const Icon(Icons.map_rounded, color: kAdminPrimary, size: 22),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(area.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  '${area.vendorCount} vendor${area.vendorCount == 1 ? '' : 's'} · ${area.pincodeCount} pincode${area.pincodeCount == 1 ? '' : 's'}',
                  style: AdminText.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Switch.adaptive(
                      value: area.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: canWrite ? onToggleActive : null,
                    ),
                    Text(
                      area.active ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: area.active ? kAdminPrimary : kEyebrow,
                      ),
                    ),
                    const Spacer(),
                    if (canWrite)
                      AdminIconAction(icon: Icons.edit_outlined, color: kAdminPrimary, onTap: onEdit),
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

class _AdminAddEditAreaScreen extends StatefulWidget {
  final AdminArea? area;
  const _AdminAddEditAreaScreen({this.area});

  @override
  State<_AdminAddEditAreaScreen> createState() => _AdminAddEditAreaScreenState();
}

class _AdminAddEditAreaScreenState extends State<_AdminAddEditAreaScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _nameTeCtrl;
  late TextEditingController _sortOrderCtrl;
  late bool _active;
  bool _saving = false;
  String? _saveError;
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    final a = widget.area;
    _nameCtrl = TextEditingController(text: a?.name ?? '');
    _nameTeCtrl = TextEditingController(text: a?.nameTe ?? '');
    _sortOrderCtrl = TextEditingController(text: '${a?.sortOrder ?? 0}');
    _active = a?.active ?? true;
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['areas']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nameTeCtrl.dispose();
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
    final nameTe = _nameTeCtrl.text.trim().isEmpty ? null : _nameTeCtrl.text.trim();
    final sortOrder = int.tryParse(_sortOrderCtrl.text.trim()) ?? 0;

    try {
      if (widget.area != null) {
        await _api.updateArea(widget.area!.id, name: name, nameTe: nameTe, active: _active, sortOrder: sortOrder);
      } else {
        await _api.createArea(name: name, nameTe: nameTe, active: _active, sortOrder: sortOrder);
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
    final isEdit = widget.area != null;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        isEdit ? 'Edit Area' : 'Add Area',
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
                  child: const Row(
                    children: [
                      Icon(Icons.visibility_outlined, size: 16, color: kAdminPrimary),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'You have view-only access to Areas.',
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
                  decoration: BoxDecoration(color: kDangerSoft, borderRadius: BorderRadius.circular(12)),
                  child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: kDanger)),
                ),
                const SizedBox(height: AdminSpace.md),
              ],
              AdminFieldLabel(
                label: 'Name *',
                child: TextFormField(
                  controller: _nameCtrl,
                  enabled: _canWrite,
                  decoration: adminInputDecoration('e.g. Darsi'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
              ),
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Name (Telugu)',
                child: TextFormField(
                  controller: _nameTeCtrl,
                  enabled: _canWrite,
                  decoration: adminInputDecoration('e.g. దర్శి'),
                ),
              ),
              const SizedBox(height: AdminSpace.md),
              AdminFieldLabel(
                label: 'Sort Order',
                child: TextFormField(
                  controller: _sortOrderCtrl,
                  enabled: _canWrite,
                  keyboardType: TextInputType.number,
                  decoration: adminInputDecoration('0'),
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
                AdminFilledButton(label: 'Save Area', loading: _saving, onPressed: _saving ? null : _save),
            ],
          ),
        ),
      ),
    );
  }
}
