import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';

class AdminTransactionsScreen extends StatelessWidget {
  const AdminTransactionsScreen({super.key});

  String _fmt(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}K';
    return '₹${v.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final transactions = kAdminTransactions;
    final totalSettled = transactions.where((t) => t.isCredit && t.status == 'Settled').fold(0.0, (s, t) => s + t.amount);
    final totalPending = transactions.where((t) => t.isCredit && t.status == 'Pending').fold(0.0, (s, t) => s + t.amount);
    final totalRefunded = transactions.where((t) => !t.isCredit).fold(0.0, (s, t) => s + t.amount);

    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Transactions', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          // Summary cards
          Row(
            children: [
              Expanded(child: _SummaryCard(label: 'Settled', value: _fmt(totalSettled), color: const Color(0xFF10B981), icon: Icons.check_circle_rounded)),
              const SizedBox(width: 10),
              Expanded(child: _SummaryCard(label: 'Pending', value: _fmt(totalPending), color: const Color(0xFFF59E0B), icon: Icons.schedule_rounded)),
            ],
          ),
          const SizedBox(height: 10),
          _SummaryCard(label: 'Total Refunds', value: _fmt(totalRefunded), color: const Color(0xFFE85C4B), icon: Icons.reply_rounded, wide: true),
          const SizedBox(height: 20),
          const Text('All Transactions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk)),
          const SizedBox(height: 12),
          ...transactions.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kCardBorder)),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: t.isCredit ? const Color(0xFF10B981).withValues(alpha: 0.1) : const Color(0xFFE85C4B).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          t.isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                          color: t.isCredit ? const Color(0xFF10B981) : const Color(0xFFE85C4B),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.orderId, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
                            const SizedBox(height: 2),
                            Text(t.vendorName, style: const TextStyle(fontSize: 11, color: kMuted)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                _StatusChip(status: t.status),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                  decoration: BoxDecoration(color: kPillBg, borderRadius: BorderRadius.circular(6)),
                                  child: Text(t.paymentMethod, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kMuted)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${t.isCredit ? '+' : '-'}₹${t.amount.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: t.isCredit ? const Color(0xFF10B981) : const Color(0xFFE85C4B),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${t.date.day}/${t.date.month}/${t.date.year}',
                            style: const TextStyle(fontSize: 11, color: kEyebrow),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final bool wide;
  const _SummaryCard({required this.label, required this.value, required this.color, required this.icon, this.wide = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: wide
          ? Row(
              children: [
                Icon(icon, color: color, size: 28),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
                    Text(label, style: const TextStyle(fontSize: 13, color: kMuted, fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(height: 8),
                Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color)),
                const SizedBox(height: 2),
                Text(label, style: const TextStyle(fontSize: 12, color: kMuted, fontWeight: FontWeight.w600)),
              ],
            ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip({required this.status});

  Color get _color {
    switch (status) {
      case 'Settled':  return const Color(0xFF10B981);
      case 'Pending':  return const Color(0xFFF59E0B);
      case 'Refunded': return const Color(0xFFE85C4B);
      default:         return kEyebrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: _color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
      child: Text(status, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _color)),
    );
  }
}
