import 'package:flutter/material.dart';
import 'dart:io' show File, Directory;
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/media_scanner.dart';
import '../../home/screens/home_screen.dart'
    show kPageBg, kInk, kCardBorder, kEyebrow, kPillBg, kMuted;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';

class AdminOrderDetailScreen extends StatefulWidget {
  final int orderId;
  const AdminOrderDetailScreen({super.key, required this.orderId});

  @override
  State<AdminOrderDetailScreen> createState() => _AdminOrderDetailScreenState();
}

class _AdminOrderDetailScreenState extends State<AdminOrderDetailScreen> {
  final _api = AdminApiService();
  AdminOrder? _order;
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;
  bool _updating = false;
  bool _downloadingInvoice = false;
  bool _canceling = false;
  bool _refunding = false;
  bool _cancelingItems = false;
  bool _refundActionInProgress = false;

  // Set whenever a mutation here (cancel, status change, item cancel)
  // changes what the caller's "Recent Orders" row shows, so the back
  // navigation can hand the updated order back instead of leaving the
  // caller's stale cached copy on screen — see the PopScope in build().
  bool _resultDirty = false;

  // The refund tied to this order, if any — fetched separately since
  // OrderDetailDto doesn't carry it. Drives the refund-status card and
  // whether "Issue Refund" makes sense to offer (see [_canRefund]).
  AdminRefund? _refund;

  // _load() and _loadRefund() run in parallel — without this, _order can
  // finish loading (ending _loading) before _refund does, so _canRefund
  // would briefly compute as if no refund exists and flash "Issue Refund"
  // before disappearing once the real refund is found. Gates the whole
  // cancel/refund button row alongside _loading.
  bool _refundLoaded = false;

  // Fail-closed: write-gated buttons stay hidden until the server confirms
  // access — same convention used across the admin module. Split in two
  // since "orders" (status-advance) and "refunds" (cancel/refund actions)
  // are now independent permissions — see RbacSeeder.
  bool _canWriteOrders = false;
  bool _canWriteRefunds = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadRefund();
    _api
        .getMyPermissions()
        .then((v) {
          if (mounted) {
            setState(() {
              _canWriteOrders = v['orders']?.canWrite ?? false;
              _canWriteRefunds = v['refunds']?.canWrite ?? false;
            });
          }
        })
        .catchError((_) {});
  }

  Future<void> _loadRefund() async {
    try {
      final result = await _api.getRefunds(orderId: widget.orderId, limit: 1);
      if (!mounted) return;
      setState(
        () => _refund = result.items.isEmpty ? null : result.items.first,
      );
    } catch (_) {
      // Non-fatal — the order itself already loaded; just skip the refund card.
    } finally {
      if (mounted) setState(() => _refundLoaded = true);
    }
  }

  @override
  void dispose() {
    // SnackBars are shown via the app-wide ScaffoldMessenger, so without
    // this a "Downloaded: ..." toast started here keeps showing on
    // whatever screen the user navigates to next.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final order = await _api.getOrder(widget.orderId);
      if (!mounted) return;
      setState(() {
        _order = order;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accessDenied = e is AdminAccessDeniedException;
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _downloadInvoice() async {
    setState(() => _downloadingInvoice = true);
    try {
      final url =
          '${AdminApiService.baseUrl}/api/admin/orders/${widget.orderId}/invoice';
      final token = await AuthStorage.instance.getAccessToken();

      if (token == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Not authenticated. Please log in again.'),
            backgroundColor: kDanger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 5),
          ),
        );
        return;
      }

      print('[Invoice Download] Fetching from: $url');
      final response = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token'},
      );

      print('[Invoice Download] Response status: ${response.statusCode}');
      print(
        '[Invoice Download] Response size: ${response.bodyBytes.length} bytes',
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        // Saved to the app's own scoped storage — no storage permission
        // needed on any Android version. This intentionally does NOT use
        // MANAGE_EXTERNAL_STORAGE ("All files access"): Play Store almost
        // never approves that permission for a use case this narrow (saving
        // one PDF), and it previously blocked Play Store submission.
        final saveDir = await getApplicationDocumentsDirectory();
        final dirPath = saveDir.path;
        print('[Invoice Download] Using app documents dir: $dirPath');

        final fileName = 'invoice_order_${widget.orderId}.pdf';
        final filePath = '$dirPath/$fileName';

        // Ensure directory exists
        final dir = Directory(dirPath);
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }

        final file = File(filePath);
        print('[Invoice Download] Saving to: $filePath');
        await file.writeAsBytes(response.bodyBytes);
        print(
          '[Invoice Download] File saved successfully, size: ${file.lengthSync()} bytes',
        );

        // System notification carries the tap-to-open action (see
        // PushNotificationService) — it always opens the app-private copy
        // above, which is guaranteed to exist regardless of Android version.
        PushNotificationService.instance.showFileDownloadedNotification(
          title: 'Invoice downloaded',
          body: fileName,
          filePath: filePath,
        );

        // Also write a copy into the real public Downloads folder via
        // MediaStore — needs no storage permission on Android 10+ (unlike
        // MANAGE_EXTERNAL_STORAGE, which is what this replaced), and makes
        // the file show up in the system Downloads app / Files app like
        // users expect. Returns null on Android 9 and below (no MediaStore
        // Downloads collection there), in which case we fall back to the
        // share sheet so the user can still save it wherever they like.
        final downloadsUri = await MediaScanner.saveToDownloads(
          fileName: fileName,
          bytes: response.bodyBytes,
        );

        if (downloadsUri != null) {
          Fluttertoast.showToast(
            msg: '✓ Saved to Downloads: $fileName',
            toastLength: Toast.LENGTH_LONG,
            gravity: ToastGravity.BOTTOM,
            backgroundColor: kAdminPrimary,
            textColor: Colors.white,
            fontSize: 14.0,
          );
        } else {
          Fluttertoast.showToast(
            msg: '✓ Downloaded: $fileName',
            toastLength: Toast.LENGTH_LONG,
            gravity: ToastGravity.BOTTOM,
            backgroundColor: kAdminPrimary,
            textColor: Colors.white,
            fontSize: 14.0,
          );
          Share.shareXFiles([XFile(filePath)], text: 'Invoice — $fileName');
        }
      } else {
        String errorMessage = 'Unknown error';
        try {
          final errorJson = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage =
              errorJson['message'] ?? errorJson['error'] ?? response.body;
        } catch (e) {
          errorMessage = response.body.isNotEmpty
              ? response.body
              : 'Unknown error';
        }
        print('[Invoice Download] Error: $errorMessage');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('⚠ Failed: $errorMessage'),
            backgroundColor: kDanger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e, st) {
      print('[Invoice Download] Exception: $e');
      print('[Invoice Download] Stack trace: $st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: kDanger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingInvoice = false);
    }
  }

  Future<void> _updateStatus(AdminOrderStatus newStatus) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Update Status',
      message: 'Change order status to "${newStatus.label}"?',
      confirmLabel: 'Update',
    );
    if (!confirmed || !mounted) return;

    setState(() => _updating = true);
    try {
      await _api.updateOrderStatus(widget.orderId, newStatus.apiValue);
      if (!mounted) return;
      setState(() {
        _order!.status = newStatus;
        _updating = false;
        _resultDirty = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Status updated to ${newStatus.label}'),
          backgroundColor: kAdminPrimary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _updating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  /// Mirrors the backend's AdminCancelOrderAsync — only pending/processing
  /// orders can be admin-canceled (not yet shipped).
  bool get _isCancelable {
    final s = _order?.status;
    return s == AdminOrderStatus.pending || s == AdminOrderStatus.processing;
  }

  /// Admins can issue a refund for a paid (non-COD) order at any time before
  /// it's closed. A COD order hasn't collected any money until it's
  /// delivered, so the button only appears once it's completed.
  bool get _canRefund {
    final order = _order;
    if (order == null || order.status == AdminOrderStatus.closed) return false;
    // A refund already exists for this order (pending/approved/refunded) —
    // the refund-status card below is where to act on it; offering a
    // second "Issue Refund" here would just 409 against the one-refund-
    // per-order rule. A previously rejected refund doesn't block a fresh one.
    if (_refund != null && _refund!.state != 'rejected') return false;
    // Once delivered, the window (admin-configurable, default 7 days) caps
    // how long "Issue Refund" stays offered — matches the same cutoff shown
    // to the customer. This is UI-only, not a hard backend block, so an
    // admin can still act via other means for a genuine exception.
    if (order.status == AdminOrderStatus.completed && order.isPastRefundWindow) return false;
    // Cash-on-delivery collects no money until the order is delivered, so
    // there's nothing to refund before then. Online payments were already
    // charged at checkout, so they're refundable any time before closed.
    if (order.isCod) return order.status == AdminOrderStatus.completed;
    return true;
  }

  Future<void> _cancelOrder() async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Cancel Order',
      message:
          'Cancel order ${_order?.incrementId ?? ''}? Stock will be restored. This does not refund the customer — use "Issue Refund" separately if the order was paid for online.',
      confirmLabel: 'Cancel Order',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _canceling = true);
    try {
      final message = await _api.cancelOrder(widget.orderId);
      if (!mounted) return;
      setState(() {
        _order!.status = AdminOrderStatus.cancelled;
        _canceling = false;
        _resultDirty = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: kAdminPrimary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _canceling = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  Future<void> _cancelItems() async {
    final order = _order;
    if (order == null) return;
    final cancelable = order.items
        .where((i) => !i.isFullyCanceled && i.id != null)
        .toList();

    final selected = await _showCancelItemsDialog(cancelable);
    if (selected == null || selected.isEmpty || !mounted) return;

    setState(() => _cancelingItems = true);
    try {
      final items = selected
          .map((i) => {'orderItemId': i.id, 'qty': i.remainingQty})
          .toList();
      final message = await _api.cancelOrderItems(widget.orderId, items);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      _resultDirty = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: kAdminPrimary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _cancelingItems = false);
    }
  }

  Future<List<AdminOrderItem>?> _showCancelItemsDialog(
    List<AdminOrderItem> cancelable,
  ) {
    final selected = List.filled(cancelable.length, false);
    return showDialog<List<AdminOrderItem>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    color: kDangerSoft,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.remove_shopping_cart_outlined,
                    color: kDanger,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Cancel Item(s)',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Select which item(s) to cancel. Stock is restored; this does not refund the customer.',
                  style: AdminText.body.copyWith(color: kEyebrow),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: SingleChildScrollView(
                    child: Column(
                      children: List.generate(cancelable.length, (i) {
                        final item = cancelable[i];
                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: selected[i],
                          onChanged: (v) =>
                              setDialogState(() => selected[i] = v!),
                          activeColor: kDanger,
                          title: Text(
                            item.name,
                            style: AdminText.body,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            'Qty: ${item.remainingQty}  •  ${formatInr(item.price * item.remainingQty)}',
                            style: AdminText.caption,
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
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
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: () {
                            final picked = <AdminOrderItem>[
                              for (var i = 0; i < cancelable.length; i++)
                                if (selected[i]) cancelable[i],
                            ];
                            Navigator.pop(ctx, picked);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kDanger,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: const Text(
                            'Cancel Item(s)',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _issueRefund() async {
    final result = await _showRefundReasonDialog();
    if (result == null || !mounted) return;
    final (reason, paymentCompleted) = result;
    if (reason.isEmpty) return;

    setState(() => _refunding = true);
    try {
      final message = await _api.createAdminRefund(
        widget.orderId,
        reason: reason,
        paymentCompleted: paymentCompleted,
      );
      if (!mounted) return;
      await Future.wait([_load(), _loadRefund()]);
      if (!mounted) return;
      setState(() => _refunding = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: kAdminPrimary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _refunding = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  /// Confirms payment for a refund that's "approved" but was awaiting
  /// payment, or approves/rejects one still "pending" review — the same
  /// actions available on the standalone Refunds screen, surfaced here too
  /// so an admin looking at this specific order doesn't have to go hunt for
  /// it under the Refunds tab.
  Future<void> _markRefundPaid() async {
    final refund = _refund;
    if (refund == null) return;
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Mark as Paid',
      message:
          'Confirm that the ${formatInr(refund.grandTotal)} refund for this order has now been sent to the customer? This closes the order.',
      confirmLabel: 'Mark as Paid',
    );
    if (!confirmed || !mounted) return;

    setState(() => _refundActionInProgress = true);
    try {
      await _api.markRefundPaid(refund.id);
      if (!mounted) return;
      await Future.wait([_load(), _loadRefund()]);
      if (!mounted) return;
      setState(() => _refundActionInProgress = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Refund marked as paid.'),
          backgroundColor: kAdminPrimary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _refundActionInProgress = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  Future<void> _approvePendingRefund() async {
    final refund = _refund;
    if (refund == null) return;
    final paymentCompleted = await showRefundPaymentConfirmDialog(
      context,
      amount: refund.grandTotal,
      orderLabel: _order?.incrementId ?? '#${refund.orderId}',
    );
    if (paymentCompleted == null || !mounted) return;

    setState(() => _refundActionInProgress = true);
    try {
      await _api.approveRefund(refund.id, paymentCompleted: paymentCompleted);
      if (!mounted) return;
      await Future.wait([_load(), _loadRefund()]);
      if (!mounted) return;
      setState(() => _refundActionInProgress = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            paymentCompleted
                ? 'Refund approved and marked as paid.'
                : 'Refund approved — payment still pending.',
          ),
          backgroundColor: kAdminPrimary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _refundActionInProgress = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  Future<void> _rejectPendingRefund() async {
    final refund = _refund;
    if (refund == null) return;
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Reject Refund',
      message:
          'Reject the ${formatInr(refund.grandTotal)} refund request for this order?',
      confirmLabel: 'Reject',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _refundActionInProgress = true);
    try {
      await _api.rejectRefund(refund.id);
      if (!mounted) return;
      await _loadRefund();
      if (!mounted) return;
      setState(() => _refundActionInProgress = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Refund rejected.'),
          backgroundColor: kAdminPrimary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _refundActionInProgress = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  Future<(String reason, bool paymentCompleted)?> _showRefundReasonDialog() {
    final controller = TextEditingController();
    var paymentCompleted = false;
    return showDialog<(String, bool)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    color: kDangerSoft,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.reply_rounded,
                    color: kDanger,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Issue Refund',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Creates the refund for this order. Confirm below whether you\'ve already sent the money back to the customer.',
                  style: AdminText.body.copyWith(color: kEyebrow),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  autofocus: true,
                  style: AdminText.body,
                  decoration: adminInputDecoration('Reason for the refund'),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: paymentCompleted,
                  onChanged: (v) => setDialogState(() => paymentCompleted = v!),
                  activeColor: kAdminPrimary,
                  title: Text(
                    'Payment already sent to the customer',
                    style: AdminText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    paymentCompleted
                        ? 'Refund will be marked paid and the order closed immediately.'
                        : 'Refund will be created as "approved" — mark it paid later from the Refunds screen once you\'ve sent the money.',
                    style: AdminText.caption,
                  ),
                ),
                const SizedBox(height: 10),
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
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: () {
                            final reason = controller.text.trim();
                            if (reason.isEmpty) return;
                            Navigator.pop(ctx, (reason, paymentCompleted));
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kDanger,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: const Text(
                            'Refund',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    return PopScope(
      canPop: !_resultDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _resultDirty) Navigator.of(context).pop(_order);
      },
      child: _buildScaffold(order),
    );
  }

  Widget _buildScaffold(AdminOrder? order) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        order?.incrementId ?? 'Order',
        actions: order == null
            ? null
            : [
                Padding(
                  padding: const EdgeInsets.only(right: AdminSpace.lg),
                  child: Center(
                    child: StatusPill(
                      label: order.status.label,
                      color: order.status.color,
                    ),
                  ),
                ),
              ],
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: kAdminPrimary),
              )
            : _accessDenied
            ? AdminAccessDeniedState(onRefresh: _load)
            : _error != null
            ? AdminErrorState(message: _error!, onRetry: _load)
            : order == null
            ? const SizedBox.shrink()
            : RefreshIndicator(
                color: kAdminPrimary,
                onRefresh: _load,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AdminSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildStatusTimeline(order),
                      _buildPlacedAtRow(order),
                      const SizedBox(height: AdminSpace.lg),
                      if (_buildRefundStatusCard() != null) ...[
                        _buildSection('Refund', _buildRefundStatusCard()!),
                        const SizedBox(height: AdminSpace.lg),
                      ],
                      _buildSection('Vendor', _buildVendorCard(order)),
                      const SizedBox(height: AdminSpace.lg),
                      _buildSection('Customer', _buildCustomerCard(order)),
                      const SizedBox(height: AdminSpace.lg),
                      _buildSection('Order Items', _buildItems(order)),
                      const SizedBox(height: AdminSpace.lg),
                      _buildSection(
                        'Payment Summary',
                        _buildPaymentSummary(order),
                      ),
                      const SizedBox(height: AdminSpace.lg),
                      _buildSection('Delivery Address', _buildAddress(order)),
                      const SizedBox(height: AdminSpace.xl),
                      _buildDownloadInvoiceButton(),
                      const SizedBox(height: AdminSpace.sm),
                      if (order.status != AdminOrderStatus.completed &&
                          order.status != AdminOrderStatus.cancelled &&
                          order.status != AdminOrderStatus.closed)
                        _buildUpdateStatusButton(order),
                      const SizedBox(height: AdminSpace.sm),
                      if (_refundLoaded &&
                          _canWriteRefunds &&
                          (_isCancelable || _canRefund))
                        _buildCancelAndRefundButtons(),
                      if (_refundLoaded &&
                          _canWriteRefunds &&
                          !_isCancelable &&
                          !_canRefund &&
                          _refund == null &&
                          order.status == AdminOrderStatus.completed &&
                          order.isPastRefundWindow)
                        Padding(
                          padding: const EdgeInsets.only(top: AdminSpace.sm),
                          child: Text(
                            'The ${order.refundWindowDays ?? 7}-day refund window for this order has passed.',
                            style: AdminText.caption.copyWith(color: kEyebrow),
                          ),
                        ),
                      const SizedBox(height: AdminSpace.sm),
                      if (_canWriteRefunds &&
                          _isCancelable &&
                          order.items.where((i) => !i.isFullyCanceled).length >
                              1)
                        _buildCancelItemsButton(),
                      const SizedBox(height: AdminSpace.sm),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  String _fmtDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final period = d.hour >= 12 ? 'PM' : 'AM';
    final hour12 = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
    final hh = hour12.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '$hh:$mm $period on $day/$m/${d.year}';
  }

  Widget _buildPlacedAtRow(AdminOrder order) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(
        children: [
          const Icon(Icons.access_time_rounded, size: 14, color: kMuted),
          const SizedBox(width: 4),
          Text(
            'Placed at ${_fmtDate(order.placedAt)}',
            style: AdminText.caption.copyWith(color: kMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminSectionLabel(title),
        const SizedBox(height: AdminSpace.sm),
        child,
      ],
    );
  }

  Widget _buildStatusTimeline(AdminOrder order) {
    final steps = [
      AdminOrderStatus.pending,
      AdminOrderStatus.processing,
      AdminOrderStatus.shipped,
      AdminOrderStatus.completed,
    ];
    final cancelled = order.status == AdminOrderStatus.cancelled;
    final currentIdx = cancelled ? -1 : steps.indexOf(order.status);

    return AdminCard(
      child: cancelled
          ? Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: kDanger.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.cancel_rounded,
                    color: kDanger,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Order Cancelled',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: kDanger,
                  ),
                ),
              ],
            )
          : Row(
              children: steps.asMap().entries.map((e) {
                final idx = e.key;
                final step = e.value;
                final done = idx <= currentIdx;
                return Expanded(
                  child: Row(
                    children: [
                      Column(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: done ? kAdminPrimary : kPillBg,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: done ? kAdminPrimary : kCardBorder,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: done
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 15,
                                    color: Colors.white,
                                  )
                                : Text(
                                    '${idx + 1}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: kEyebrow,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            step.label,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: done ? kAdminPrimary : kEyebrow,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                      if (idx < steps.length - 1)
                        Expanded(
                          child: Container(
                            height: 2,
                            margin: const EdgeInsets.only(bottom: 14),
                            color: idx < currentIdx
                                ? kAdminPrimary
                                : kCardBorder,
                          ),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  /// Shows this order's refund (if any) and whatever action is next —
  /// Approve/Reject while "pending", Mark as Paid while "approved" and
  /// awaiting payment, or just the final state once refunded/rejected. This
  /// is the direct answer to "where do I confirm payment for an approved
  /// refund" — without it, the only place to act on an "approved" refund
  /// was the separate Refunds tab.
  Widget? _buildRefundStatusCard() {
    final refund = _refund;
    if (refund == null) return null;

    final (bg, fg, icon, label, note) = switch (refund.state) {
      'refunded' => (
        kSuccess.withValues(alpha: 0.08),
        kSuccess,
        Icons.check_circle_outline_rounded,
        'Refunded',
        'Payment done — the money has been sent back to the customer.',
      ),
      'approved' => (
        kWarning.withValues(alpha: 0.1),
        kWarning,
        Icons.hourglass_bottom_rounded,
        'Approved',
        'Payment pending — tap "Mark as Paid" once you\'ve sent the money.',
      ),
      'rejected' => (
        kDangerSoft,
        kDanger,
        Icons.cancel_outlined,
        'Rejected',
        null,
      ),
      _ => (
        kAdminPrimarySoft,
        kAdminPrimary,
        Icons.hourglass_top_rounded,
        'Pending Review',
        null,
      ),
    };

    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: fg, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Refund $label',
                  style: AdminText.title.copyWith(color: fg),
                ),
              ),
              Text(formatInr(refund.grandTotal), style: AdminText.price),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 6),
            Text(note, style: AdminText.subtitle.copyWith(color: fg, fontWeight: FontWeight.w600)),
          ],
          if (refund.reason != null && refund.reason!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Reason: ${refund.reason}', style: AdminText.subtitle),
          ],
          if (_canWriteRefunds && refund.isPending) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      onPressed: _refundActionInProgress ? null : _rejectPendingRefund,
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
                      onPressed: _refundActionInProgress ? null : _approvePendingRefund,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kAdminPrimary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: kAdminPrimary.withValues(alpha: 0.5),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _refundActionInProgress
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                          : const Text('Approve', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (_canWriteRefunds && refund.isApprovedAwaitingPayment) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton(
                onPressed: _refundActionInProgress ? null : _markRefundPaid,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kSuccess,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: kSuccess.withValues(alpha: 0.5),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _refundActionInProgress
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : const Text('Mark as Paid', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVendorCard(AdminOrder order) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: kAdminPrimary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.storefront_rounded,
              size: 20,
              color: kAdminPrimary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(order.vendorName, style: AdminText.title)),
        ],
      ),
    );
  }

  Widget _buildCustomerCard(AdminOrder order) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: kWarning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.person_rounded, size: 20, color: kWarning),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(order.customerName, style: AdminText.title),
              const SizedBox(height: 2),
              Text(order.customerPhone, style: AdminText.subtitle),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItems(AdminOrder order) {
    // The vendor card up top can only show one summary line, so once an
    // order spans more than one vendor (marketplace-style — see backend
    // AdminOrdersListController.ResolveOrderVendorName), tag each item with
    // its own vendor below the name instead of leaving the extra vendors
    // hidden. A single-vendor order stays exactly as it looked before.
    final distinctVendors = order.items
        .map((i) => i.vendorName)
        .where((v) => v.isNotEmpty)
        .toSet();
    final showVendorPerItem = distinctVendors.length > 1;

    return AdminCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: order.items.asMap().entries.map((e) {
          final i = e.key;
          final item = e.value;
          return Column(
            children: [
              if (i > 0) const Divider(height: 1, color: kCardBorder),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: item.isFullyCanceled ? kDanger : kAdminPrimary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: AdminText.body.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (showVendorPerItem && item.vendorName.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.storefront_rounded,
                                    size: 11,
                                    color: kEyebrow,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    item.vendorName,
                                    style: AdminText.caption.copyWith(
                                      color: kEyebrow,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (item.qtyCanceled > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                item.isFullyCanceled
                                    ? 'Canceled'
                                    : '${item.qtyCanceled} canceled',
                                style: AdminText.caption.copyWith(
                                  color: kDanger,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      'x${item.qty}',
                      style: AdminText.caption.copyWith(
                        color: kInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      formatInr(item.price * item.qty),
                      style: AdminText.title,
                    ),
                  ],
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  String _money(double v) => formatInr(v);

  Widget _buildPaymentSummary(AdminOrder order) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          _SummaryRow(label: 'Payment Method', value: order.paymentMethod),
          const SizedBox(height: 8),
          const Divider(height: 1, color: kCardBorder),
          const SizedBox(height: 8),
          if (order.subTotal > 0) ...[
            _SummaryRow(label: 'Subtotal', value: _money(order.subTotal)),
            const SizedBox(height: 8),
          ],
          if (order.taxAmount > 0) ...[
            _SummaryRow(label: 'Tax', value: _money(order.taxAmount)),
            const SizedBox(height: 8),
          ],
          if (order.discountAmount > 0) ...[
            _SummaryRow(label: 'Discount', value: '- ${_money(order.discountAmount)}'),
            const SizedBox(height: 8),
          ],
          for (final charge in order.extraCharges) ...[
            _SummaryRow(label: charge.name, value: _money(charge.amount)),
            const SizedBox(height: 8),
          ],
          if (order.shippingAmount > 0) ...[
            _SummaryRow(label: 'Delivery Charge', value: _money(order.shippingAmount)),
            const SizedBox(height: 8),
          ],
          const Divider(height: 1, color: kCardBorder),
          const SizedBox(height: 8),
          _SummaryRow(
            label: 'Grand Total',
            value: _money(order.grandTotal),
            bold: true,
          ),
        ],
      ),
    );
  }

  Widget _buildAddress(AdminOrder order) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_on_rounded, color: kAdminPrimary, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(order.deliveryAddress, style: AdminText.body)),
        ],
      ),
    );
  }

  Widget _buildDownloadInvoiceButton() {
    return AdminFilledButton(
      label: 'Download Invoice',
      icon: Icons.file_download_rounded,
      loading: _downloadingInvoice,
      onPressed: _downloadInvoice,
    );
  }

  Widget _buildUpdateStatusButton(AdminOrder order) {
    final nextStatus = {
      AdminOrderStatus.pending: AdminOrderStatus.processing,
      AdminOrderStatus.processing: AdminOrderStatus.shipped,
      AdminOrderStatus.shipped: AdminOrderStatus.completed,
    }[order.status];

    if (nextStatus == null || !_canWriteOrders) return const SizedBox.shrink();

    return AdminFilledButton(
      label: 'Mark as ${nextStatus.label}',
      icon: Icons.check_circle_rounded,
      loading: _updating,
      onPressed: () => _updateStatus(nextStatus),
    );
  }

  /// Cancel and Refund are independent admin actions, side by side — canceling
  /// never issues a refund on its own, and a refund can be issued at any time
  /// (even without canceling first), so each button is only shown when its
  /// own precondition holds (see [_isCancelable] / [_canRefund]).
  Widget _buildCancelAndRefundButtons() {
    return Row(
      children: [
        if (_isCancelable)
          Expanded(
            child: SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _canceling ? null : _cancelOrder,
                icon: _canceling
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: kDanger,
                        ),
                      )
                    : const Icon(Icons.cancel_outlined, size: 18),
                label: const Text(
                  'Cancel Order',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kDanger,
                  side: const BorderSide(color: kDanger),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ),
        if (_isCancelable && _canRefund) const SizedBox(width: 10),
        if (_canRefund)
          Expanded(
            child: SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _refunding ? null : _issueRefund,
                icon: _refunding
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.reply_rounded, size: 18),
                label: const Text(
                  'Issue Refund',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kDanger,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCancelItemsButton() {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: _cancelingItems ? null : _cancelItems,
        icon: _cancelingItems
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: kDanger,
                ),
              )
            : const Icon(Icons.remove_shopping_cart_outlined, size: 18),
        label: const Text(
          'Cancel Item(s)',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: kDanger,
          side: const BorderSide(color: kDanger),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  const _SummaryRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: bold
              ? AdminText.body.copyWith(fontWeight: FontWeight.w700)
              : AdminText.subtitle,
        ),
        Text(
          value,
          style: bold
              ? AdminText.price
              : AdminText.body.copyWith(
                  color: kInk,
                  fontWeight: FontWeight.w600,
                ),
        ),
      ],
    );
  }
}
