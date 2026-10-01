import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kInk, kMuted, kCardBorder;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';

class AdminRoleFormScreen extends StatefulWidget {
  final AdminRole? role;
  const AdminRoleFormScreen({super.key, this.role});

  @override
  State<AdminRoleFormScreen> createState() => _AdminRoleFormScreenState();
}

class _AdminRoleFormScreenState extends State<AdminRoleFormScreen> {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _isSystem = false;
  String _slug = '';
  String? _loadError;
  bool _accessDenied = false;
  String? _saveError;
  List<AdminPermissionGrant> _grants = [];

  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  int? _areaId;
  String? _areaName;

  // Super Admin (protected, handled by _isSystem already) plus the two
  // seeded generic roles stay global/unscoped forever — matches
  // AdminRolesController.IsReservedGlobalRole on the backend. Every other
  // role (including every brand-new one) must have an Area.
  bool get _areaFieldApplies =>
      !_isSystem && _slug != 'admin' && _slug != 'data-evaluator';

  // Fail-closed: the whole form (fields, matrix, Save) stays disabled/hidden
  // until the server confirms write access — same convention used across
  // the admin module. Combines with `_isSystem` (which is a separate,
  // permanent lock on the protected system roles).
  bool _canWrite = false;

  bool get _isEdit => widget.role != null;

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((p) {
      if (mounted) setState(() => _canWrite = p['roles_admins']?.canWrite ?? false);
    }).catchError((_) {});
    // Always the full list — this configures which areas a ROLE can be
    // scoped to, unrelated to "which area does this record apply to", so it
    // shouldn't be narrowed by whatever the current admin happens to have
    // selected on the dashboard gate right now.
    _api.getAreaOptions(respectAdminScope: false).then((areas) {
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
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _accessDenied = false;
    });
    try {
      if (_isEdit) {
        final detail = await _api.getRole(widget.role!.id);
        if (!mounted) return;
        _nameCtrl.text = detail.name;
        _descCtrl.text = detail.description ?? '';
        setState(() {
          _isSystem = detail.isSystem;
          _slug = detail.slug;
          _areaId = detail.areaId;
          _areaName = detail.areaName;
          _grants = detail.permissions;
          _loading = false;
        });
      } else {
        final catalog = await _api.getPermissionCatalog();
        if (!mounted) return;
        setState(() {
          _grants = catalog
              .map((p) => AdminPermissionGrant(featureKey: p.featureKey, label: p.label, section: p.section, canRead: false, canWrite: false))
              .toList();
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accessDenied = e is AdminAccessDeniedException;
        _loadError = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Map<String, List<AdminPermissionGrant>> get _bySection {
    final map = <String, List<AdminPermissionGrant>>{};
    for (final g in _grants) {
      map.putIfAbsent(g.section, () => []).add(g);
    }
    return map;
  }

  void _setRead(AdminPermissionGrant grant, bool value) {
    setState(() {
      grant.canRead = value;
      if (!value) grant.canWrite = false; // read off implies write off
    });
  }

  void _setWrite(AdminPermissionGrant grant, bool value) {
    setState(() {
      grant.canWrite = value;
      if (value) grant.canRead = true; // write implies read
    });
  }

  Future<void> _save() async {
    if (_isSystem || !_canWrite) return; // protected role / no write access — form fields are disabled anyway
    if (!_formKey.currentState!.validate()) return;
    if (_areaFieldApplies && _areaId == null) {
      setState(() => _saveError = 'An Area is required for this role.');
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final name = _nameCtrl.text.trim();
    final description = _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim();

    try {
      if (_isEdit) {
        await _api.updateRole(
          widget.role!.id,
          name: name,
          description: description,
          areaId: _areaFieldApplies ? _areaId : null,
          permissions: _grants,
        );
      } else {
        await _api.createRole(name: name, description: description, areaId: _areaId!, permissions: _grants);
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
    return Scaffold(
      backgroundColor: kAdminPageBg,
      appBar: adminAppBar(_isEdit ? 'Edit Role' : 'Add Role'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _accessDenied
              ? AdminAccessDeniedState(onRefresh: _load)
              : _loadError != null
              ? AdminErrorState(message: _loadError!, onRetry: _load)
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    children: [
                      if (_saveError != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: kDangerSoft, borderRadius: BorderRadius.circular(12)),
                          child: Text(_saveError!, style: const TextStyle(fontSize: 13, color: kDanger)),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (_isSystem) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              const Icon(Icons.lock_outline_rounded, size: 16, color: kAdminPrimary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'This is a protected system role — it always has full access and cannot be edited.',
                                  style: TextStyle(fontSize: 12, color: kAdminPrimary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ] else if (!_canWrite) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              const Icon(Icons.visibility_outlined, size: 16, color: kAdminPrimary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'You have view-only access to Roles & Admin Users.',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kAdminPrimary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      AdminFieldLabel(
                        label: 'Role Name *',
                        child: TextFormField(
                          controller: _nameCtrl,
                          enabled: !_isSystem && _canWrite,
                          decoration: adminInputDecoration('e.g. Inventory Manager'),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                        ),
                      ),
                      const SizedBox(height: 14),
                      AdminFieldLabel(
                        label: 'Description',
                        child: TextFormField(
                          controller: _descCtrl,
                          enabled: !_isSystem && _canWrite,
                          maxLines: 2,
                          decoration: adminInputDecoration('What this role is for…'),
                        ),
                      ),
                      if (_areaFieldApplies) ...[
                        const SizedBox(height: 14),
                        AdminFieldLabel(
                          label: 'Area *',
                          child: AdminAreaField(
                            areas: _areas,
                            loadingAreas: _loadingAreas,
                            selectedId: _areaId,
                            selectedName: _areaName,
                            enabled: _canWrite,
                            emptyLabel: 'Select area',
                            pickerTitle: 'Select Area',
                            onChanged: (area) => setState(() {
                              _areaId = area?.id;
                              _areaName = area?.name;
                            }),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Staff with this role can only see and manage this one area — everywhere '
                          'in the admin panel.',
                          style: AdminText.body.copyWith(color: kMuted, fontSize: 11.5),
                        ),
                      ] else if (!_isSystem) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              const Icon(Icons.public_rounded, size: 16, color: kAdminPrimary),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'This role is global — it applies to every area and cannot be area-locked.',
                                  style: TextStyle(fontSize: 12, color: kAdminPrimary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: AdminSpace.xl),
                      const AdminSectionLabel('Permissions'),
                      const SizedBox(height: AdminSpace.md),
                      for (final entry in _bySection.entries) ...[
                        _PermissionSection(
                          title: entry.key,
                          grants: entry.value,
                          disabled: _isSystem || !_canWrite,
                          onReadChanged: _setRead,
                          onWriteChanged: _setWrite,
                        ),
                        const SizedBox(height: AdminSpace.md),
                      ],
                    ],
                  ),
                ),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: (_isSystem || !_canWrite)
                    ? null
                    : AdminFilledButton(
                        label: _isEdit ? 'Save Changes' : 'Create Role',
                        onPressed: _save,
                        loading: _saving,
                      ),
              ),
            ),
    );
  }
}

/// One grouped card of permission rows for a single section (Catalog/Sales/
/// Administration), with a "select all" toggle in the header for bulk grants.
class _PermissionSection extends StatelessWidget {
  final String title;
  final List<AdminPermissionGrant> grants;
  final bool disabled;
  final void Function(AdminPermissionGrant, bool) onReadChanged;
  final void Function(AdminPermissionGrant, bool) onWriteChanged;

  const _PermissionSection({
    required this.title,
    required this.grants,
    required this.disabled,
    required this.onReadChanged,
    required this.onWriteChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.all(0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Expanded(child: Text(title, style: AdminText.title.copyWith(fontSize: 13.5))),
                Text('Read', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kMuted)),
                const SizedBox(width: 30),
                Text('Write', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kMuted)),
                const SizedBox(width: 6),
              ],
            ),
          ),
          const Divider(height: 1, color: kCardBorder),
          for (var i = 0; i < grants.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: kCardBorder, indent: 16, endIndent: 16),
            _PermissionRow(
              grant: grants[i],
              disabled: disabled,
              onReadChanged: (v) => onReadChanged(grants[i], v),
              onWriteChanged: (v) => onWriteChanged(grants[i], v),
            ),
          ],
        ],
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  final AdminPermissionGrant grant;
  final bool disabled;
  final ValueChanged<bool> onReadChanged;
  final ValueChanged<bool> onWriteChanged;

  const _PermissionRow({
    required this.grant,
    required this.disabled,
    required this.onReadChanged,
    required this.onWriteChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(grant.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kInk)),
          ),
          Transform.scale(
            scale: 0.85,
            child: Switch.adaptive(
              value: grant.canRead,
              activeThumbColor: kAdminPrimary,
              onChanged: disabled ? null : onReadChanged,
            ),
          ),
          const SizedBox(width: 6),
          Transform.scale(
            scale: 0.85,
            child: Switch.adaptive(
              value: grant.canWrite,
              activeThumbColor: kAdminSecondary,
              onChanged: disabled ? null : onWriteChanged,
            ),
          ),
        ],
      ),
    );
  }
}
