import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';

class AdminCustomersScreen extends StatefulWidget {
  const AdminCustomersScreen({super.key});

  @override
  State<AdminCustomersScreen> createState() => _AdminCustomersScreenState();
}

class _AdminCustomersScreenState extends State<AdminCustomersScreen> {
  final _api = AdminApiService();
  List<AdminCustomer> _customers = [];
  AdminPageMeta _meta = AdminPageMeta.empty;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _accessDenied = false;
  String _search = '';
  String _filter = 'All';
  Timer? _debounce;

  // Fail-closed: the suspend/activate toggle stays disabled until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  static const _filterValues = {'Active': 'active', 'Inactive': 'inactive'};

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['customers']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
        _accessDenied = false;
      }
    });
    try {
      final page = append ? _meta.currentPage + 1 : 1;
      final result = await _api.getCustomers(
        page: page,
        search: _search.isEmpty ? null : _search,
        status: _filterValues[_filter],
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() {
        _customers = append ? [..._customers, ...result.items] : result.items;
        _meta = result.meta;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accessDenied = e is AdminAccessDeniedException;
        _error = e.toString();
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _onSearchChanged(String v) {
    _search = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _toggleActive(AdminCustomer customer) async {
    final next = !customer.active;
    try {
      await _api.updateCustomerStatus(customer.id, next);
      if (!mounted) return;
      setState(() => customer.active = next);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(next ? '${customer.name} enabled' : '${customer.name} suspended'),
        backgroundColor: kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: kDanger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  String _fmt(double v) {
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        'Customers',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AdminSpace.lg),
            child: Center(
              child: Text('${_meta.total} total', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kAdminPrimary)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(AdminSpace.lg, 0, AdminSpace.lg, AdminSpace.md),
            child: Column(
              children: [
                AdminSearchField(hint: 'Search customers…', onChanged: _onSearchChanged),
                const SizedBox(height: AdminSpace.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AdminFilterChips(
                    options: const ['All', 'Active', 'Inactive'],
                    selected: _filter,
                    onSelect: (f) {
                      setState(() => _filter = f);
                      _load();
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
                : _accessDenied
                    ? AdminAccessDeniedState(onRefresh: _load)
                    : _error != null
                    ? AdminErrorState(message: _error!, onRetry: _load)
                    : _customers.isEmpty
                        ? const AdminEmptyState(icon: Icons.people_outline_rounded, title: 'No customers found')
                        : RefreshIndicator(
                            color: kAdminPrimary,
                            onRefresh: _load,
                            child: NotificationListener<ScrollNotification>(
                              onNotification: (n) {
                                if (!_loadingMore &&
                                    _meta.hasMore &&
                                    n.metrics.pixels > n.metrics.maxScrollExtent - 200) {
                                  _load(append: true);
                                }
                                return false;
                              },
                              child: ListView.separated(
                                padding: const EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, 100),
                                itemCount: _customers.length + (_loadingMore ? 1 : 0),
                                separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                                itemBuilder: (ctx, i) {
                                  if (i >= _customers.length) {
                                    return const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 16),
                                      child: Center(child: CircularProgressIndicator(color: kAdminPrimary)),
                                    );
                                  }
                                  final c = _customers[i];
                                  return _CustomerCard(customer: c, canWrite: _canWrite, onToggle: () => _toggleActive(c), fmt: _fmt);
                                },
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  final AdminCustomer customer;
  final bool canWrite;
  final VoidCallback onToggle;
  final String Function(double) fmt;
  const _CustomerCard({required this.customer, required this.canWrite, required this.onToggle, required this.fmt});

  @override
  Widget build(BuildContext context) {
    final c = customer;
    return AdminCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(12)),
            alignment: Alignment.center,
            child: Text(
              c.name.isNotEmpty ? c.name[0].toUpperCase() : '?',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kAdminPrimary),
            ),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(c.email, style: AdminText.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  '${c.phone} · ${c.city}',
                  style: AdminText.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      c.areaName != null ? Icons.location_on_rounded : Icons.location_off_rounded,
                      size: 12,
                      color: c.areaName != null ? kAdminPrimary : kEyebrow,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      // No area = never completed area selection at all
                      // (e.g. a pre-existing seed account) — this is why
                      // such a customer never shows up under a Darsi/
                      // Podili filter, only under "All".
                      c.areaName ?? 'No area set',
                      style: AdminText.caption.copyWith(
                        color: c.areaName != null ? kAdminPrimary : kEyebrow,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${c.orders} orders · ${fmt(c.totalSpent)} spent · Since ${c.joinedAt.year}',
                  style: AdminText.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (c.appVersion != null && c.appVersion!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        c.platform == 'ios' ? Icons.apple_rounded : Icons.android_rounded,
                        size: 13,
                        color: kEyebrow,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'App v${c.appVersion}',
                        style: AdminText.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AdminSpace.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusPill(label: c.active ? 'Active' : 'Suspended', color: c.active ? kSuccess : kDanger, dense: true),
              Transform.scale(
                scale: 0.78,
                child: Switch.adaptive(
                  value: c.active,
                  activeThumbColor: kAdminPrimary,
                  onChanged: canWrite ? (_) => onToggle() : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
