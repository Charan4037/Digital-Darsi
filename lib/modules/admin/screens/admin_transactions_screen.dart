import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';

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
  bool _accessDenied = false;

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
        _accessDenied = false;
      }
    });
    try {
      final page = append ? _meta.currentPage + 1 : 1;
      final result = await _api.getTransactions(page: page, areaIds: AdminAreaScope.selectedAreaIds);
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
        _accessDenied = e is AdminAccessDeniedException;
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
      appBar: adminAppBar('Transactions'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _accessDenied
              ? AdminAccessDeniedState(onRefresh: _load)
              : _error != null
              ? AdminErrorState(message: _error!, onRetry: _load)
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
                      padding: const EdgeInsets.all(AdminSpace.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(child: _StatTile(icon: Icons.check_circle_rounded, label: 'Settled', value: _fmt(_summary.totalSettled), color: kSuccess)),
                              const SizedBox(width: AdminSpace.sm),
                              Expanded(child: _StatTile(icon: Icons.schedule_rounded, label: 'Pending', value: _fmt(_summary.totalPending), color: kWarning)),
                              const SizedBox(width: AdminSpace.sm),
                              Expanded(child: _StatTile(icon: Icons.reply_rounded, label: 'Refunded', value: _fmt(_summary.totalRefunded), color: kDanger)),
                            ],
                          ),
                          const SizedBox(height: AdminSpace.xl),
                          const AdminSectionLabel('All Transactions'),
                          const SizedBox(height: AdminSpace.md),
                          if (_transactions.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: AdminEmptyState(icon: Icons.account_balance_wallet_outlined, title: 'No transactions yet'),
                            ),
                          ..._transactions.map((t) => Padding(
                                padding: const EdgeInsets.only(bottom: AdminSpace.sm),
                                child: _TransactionRow(transaction: t),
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

/// Compact stat tile for the summary row — mirrors the dashboard's
/// `_StatCard` visual weight (icon chip + statValue + caption).
class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatTile({required this.icon, required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(9)),
            alignment: Alignment.center,
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(height: 10),
          Text(value, style: AdminText.statValue, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(label, style: AdminText.caption),
        ],
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  final AdminTransaction transaction;
  const _TransactionRow({required this.transaction});

  Color get _statusColor {
    switch (transaction.status) {
      case 'Settled':
        return kSuccess;
      case 'Pending':
        return kWarning;
      case 'Refunded':
        return kDanger;
      default:
        return kEyebrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    return AdminCard(
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: kAdminPrimarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.receipt_long_rounded,
              color: kAdminPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: AdminSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.orderId, style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('${t.vendorName} · ${t.paymentMethod}', style: AdminText.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(label: t.status, color: _statusColor, dense: true),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          t.areaName != null ? Icons.location_on_rounded : Icons.location_off_rounded,
                          size: 12,
                          color: t.areaName != null ? kAdminPrimary : kEyebrow,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          // No area = the ordering customer never completed
                          // area selection at all.
                          t.areaName ?? 'No area set',
                          style: AdminText.caption.copyWith(
                            color: t.areaName != null ? kAdminPrimary : kEyebrow,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AdminSpace.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatInr(t.amount),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk),
              ),
              const SizedBox(height: 3),
              Text('${t.date.day}/${t.date.month}/${t.date.year}', style: AdminText.caption),
            ],
          ),
        ],
      ),
    );
  }
}
