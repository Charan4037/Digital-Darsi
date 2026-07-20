import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';

class AdminCustomersScreen extends StatefulWidget {
  const AdminCustomersScreen({super.key});

  @override
  State<AdminCustomersScreen> createState() => _AdminCustomersScreenState();
}

class _AdminCustomersScreenState extends State<AdminCustomersScreen> {
  late List<AdminCustomer> _customers;
  String _search = '';
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    _customers = List.from(kAdminCustomers);
  }

  List<AdminCustomer> get _filtered {
    var list = _customers;
    if (_search.isNotEmpty) {
      list = list.where((c) =>
          c.name.toLowerCase().contains(_search.toLowerCase()) ||
          c.email.toLowerCase().contains(_search.toLowerCase()) ||
          c.city.toLowerCase().contains(_search.toLowerCase())).toList();
    }
    if (_filter == 'Active') list = list.where((c) => c.active).toList();
    if (_filter == 'Inactive') list = list.where((c) => !c.active).toList();
    return list;
  }

  void _toggleActive(AdminCustomer customer) {
    setState(() => customer.active = !customer.active);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(customer.active ? '${customer.name} enabled' : '${customer.name} suspended'),
      backgroundColor: kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  String _fmt(double v) {
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final customers = _filtered;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Customers', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: Text('${kAdminStats.totalCustomers} total', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kAdminPrimary))),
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
                    onChanged: (v) => setState(() => _search = v),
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
                        onTap: () => setState(() => _filter = f),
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
            child: customers.isEmpty
                ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.people_rounded, size: 56, color: kEyebrow.withValues(alpha: 0.4)),
                    const SizedBox(height: 12),
                    const Text('No customers found', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kMuted)),
                  ]))
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    itemCount: customers.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) {
                      final c = customers[i];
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
