import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';
import 'admin_vendor_detail_screen.dart';

class AdminVendorsScreen extends StatefulWidget {
  const AdminVendorsScreen({super.key});

  @override
  State<AdminVendorsScreen> createState() => _AdminVendorsScreenState();
}

class _AdminVendorsScreenState extends State<AdminVendorsScreen> {
  late List<AdminVendor> _vendors;
  String _search = '';
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    _vendors = List.from(kAdminVendors);
  }

  List<AdminVendor> get _filtered {
    var list = _vendors;
    if (_search.isNotEmpty) {
      list = list.where((v) =>
          v.name.toLowerCase().contains(_search.toLowerCase()) ||
          v.city.toLowerCase().contains(_search.toLowerCase())).toList();
    }
    if (_filter == 'Active') list = list.where((v) => v.active).toList();
    if (_filter == 'Inactive') list = list.where((v) => !v.active).toList();
    return list;
  }

  void _toggleActive(AdminVendor vendor) {
    setState(() => vendor.active = !vendor.active);
    _showSnack(vendor.active ? '${vendor.name} activated' : '${vendor.name} deactivated');
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final vendors = _filtered;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text('Vendors', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${kAdminStats.activeVendors}/${kAdminStats.totalVendors} Active',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kAdminPrimary),
              ),
            ),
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
                  decoration: BoxDecoration(
                    color: kPillBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kCardBorder),
                  ),
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    style: const TextStyle(fontSize: 14, color: kInk),
                    decoration: const InputDecoration(
                      hintText: 'Search vendors or city…',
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
                          child: Text(
                            f,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: selected ? Colors.white : kMuted),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          Expanded(
            child: vendors.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.storefront_rounded, size: 64, color: kEyebrow.withValues(alpha: 0.4)),
                        const SizedBox(height: 16),
                        const Text('No vendors found', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kMuted)),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    itemCount: vendors.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) => _VendorCard(
                      vendor: vendors[i],
                      onTap: () => Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(builder: (_) => AdminVendorDetailScreen(vendor: vendors[i])),
                      ),
                      onToggle: () => _toggleActive(vendors[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _VendorCard extends StatelessWidget {
  final AdminVendor vendor;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  const _VendorCard({required this.vendor, required this.onTap, required this.onToggle});

  String _fmt(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kCardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: kAdminPrimary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.storefront_rounded, size: 24, color: kAdminPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(vendor.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.location_on_rounded, size: 12, color: kEyebrow),
                          const SizedBox(width: 2),
                          Text(vendor.city, style: const TextStyle(fontSize: 12, color: kEyebrow)),
                          const SizedBox(width: 8),
                          const Icon(Icons.star_rounded, size: 12, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 2),
                          Text('${vendor.rating}', style: const TextStyle(fontSize: 12, color: kEyebrow)),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    Text(
                      vendor.active ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: vendor.active ? const Color(0xFF10B981) : const Color(0xFFE85C4B),
                      ),
                    ),
                    Switch.adaptive(
                      value: vendor.active,
                      activeThumbColor: kAdminPrimary,
                      onChanged: (_) => onToggle(),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _StatPill(icon: Icons.inventory_2_outlined, label: '${vendor.products} products'),
                const SizedBox(width: 8),
                _StatPill(icon: Icons.receipt_long_outlined, label: '${vendor.orders} orders'),
                const SizedBox(width: 8),
                _StatPill(icon: Icons.account_balance_wallet_outlined, label: _fmt(vendor.revenue)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.email_outlined, size: 13, color: kEyebrow),
                const SizedBox(width: 4),
                Expanded(child: Text(vendor.email, style: const TextStyle(fontSize: 11, color: kMuted), overflow: TextOverflow.ellipsis)),
                const Icon(Icons.chevron_right_rounded, color: kEyebrow, size: 18),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _StatPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: kEyebrow),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kMuted)),
        ],
      ),
    );
  }
}
