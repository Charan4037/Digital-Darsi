import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kInk, kMuted, kEyebrow, kCardBorder;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';

class AdminAdminUsersScreen extends StatefulWidget {
  const AdminAdminUsersScreen({super.key});

  @override
  State<AdminAdminUsersScreen> createState() => _AdminAdminUsersScreenState();
}

class _AdminAdminUsersScreenState extends State<AdminAdminUsersScreen> {
  final _api = AdminApiService();
  List<AdminUser> _users = [];
  List<AdminRole> _roles = [];
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: Promote/Change-role/Revoke affordances stay hidden until
  // the server confirms write access — same convention used across the
  // admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    _api
        .getMyPermissions()
        .then((v) {
          if (mounted)
            setState(() => _canWrite = v['roles_admins']?.canWrite ?? false);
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
      final results = await Future.wait([
        _api.getAdminUsers(areaIds: AdminAreaScope.selectedAreaIds),
        _api.getRoles(areaIds: AdminAreaScope.selectedAreaIds),
      ]);
      if (!mounted) return;
      setState(() {
        _users = results[0] as List<AdminUser>;
        _roles = results[1] as List<AdminRole>;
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

  Future<void> _changeRole(AdminUser user) async {
    final role = await _pickRole(currentRoleId: user.roleId);
    if (role == null || !mounted) return;
    try {
      final msg = await _api.updateAdminRole(user.customerId, role.id);
      if (!mounted) return;
      setState(() {
        user.roleId = role.id;
        user.roleName = role.name;
        user.roleSlug = role.slug;
      });
      _showSnack(msg);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _demote(AdminUser user) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Revoke Admin Access',
      message:
          'Remove admin access for "${user.name}"? They will become a regular customer.',
      confirmLabel: 'Revoke',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final msg = await _api.demoteAdmin(user.customerId);
      if (!mounted) return;
      setState(
        () => _users.removeWhere((u) => u.customerId == user.customerId),
      );
      _showSnack(msg);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<AdminRole?> _pickRole({int? currentRoleId}) {
    return showModalBottomSheet<AdminRole>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _RolePickerSheet(roles: _roles, currentRoleId: currentRoleId),
    );
  }

  Future<void> _promote() async {
    final customer = await showModalBottomSheet<AdminCustomer>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CustomerPickerSheet(),
    );
    if (customer == null || !mounted) return;

    final role = await _pickRole();
    if (role == null || !mounted) return;

    try {
      final msg = await _api.promoteCustomer(customer.id, role.id);
      if (!mounted) return;
      _showSnack(msg);
      _load();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAdminPageBg,
      appBar: adminAppBar('Users'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _accessDenied
          ? AdminAccessDeniedState(onRefresh: _load)
          : _error != null
          ? AdminErrorState(message: _error!, onRetry: _load)
          : RefreshIndicator(
              color: kAdminPrimary,
              onRefresh: _load,
              child: _users.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.only(top: 100),
                      children: const [
                        AdminEmptyState(
                          icon: Icons.people_outline_rounded,
                          title: 'No admin users yet',
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        AdminSpace.lg,
                        AdminSpace.lg,
                        AdminSpace.lg,
                        100,
                      ),
                      itemCount: _users.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: AdminSpace.md),
                      itemBuilder: (ctx, i) => _buildUserRow(_users[i]),
                    ),
            ),
      floatingActionButton: !_canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: _promote,
              backgroundColor: kAdminPrimary,
              foregroundColor: Colors.white,
              elevation: 2,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text(
                'Promote',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
    );
  }

  Widget _buildUserRow(AdminUser user) {
    final isSuperAdmin = user.roleSlug == 'super-admin';
    return AdminCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminInitialsAvatar(name: user.name),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  style: AdminText.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  user.phone,
                  style: AdminText.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: _canWrite ? () => _changeRole(user) : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StatusPill(
                            label: user.roleName,
                            color: isSuperAdmin ? kAdminSecondary : kAdminPrimary,
                            dense: true,
                          ),
                          if (_canWrite) ...[
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.unfold_more_rounded,
                              size: 14,
                              color: kEyebrow,
                            ),
                          ],
                        ],
                      ),
                    ),
                    StatusPill(
                      label: user.areaName ?? 'Global',
                      color: kEyebrow,
                      dense: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_canWrite)
            AdminIconAction(
              icon: Icons.delete_outline_rounded,
              color: kDanger.withValues(alpha: 0.75),
              onTap: () => _demote(user),
            ),
        ],
      ),
    );
  }
}

class _RolePickerSheet extends StatelessWidget {
  final List<AdminRole> roles;
  final int? currentRoleId;
  const _RolePickerSheet({required this.roles, this.currentRoleId});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.3,
      maxChildSize: 0.8,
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
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Select Role',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: roles.length,
                  itemBuilder: (ctx, i) {
                    final role = roles[i];
                    final selected = role.id == currentRoleId;
                    return ListTile(
                      leading: Icon(
                        role.isSystem
                            ? Icons.shield_rounded
                            : Icons.badge_outlined,
                        color: kAdminPrimary,
                      ),
                      title: Text(
                        role.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: kInk,
                        ),
                      ),
                      subtitle: role.description != null
                          ? Text(
                              role.description!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )
                          : null,
                      trailing: selected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: kAdminPrimary,
                            )
                          : null,
                      onTap: () => Navigator.pop(context, role),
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

class _CustomerPickerSheet extends StatefulWidget {
  const _CustomerPickerSheet();

  @override
  State<_CustomerPickerSheet> createState() => _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends State<_CustomerPickerSheet> {
  final _api = AdminApiService();
  static const _pageSize = 50;
  List<AdminCustomer> _results = [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String _query = '';
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _search(String query) async {
    _query = query;
    setState(() {
      _loading = true;
      _page = 1;
      _hasMore = true;
    });
    try {
      final result = await _api.getCustomers(
        search: query.isEmpty ? null : query,
        limit: _pageSize,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() {
        _results = result.items;
        _hasMore = result.meta.currentPage < result.meta.lastPage;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  /// Loads the next page and appends it — without this, a search matching
  /// more than one page's worth of customers silently hides the rest, with
  /// no indication anything was missing (same bug the product picker had).
  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final result = await _api.getCustomers(
        search: _query.isEmpty ? null : _query,
        page: nextPage,
        limit: _pageSize,
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() {
        _results = [..._results, ...result.items];
        _page = nextPage;
        _hasMore = result.meta.currentPage < result.meta.lastPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(v));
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
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Select Customer to Promote',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: AdminSearchField(
                  hint: 'Search by name or email',
                  onChanged: _onChanged,
                ),
              ),
              const SizedBox(height: 8),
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
                          style: const TextStyle(color: kDanger),
                        ),
                      )
                    : _results.isEmpty
                    ? const Center(
                        child: Text(
                          'No customers found',
                          style: TextStyle(color: kMuted),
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
                          itemCount: _results.length + (_hasMore ? 1 : 0),
                          itemBuilder: (ctx, i) {
                            if (i >= _results.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: kAdminPrimary)),
                              );
                            }
                            final c = _results[i];
                            return ListTile(
                              leading: AdminInitialsAvatar(
                                name: c.name,
                                size: 36,
                              ),
                              title: Text(
                                c.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: kInk,
                                ),
                              ),
                              subtitle: Text(
                                c.phone,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => Navigator.pop(context, c),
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
