import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kInk, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import 'admin_role_form_screen.dart';
import 'admin_admin_users_screen.dart';

class AdminRolesScreen extends StatefulWidget {
  const AdminRolesScreen({super.key});

  @override
  State<AdminRolesScreen> createState() => _AdminRolesScreenState();
}

class _AdminRolesScreenState extends State<AdminRolesScreen> {
  final _api = AdminApiService();
  List<AdminRole> _roles = [];
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: Add/Delete affordances stay hidden until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['roles_admins']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final roles = await _api.getRoles(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _roles = roles;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accessDenied = e is AdminAccessDeniedException;
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _openAddEdit({AdminRole? role}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(builder: (_) => AdminRoleFormScreen(role: role)),
    );
    if (result == true && mounted) _load();
  }

  void _deleteRole(AdminRole role) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Delete Role',
      message: 'Delete "${role.name}"? This cannot be undone.',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    try {
      final msg = await _api.deleteRole(role.id);
      if (!mounted) return;
      _showSnack(msg);
      _load();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAdminPageBg,
      appBar: adminAppBar(
        'Roles & Access',
        actions: [
          IconButton(
            icon: const Icon(Icons.people_outline_rounded, color: kInk),
            tooltip: 'Admin Users',
            onPressed: () async {
              // Promoting/demoting/reassigning a user there changes each
              // role's adminUserCount here — reload on return instead of
              // leaving the list stale until a manual pull-to-refresh.
              await Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute(builder: (_) => const AdminAdminUsersScreen()),
              );
              if (mounted) _load();
            },
          ),
          const SizedBox(width: 4),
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
                  child: _roles.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.only(top: 100),
                          children: const [
                            AdminEmptyState(icon: Icons.admin_panel_settings_outlined, title: 'No roles yet'),
                          ],
                        )
                      : ListView.separated(
                          // 100 alone assumes no system nav inset — on
                          // gesture-nav devices that inset stacks on top of
                          // the FAB's own height, leaving the last card
                          // partly hidden behind it.
                          padding: EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, 100 + MediaQuery.of(context).padding.bottom),
                          itemCount: _roles.length,
                          separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.md),
                          itemBuilder: (ctx, i) => _buildRoleRow(_roles[i]),
                        ),
                ),
      floatingActionButton: !_canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddEdit(),
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              elevation: 2,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Role', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
    );
  }

  Widget _buildRoleRow(AdminRole role) {
    return AdminCard(
      onTap: () => _openAddEdit(role: role),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(14)),
                alignment: Alignment.center,
                child: Icon(
                  role.isSystem ? Icons.shield_rounded : Icons.badge_outlined,
                  size: 20,
                  color: kAdminPrimary,
                ),
              ),
              const SizedBox(width: AdminSpace.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(role.name, style: AdminText.title.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        if (role.isSystem) ...[
                          const SizedBox(width: 6),
                          StatusPill(label: 'System', color: kAdminSecondary, dense: true),
                        ],
                      ],
                    ),
                    if (role.description != null && role.description!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(role.description!, style: AdminText.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFEDE7E5)),
          const SizedBox(height: 10),
          Row(
            children: [
              _CountChip(icon: Icons.people_alt_outlined, label: '${role.adminUserCount} user${role.adminUserCount == 1 ? '' : 's'}'),
              const SizedBox(width: 8),
              _CountChip(
                icon: role.areaName != null ? Icons.location_on_rounded : Icons.public_rounded,
                label: role.areaName ?? 'Global',
              ),
              const Spacer(),
              if (!role.isSystem && _canWrite)
                AdminIconAction(icon: Icons.delete_outline_rounded, color: kDanger.withValues(alpha: 0.75), onTap: () => _deleteRole(role)),
              AdminIconAction(icon: Icons.chevron_right_rounded, color: kEyebrow, onTap: () => _openAddEdit(role: role)),
            ],
          ),
        ],
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _CountChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: kAdminPrimary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: kAdminPrimary),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kAdminPrimary)),
        ],
      ),
    );
  }
}
