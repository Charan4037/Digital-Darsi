import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk, kCardBorder;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';

/// Lets an admin review customer refund requests (submitted from the app's
/// "Request Refund" flow — see `ShopRefundController`/`AccountService` on the
/// API side) and mark each one Approved or Rejected. Approving always asks
/// whether the payment has already been sent to the customer — "yes" marks
/// it paid out and closes the order; "not yet" leaves it "approved" awaiting
/// a later "Mark as Paid" once the money actually goes out. There is no live
/// payment-gateway call anywhere in this flow — it only records what the
/// admin confirms happened outside the app (bank transfer/UPI).
class AdminRefundsScreen extends StatefulWidget {
  const AdminRefundsScreen({super.key});

  @override
  State<AdminRefundsScreen> createState() => _AdminRefundsScreenState();
}

class _AdminRefundsScreenState extends State<AdminRefundsScreen> {
  final _api = AdminApiService();
  List<AdminRefund> _refunds = [];
  AdminPageMeta _meta = AdminPageMeta.empty;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _accessDenied = false;
  String _filter = 'Pending';
  int? _processingId;

  // Fail-closed: Approve/Reject stay hidden until the server confirms write
  // access — same convention used across the admin module.
  bool _canWrite = false;

  static const _filters = ['Pending', 'Approved', 'Refunded', 'Rejected', 'All'];

  String? get _stateParam => switch (_filter) {
        'Pending' => 'pending',
        'Approved' => 'approved',
        'Refunded' => 'refunded',
        'Rejected' => 'rejected',
        _ => null,
      };

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['orders']?.canWrite ?? false);
    }).catchError((_) {});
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
      final result = await _api.getRefunds(state: _stateParam, page: page);
      if (!mounted) return;
      setState(() {
        _refunds = append ? [..._refunds, ...result.items] : result.items;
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

  void _onFilterChanged(String filter) {
    setState(() => _filter = filter);
    _load();
  }

  void _showSnack(String message, {bool danger = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: danger ? kDanger : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  Future<void> _approve(AdminRefund refund) async {
    final paymentCompleted = await _showPaymentConfirmDialog(refund);
    if (paymentCompleted == null || !mounted) return;

    setState(() => _processingId = refund.id);
    try {
      final updated = await _api.approveRefund(refund.id, paymentCompleted: paymentCompleted);
      if (!mounted) return;
      setState(() {
        _applyUpdate(updated);
        _processingId = null;
      });
      _showSnack(paymentCompleted
          ? 'Refund approved and marked as paid.'
          : 'Refund approved — payment still pending.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _processingId = null);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), danger: true);
    }
  }

  Future<void> _markPaid(AdminRefund refund) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Mark as Paid',
      message:
          'Confirm that the ₹${refund.grandTotal.toStringAsFixed(0)} refund for order ${refund.orderIncrementId ?? '#${refund.orderId}'} has now been sent to the customer? This closes the order.',
      confirmLabel: 'Mark as Paid',
    );
    if (!confirmed || !mounted) return;

    setState(() => _processingId = refund.id);
    try {
      final updated = await _api.markRefundPaid(refund.id);
      if (!mounted) return;
      setState(() {
        _applyUpdate(updated);
        _processingId = null;
      });
      _showSnack('Refund marked as paid.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _processingId = null);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), danger: true);
    }
  }

  /// Returns `true` if the admin confirms payment was already sent,
  /// `false` for "approve only, payment pending", or `null` if cancelled.
  Future<bool?> _showPaymentConfirmDialog(AdminRefund refund) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(color: kAdminPrimarySoft, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Icon(Icons.help_outline_rounded, color: kAdminPrimary, size: 22),
              ),
              const SizedBox(height: 16),
              const Text('Approve Refund', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.2)),
              const SizedBox(height: 8),
              Text(
                'Has the ₹${refund.grandTotal.toStringAsFixed(0)} refund for order ${refund.orderIncrementId ?? '#${refund.orderId}'} already been sent to the customer?',
                style: AdminText.body.copyWith(color: kEyebrow),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kSuccess,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  child: const Text('Yes, Payment Sent', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kWarning,
                    side: const BorderSide(color: kWarning),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  child: const Text('Not Yet — Approve Only', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: kEyebrow)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _reject(AdminRefund refund) async {
    final reason = await _showRejectDialog();
    if (reason == null || !mounted) return; // null = dialog cancelled

    setState(() => _processingId = refund.id);
    try {
      final updated = await _api.rejectRefund(refund.id, reason: reason.isEmpty ? null : reason);
      if (!mounted) return;
      setState(() {
        _applyUpdate(updated);
        _processingId = null;
      });
      _showSnack('Refund rejected.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _processingId = null);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), danger: true);
    }
  }

  /// Swaps the updated refund into the list in place, or drops it when the
  /// active filter no longer matches its new state (e.g. approving a
  /// "Pending"-filtered row should make it disappear from this list).
  void _applyUpdate(AdminRefund updated) {
    final matchesFilter = _stateParam == null || updated.state == _stateParam;
    if (matchesFilter) {
      _refunds = _refunds.map((r) => r.id == updated.id ? updated : r).toList();
    } else {
      _refunds = _refunds.where((r) => r.id != updated.id).toList();
    }
  }

  Future<String?> _showRejectDialog() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(color: kDangerSoft, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Icon(Icons.close_rounded, color: kDanger, size: 22),
              ),
              const SizedBox(height: 16),
              const Text('Reject Refund', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.2)),
              const SizedBox(height: 8),
              Text('Optionally explain why this request is being rejected.', style: AdminText.body.copyWith(color: kEyebrow)),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                maxLines: 3,
                style: AdminText.body,
                decoration: adminInputDecoration('Reason (optional)'),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kEyebrow,
                          side: const BorderSide(color: kCardBorder),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                        child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, controller.text.trim()),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kDanger,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                        child: const Text('Reject', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Refunds'),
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
                          AdminFilterChips(options: _filters, selected: _filter, onSelect: _onFilterChanged),
                          const SizedBox(height: AdminSpace.lg),
                          if (_refunds.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 40),
                              child: AdminEmptyState(
                                icon: Icons.reply_rounded,
                                title: 'No refund requests',
                                message: 'Requests submitted by customers will show up here.',
                              ),
                            ),
                          ..._refunds.map((r) => Padding(
                                padding: const EdgeInsets.only(bottom: AdminSpace.md),
                                child: _RefundCard(
                                  refund: r,
                                  canWrite: _canWrite,
                                  processing: _processingId == r.id,
                                  onApprove: () => _approve(r),
                                  onReject: () => _reject(r),
                                  onMarkPaid: () => _markPaid(r),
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

class _RefundCard extends StatelessWidget {
  final AdminRefund refund;
  final bool canWrite;
  final bool processing;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onMarkPaid;

  const _RefundCard({
    required this.refund,
    required this.canWrite,
    required this.processing,
    required this.onApprove,
    required this.onReject,
    required this.onMarkPaid,
  });

  Color get _stateColor => switch (refund.state) {
        'refunded' => kSuccess,
        'approved' => kWarning,
        'rejected' => kDanger,
        _ => kWarning,
      };

  String get _stateLabel => switch (refund.state) {
        'refunded' => 'Refunded',
        'approved' => 'Approved — Payment Pending',
        'rejected' => 'Rejected',
        _ => 'Pending',
      };

  @override
  Widget build(BuildContext context) {
    final r = refund;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(r.orderIncrementId ?? 'Order #${r.orderId}', style: AdminText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              StatusPill(label: _stateLabel, color: _stateColor, dense: true),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [r.customerName, r.customerEmail].where((s) => s != null && s.isNotEmpty).join(' · '),
            style: AdminText.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: kCardBorder),
          const SizedBox(height: 10),
          ...r.items.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(child: Text('${item.name}  ×${item.qty}', style: AdminText.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Text('₹${item.total.toStringAsFixed(0)}', style: AdminText.body.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
              )),
          if (r.reason != null && r.reason!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Reason: ${r.reason}', style: AdminText.subtitle),
          ],
          if (r.state == 'rejected' && r.rejectionReason != null && r.rejectionReason!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Rejection note: ${r.rejectionReason}', style: AdminText.subtitle.copyWith(color: kDanger)),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Refund total', style: AdminText.caption),
              Text('₹${r.grandTotal.toStringAsFixed(0)}', style: AdminText.price),
            ],
          ),
          if (r.isPending && canWrite) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      onPressed: processing ? null : onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kDanger,
                        side: const BorderSide(color: kDanger),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Reject', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: ElevatedButton(
                      onPressed: processing ? null : onApprove,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kAdminPrimary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: kAdminPrimary.withValues(alpha: 0.5),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: processing
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                          : const Text('Approve', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (r.isApprovedAwaitingPayment && canWrite) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton(
                onPressed: processing ? null : onMarkPaid,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kSuccess,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: kSuccess.withValues(alpha: 0.5),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: processing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : const Text('Mark as Paid', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
