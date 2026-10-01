import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kMuted;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import 'admin_order_detail_screen.dart';

class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen>
    with SingleTickerProviderStateMixin {
  final _api = AdminApiService();
  late TabController _tabController;
  List<AdminOrder> _orders = [];
  AdminPageMeta _meta = AdminPageMeta.empty;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _accessDenied = false;
  String _search = '';
  Timer? _debounce;

  static const _tabs = ['All', 'Pending', 'Processing', 'Shipped', 'Completed', 'Cancelled'];
  static const _statusValues = {
    'Pending': 'pending',
    'Processing': 'processing',
    'Shipped': 'shipped',
    'Completed': 'completed',
    'Cancelled': 'cancelled',
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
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
      final tab = _tabs[_tabController.index];
      final page = append ? _meta.currentPage + 1 : 1;
      final result = await _api.getOrders(
        page: page,
        search: _search.isEmpty ? null : _search,
        status: _statusValues[tab],
        areaIds: AdminAreaScope.selectedAreaIds,
      );
      if (!mounted) return;
      setState(() {
        _orders = append ? [..._orders, ...result.items] : result.items;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        'All Orders',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AdminSpace.lg),
            child: Center(
              child: Text('${_meta.total} total', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kAdminPrimary)),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(100),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(AdminSpace.lg, 0, AdminSpace.lg, AdminSpace.sm),
                child: AdminSearchField(hint: 'Search order, customer, vendor…', onChanged: _onSearchChanged),
              ),
              TabBar(
                controller: _tabController,
                isScrollable: true,
                labelColor: kAdminPrimary,
                unselectedLabelColor: kEyebrow,
                labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                indicatorColor: kAdminPrimary,
                indicatorWeight: 3,
                tabs: _tabs.map((t) => Tab(text: t)).toList(),
              ),
            ],
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _accessDenied
              ? AdminAccessDeniedState(onRefresh: _load)
              : _error != null
              ? AdminErrorState(message: _error!, onRetry: _load)
              : _orders.isEmpty
                  ? AdminEmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: _search.isNotEmpty
                          ? 'No orders found'
                          : 'No ${_tabs[_tabController.index] == 'All' ? '' : '${_tabs[_tabController.index].toLowerCase()} '}orders',
                    )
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
                          itemCount: _orders.length + (_loadingMore ? 1 : 0),
                          separatorBuilder: (_, __) => const SizedBox(height: AdminSpace.sm),
                          itemBuilder: (ctx, i) {
                            if (i >= _orders.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Center(child: CircularProgressIndicator(color: kAdminPrimary)),
                              );
                            }
                            final o = _orders[i];
                            return _OrderCard(
                              order: o,
                              onTap: () async {
                                final updated = await Navigator.of(context, rootNavigator: true).push<AdminOrder>(
                                  MaterialPageRoute(builder: (_) => AdminOrderDetailScreen(orderId: o.id)),
                                );
                                // Patch this row's status in place (same list
                                // index/object) rather than re-fetching the
                                // whole page, so it doesn't jump position or
                                // fall out of the current status-tab filter.
                                if (updated != null && mounted) {
                                  setState(() => o.status = updated.status);
                                }
                              },
                            );
                          },
                        ),
                      ),
                    ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final AdminOrder order;
  final VoidCallback onTap;
  const _OrderCard({required this.order, required this.onTap});

  String _fmtPlacedAt(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    final hour12 = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
    final hh = hour12.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return 'Placed at $hh:$mm $period on $day/$m/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(order.incrementId, style: AdminText.title),
              const SizedBox(width: 8),
              StatusPill(label: order.status.label, color: order.status.color, dense: true),
              const Spacer(),
              Text(formatInr(order.grandTotal), style: AdminText.price),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${order.customerName} · ${order.vendorName}',
            style: AdminText.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '${order.itemsCount} items · ${order.paymentMethod}',
            style: AdminText.caption.copyWith(color: kMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            _fmtPlacedAt(order.placedAt),
            style: AdminText.caption.copyWith(color: kMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                order.areaName != null ? Icons.location_on_rounded : Icons.location_off_rounded,
                size: 12,
                color: order.areaName != null ? kAdminPrimary : kMuted,
              ),
              const SizedBox(width: 3),
              Text(
                // No area = the ordering customer never completed area
                // selection at all — this is why such an order never shows
                // up under a Darsi/Podili admin filter, only under "All".
                order.areaName ?? 'No area set',
                style: AdminText.caption.copyWith(
                  color: order.areaName != null ? kAdminPrimary : kMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
