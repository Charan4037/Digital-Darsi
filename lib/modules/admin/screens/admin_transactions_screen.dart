import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/admin_models.dart';

class AdminTransactionsScreen extends StatefulWidget {
  const AdminTransactionsScreen({super.key});

  @override
  State<AdminTransactionsScreen> createState() => _AdminTransactionsScreenState();
}

class _AdminTransactionsScreenState extends State<AdminTransactionsScreen> {
  final _api = AdminApiService();
  List<AdminTransaction> _transactions = [];
  AdminPageMeta _meta = AdminPageMeta.empty;
  AdminTransactionSummary _summary = AdminTransactionSummary.zero;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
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
      final result = await _api.getTransactions(page: page);
      if (!mounted) return;
      setState(() {
        _transactions = append ? [..._transactions, ...result.items] : result.items;
        _meta = result.meta;
        _summary = result.summary;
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

  String _fmt(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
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
        title: const Text('Transactions', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _error != null
              ? _ErrorState(message: _error!, onRetry: _load)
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
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(child: _SummaryCard(label: 'Settled', value: _fmt(_summary.totalSettled), color: const Color(0xFF10B981), icon: Icons.check_circle_rounded)),
                              const SizedBox(width: 10),
                              Expanded(child: _SummaryCard(label: 'Pending', value: _fmt(_summary.totalPending), color: const Color(0xFFF59E0B), icon: Icons.schedule_rounded)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _SummaryCard(label: 'Total Refunds', value: _fmt(_summary.totalRefunded), color: const Color(0xFFE85C4B), icon: Icons.reply_rounded, wide: true),
                          const SizedBox(height: 20),
                          const Text('All Transactions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kInk)),
                          const SizedBox(height: 12),
                          if (_transactions.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 32),
                              child: Center(
                                child: Column(children: [
                                  Icon(Icons.account_balance_wallet_rounded, size: 56, color: kEyebrow.withValues(alpha: 0.3)),
                                  const SizedBox(height: 12),
                                  const Text('No transactions yet', style: TextStyle(fontSize: 14, color: kMuted)),
                                ]),
                              ),
                            ),
                          ..._transactions.map((t) => Padding(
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
                          if (_loadingMore)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(child: CircularProgressIndicator(color: kAdminPrimary)),
                            ),
                        ],
                      ),
                    ),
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
