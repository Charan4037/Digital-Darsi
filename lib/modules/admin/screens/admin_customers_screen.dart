import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';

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
  String _search = '';
  String _filter = 'All';
  Timer? _debounce;

  static const _filterValues = {'Active': 'active', 'Inactive': 'inactive'};

  @override
  void initState() {
    super.initState();
    _load();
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
      }
    });
    try {
      final page = append ? _meta.currentPage + 1 : 1;
      final result = await _api.getCustomers(
        page: page,
        search: _search.isEmpty ? null : _search,
        status: _filterValues[_filter],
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
        backgroundColor: const Color(0xFFE85C4B),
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
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Customers', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: Text('${_meta.total} total', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kAdminPrimary))),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: [
                Container(
                  height: 44,
                  decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: kCardBorder)),
                  child: TextField(
                    onChanged: _onSearchChanged,
                    style: const TextStyle(fontSize: 14, color: kInk),
                    decoration: const InputDecoration(
                      hintText: 'Search customers…',
                      hintStyle: TextStyle(fontSize: 13, color: kEyebrow),
                      prefixIcon: Icon(Icons.search_rounded, color: kEyebrow, size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: ['All', 'Active', 'Inactive'].map((f) {
                    final selected = _filter == f;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _filter = f);
                          _load();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: selected ? kAdminPrimary : kPillBg,
                            borderRadius: BorderRadius.circular(20),
                            border: selected ? null : Border.all(color: kCardBorder),
                          ),
                          child: Text(f, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : kMuted)),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
                : _error != null
                    ? _ErrorState(message: _error!, onRetry: _load)
                    : _customers.isEmpty
                        ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.people_rounded, size: 56, color: kEyebrow.withValues(alpha: 0.4)),
                            const SizedBox(height: 12),
                            const Text('No customers found', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kMuted)),
                          ]))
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
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                itemCount: _customers.length + (_loadingMore ? 1 : 0),
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (ctx, i) {
                                  if (i >= _customers.length) {
                                    return const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 16),
                                      child: Center(child: CircularProgressIndicator(color: kAdminPrimary)),
                                    );
                                  }
                                  final c = _customers[i];
                                  return Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kCardBorder)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 46,
                                              height: 46,
                                              decoration: BoxDecoration(
                                                color: kAdminPrimary.withValues(alpha: 0.1),
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              alignment: Alignment.center,
                                              child: Text(
                                                c.name.isNotEmpty ? c.name[0].toUpperCase() : '?',
                                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kAdminPrimary),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(c.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk)),
                                                  const SizedBox(height: 2),
                                                  Text(c.email, style: const TextStyle(fontSize: 11, color: kMuted), overflow: TextOverflow.ellipsis),
                                                ],
                                              ),
                                            ),
                                            Column(
                                              children: [
                                                Text(c.active ? 'Active' : 'Suspended', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c.active ? const Color(0xFF10B981) : const Color(0xFFE85C4B))),
                                                Switch.adaptive(value: c.active, activeThumbColor: kAdminPrimary, onChanged: (_) => _toggleActive(c)),
                                              ],
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            const Icon(Icons.location_on_rounded, size: 12, color: kEyebrow),
                                            const SizedBox(width: 3),
                                            Text(c.city, style: const TextStyle(fontSize: 12, color: kMuted)),
                                            const SizedBox(width: 16),
                                            const Icon(Icons.phone_rounded, size: 12, color: kEyebrow),
                                            const SizedBox(width: 3),
                                            Text(c.phone, style: const TextStyle(fontSize: 12, color: kMuted)),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            _Pill(icon: Icons.receipt_long_outlined, label: '${c.orders} orders'),
                                            const SizedBox(width: 8),
                                            _Pill(icon: Icons.account_balance_wallet_outlined, label: '${_fmt(c.totalSpent)} spent'),
                                            const SizedBox(width: 8),
                                            _Pill(icon: Icons.calendar_today_outlined, label: 'Since ${c.joinedAt.year}'),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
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

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Pill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: kEyebrow),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted)),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFE85C4B)),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: kMuted)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(backgroundColor: kAdminPrimary, foregroundColor: Colors.white),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
