import 'package:flutter/material.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kPageBg, kInk, kCardBorder, kEyebrow, kMuted, kPillBg;
import '../models/vendor_models.dart';

class VendorTransactionsScreen extends StatelessWidget {
  const VendorTransactionsScreen({super.key});

  double get _totalSettled => kVendorTransactions
      .where((t) => t.type == VendorTransactionType.credit && t.status == VendorTransactionStatus.settled)
      .fold(0, (s, t) => s + t.amount);

  double get _totalPending => kVendorTransactions
      .where((t) => t.type == VendorTransactionType.credit && t.status == VendorTransactionStatus.pending)
      .fold(0, (s, t) => s + t.amount);

  double get _totalDebit => kVendorTransactions
      .where((t) => t.type == VendorTransactionType.debit)
      .fold(0, (s, t) => s + t.amount);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: kInk),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Transactions',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: kInk),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          _buildSummaryCard(),
          const SizedBox(height: 20),
          const Text(
            'Transaction History',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: kInk),
          ),
          const SizedBox(height: 12),
          ...kVendorTransactions.map((t) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TransactionCard(transaction: t),
          )),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF059669), Color(0xFF10B981)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: kEmerald.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total Earnings',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formatInr(_totalSettled),
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _SummaryMini(
                  label: 'Pending Settlement',
                  value: formatInr(_totalPending),
                  icon: Icons.hourglass_empty_rounded,
                  color: Colors.amber,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryMini(
                  label: 'Total Refunds',
                  value: formatInr(_totalDebit),
                  icon: Icons.arrow_downward_rounded,
                  color: const Color(0xFFFF7A5C),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryMini extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _SummaryMini({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
                Text(label, style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.8), fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TransactionCard extends StatelessWidget {
  final VendorTransaction transaction;
  const _TransactionCard({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final isCredit = transaction.type == VendorTransactionType.credit;
    final isSettled = transaction.status == VendorTransactionStatus.settled;
    final amountColor = isCredit ? kEmerald : const Color(0xFFE85C4B);
    final statusColor = isSettled ? kEmerald : const Color(0xFFF59E0B);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kCardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: amountColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(
              isCredit ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              color: amountColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      transaction.orderId,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kInk),
                    ),
                    const Spacer(),
                    Text(
                      '${isCredit ? '+' : '-'}${formatInr(transaction.amount)}',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: amountColor),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      _formatDate(transaction.date),
                      style: const TextStyle(fontSize: 11, color: kMuted, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        isSettled ? 'Settled' : 'Pending',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: statusColor),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: kPillBg,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        transaction.paymentMethod,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kMuted),
                      ),
                    ),
                  ],
                ),
                if (transaction.note != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    transaction.note!,
                    style: const TextStyle(fontSize: 11, color: kEyebrow, fontStyle: FontStyle.italic),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }
}
