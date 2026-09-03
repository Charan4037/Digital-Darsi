import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'dart:io' show File, Directory;
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';

import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/models/order_history_model.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/media_scanner.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;
import '../../home/screens/product_details_screen.dart';
import 'cancel_items_screen.dart';
import 'rate_order_screen.dart';
import 'refund_request_screen.dart';

/// Full details for a single order. When the order was loaded from the API
/// list endpoint its items list is empty (the list API omits items for
/// performance). In that case we fire a single detail fetch on init so items
/// appear as soon as they arrive from the server.
class OrderDetailScreen extends StatefulWidget {
  final OrderHistoryEntry order;
  const OrderDetailScreen({super.key, required this.order});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late OrderHistoryEntry _order;
  bool _loadingItems = false;
  bool _canceling = false;
  bool _hasRated = false;
  bool _downloadingInvoice = false;
  Map<int, int> _productRatings = {};
  Map<String, dynamic>? _refund;
  bool _refundStatusReady = false;

  /// Gates every cancel/refund action button. Both the order's authoritative
  /// payment/delivery info (`!_loadingItems` — see `_fetchFullDetail`) and
  /// its refund status (`_refundStatusReady` — see `_loadRefundStatus`) have
  /// to be in before deciding what to show: computing eligibility off the
  /// initial, possibly-incomplete `_order` would flash a button that then
  /// disappears once the real data arrives (e.g. "Request Refund" briefly
  /// showing on an old order that turns out to be past the refund window).
  bool get _actionsReady => !_loadingItems && _refundStatusReady;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    // The checkout-time local cache (see checkout_screen.dart) is never a
    // complete snapshot of the order — it's missing fields the backend only
    // computes at order time (shippingAmount, extraCharges, deliveredAt,
    // refund window, etc.), and that gap has already caused real bugs twice
    // (isCod defaulting wrong, order charges never showing) from trying to
    // guess "is the cache complete enough to skip fetching?" per-field.
    // Simplest correct fix: always fetch the authoritative detail once,
    // same as _loadRefundStatus does unconditionally below.
    if (_order.orderId != null) {
      _fetchFullDetail();
    }
    if (_isCompleted) _loadProductRatings();
    if (_order.orderId != null) {
      _loadRefundStatus();
    } else {
      _refundStatusReady = true;
    }
  }

  @override
  void dispose() {
    // SnackBars are shown via the app-wide ScaffoldMessenger, so without
    // this a "Downloaded: ..." toast started here keeps showing (and
    // blocking input on) whatever screen the user navigates to next —
    // it should die with the screen that triggered it, like the download
    // itself is scoped to this order.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    super.dispose();
  }

  Future<void> _loadRefundStatus() async {
    try {
      final data = await ApiService().getOrderRefund(_order.orderId!);
      if (mounted && data != null) setState(() => _refund = data);
    } finally {
      if (mounted) setState(() => _refundStatusReady = true);
    }
  }

  Future<void> _loadProductRatings() async {
    try {
      final reviews = await ApiService().getCustomerOwnReviews();
      if (!mounted) return;
      setState(() {
        _productRatings = {
          for (final e in reviews.entries) e.key: e.value.rating,
        };
      });
    } catch (_) {}
  }

  Future<void> _fetchFullDetail() async {
    setState(() => _loadingItems = true);
    try {
      final full = await ApiService().getCustomerOrderDetail(_order.orderId!);
      if (full != null && mounted) {
        setState(() {
          _order = OrderHistoryEntry(
            incrementId: _order.incrementId,
            orderId: _order.orderId,
            placedAt: _order.placedAt,
            status: full.status,
            grandTotal: _order.grandTotal,
            formattedGrandTotal: _order.formattedGrandTotal,
            subTotal: _order.subTotal,
            formattedSubTotal: _order.formattedSubTotal,
            taxTotal: _order.taxTotal,
            discountAmount: _order.discountAmount,
            // Never set by the checkout-time local cache (see
            // checkout_screen.dart) — only the freshly fetched detail ever
            // carries these, so always take them from `full`.
            shippingAmount: full.shippingAmount,
            formattedShippingAmount: full.formattedShippingAmount,
            extraChargesTotal: full.extraChargesTotal,
            extraCharges: full.extraCharges,
            itemsCount: _order.itemsCount,
            items: full.items,
            address: _order.address ?? full.address,
            shippingMethodTitle:
                _order.shippingMethodTitle ?? full.shippingMethodTitle,
            paymentMethodTitle:
                full.paymentMethodTitle ?? _order.paymentMethodTitle,
            paymentMethodCode:
                full.paymentMethodCode ?? _order.paymentMethodCode,
            deliveredAt: full.deliveredAt ?? _order.deliveredAt,
            refundWindowDays: full.refundWindowDays ?? _order.refundWindowDays,
            isPreorder: full.isPreorder || _order.isPreorder,
            preorderDeliveryDate: full.preorderDeliveryDate ?? _order.preorderDeliveryDate,
            preorderSlotLabel: full.preorderSlotLabel ?? _order.preorderSlotLabel,
          );
        });
      }
    } finally {
      if (mounted) setState(() => _loadingItems = false);
    }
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

  // Computed client-side rather than trusting the API's formatted_*
  // strings, which used to always render two decimals (₹21.00).
  String _money(double v) => formatInr(v);

  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// "17 Aug · 9 AM - 12 PM"-style summary of this order's preorder slot —
  /// [Order.PreorderDeliveryDate]/[Order.PreorderSlotLabel] are resolved
  /// snapshots taken at placement time, not live references.
  String _formatPreorderDetailLine() {
    final date = _order.preorderDeliveryDate;
    final label = _order.preorderSlotLabel;
    if (date == null) return label ?? '—';
    final dateStr = '${date.day} ${_monthNames[date.month - 1]}';
    return label != null ? '$dateStr · $label' : dateStr;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'Order Details',
          style: TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            _headerCard(),
            const SizedBox(height: 12),
            _sectionTitle('Items'),
            const SizedBox(height: 8),
            if (_loadingItems)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_order.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No item details available.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
              )
            else
              ..._order.items.map((i) => _itemTile(i)),
            const SizedBox(height: 12),
            if (_order.address != null) ...[
              _sectionTitle('Delivery Address'),
              const SizedBox(height: 8),
              _addressCard(_order.address!),
              const SizedBox(height: 12),
            ],
            _sectionTitle('Shipping & Payment'),
            const SizedBox(height: 8),
            _kvCard([
              _kv(
                icon: Icons.local_shipping_outlined,
                label: 'Shipping',
                value: _order.shippingMethodTitle ?? '—',
              ),
              _kv(
                icon: Icons.payment_outlined,
                label: 'Payment',
                value: _order.paymentMethodTitle ?? '—',
              ),
              if (_order.isPreorder)
                _kv(
                  icon: Icons.event_available_outlined,
                  label: 'Delivery Slot',
                  value: _formatPreorderDetailLine(),
                ),
            ]),
            const SizedBox(height: 12),
            _sectionTitle('Order Summary'),
            const SizedBox(height: 8),
            _summaryCard(),
            if (_order.orderId != null) ...[
              const SizedBox(height: 12),
              _ActionButton(
                label: 'Download Invoice',
                icon: Icons.file_download_outlined,
                color: AppColors.primaryColor,
                loading: _downloadingInvoice,
                onTap: _downloadInvoice,
              ),
            ],
            if (_isCompleted &&
                _order.items.isNotEmpty &&
                !_loadingItems &&
                _productRatings.isEmpty &&
                !_hasRated) ...[
              const SizedBox(height: 20),
              _RateProductsButton(
                onTap: () async {
                  final rated = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => RateOrderScreen(order: _order),
                    ),
                  );
                  if (rated == true && mounted) {
                    setState(() => _hasRated = true);
                    _loadProductRatings();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Reviews submitted! Thank you.'),
                        backgroundColor: AppColors.successColor,
                      ),
                    );
                  }
                },
              ),
            ],
            if (_actionsReady && _isCancelable && _order.orderId != null) ...[
              const SizedBox(height: 12),
              _ActionButton(
                label: 'Cancel Order',
                icon: Icons.cancel_outlined,
                color: AppColors.errorColor,
                loading: _canceling,
                onTap: _cancelOrder,
              ),
            ],
            if (_actionsReady &&
                _isCancelable &&
                _order.orderId != null &&
                _order.items.where((i) => !i.isFullyCanceled).length > 1) ...[
              const SizedBox(height: 12),
              _ActionButton(
                label: 'Cancel Item(s)',
                icon: Icons.remove_shopping_cart_outlined,
                color: AppColors.errorColor,
                loading: false,
                onTap: () async {
                  final changed = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => CancelItemsScreen(order: _order),
                    ),
                  );
                  if (changed == true && mounted) _fetchFullDetail();
                },
              ),
            ],
            if (_refund != null) ...[
              const SizedBox(height: 20),
              _refundStatusCard(_refund!),
            ],
            if (_actionsReady &&
                _isRefundable &&
                _order.orderId != null &&
                _refund == null) ...[
              const SizedBox(height: 12),
              _ActionButton(
                label: 'Request Refund',
                icon: Icons.undo_rounded,
                color: AppColors.secondaryColor,
                loading: false,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RefundRequestScreen(order: _order),
                    ),
                  );
                  // Reload refund status after returning
                  if (mounted && _order.orderId != null) _loadRefundStatus();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _isCompleted {
    final s = _order.status.toLowerCase();
    return s == 'completed' || s == 'complete' || s == 'delivered';
  }

  bool get _isCancelable {
    return _order.status.toLowerCase() == 'pending';
  }

  bool get _isRefundable {
    final s = _order.status.toLowerCase();
    final delivered = s == 'completed' || s == 'complete' || s == 'delivered';
    if (delivered) {
      // Once delivered, the refund option only stays up for the
      // admin-configured window (default 7 days) — matches the backend's
      // RequestRefundAsync enforcement, so this is display-only, not the
      // actual gate.
      return !_order.isPastRefundWindow;
    }

    // Cash-on-delivery collects no money until the order is actually
    // delivered, so there's nothing to refund before then — hide the
    // option until it's delivered. Online payments were already charged
    // at checkout, so they're refundable even before delivery (no time
    // limit applies pre-delivery).
    if (_order.isCod) return false;
    return s == 'pending' || s == 'processing' || s == 'canceled' || s == 'cancelled';
  }

  Future<void> _downloadInvoice() async {
    if (_order.orderId == null) return;

    setState(() => _downloadingInvoice = true);
    try {
      final url =
          '${ApiService.baseUrl}/api/shop/customer-orders/${_order.orderId}/invoice';
      final token = await AuthStorage.instance.getAccessToken();

      if (token == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Not authenticated. Please log in again.'),
            backgroundColor: AppColors.errorColor,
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

        final fileName = 'invoice_order_${_order.orderId}.pdf';
        final filePath = '$dirPath/$fileName';

        print('[Invoice Download] Directory path: $dirPath');
        print('[Invoice Download] Full file path: $filePath');

        // Ensure directory exists
        final dir = Directory(dirPath);
        print('[Invoice Download] Directory exists: ${dir.existsSync()}');

        if (!dir.existsSync()) {
          print('[Invoice Download] Creating directory: $dirPath');
          try {
            await dir.create(recursive: true);
            print('[Invoice Download] Directory created successfully');
          } catch (e) {
            print('[Invoice Download] Failed to create directory: $e');
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('⚠ Failed to create Downloads folder: $e'),
                  backgroundColor: AppColors.errorColor,
                ),
              );
            }
            return;
          }
        }

        final file = File(filePath);
        print('[Invoice Download] Saving to: $filePath');
        try {
          await file.writeAsBytes(response.bodyBytes);
          final savedFile = File(filePath);
          final size = await savedFile.length();
          print(
            '[Invoice Download] File saved successfully, size: $size bytes',
          );
          print(
            '[Invoice Download] File exists after save: ${savedFile.existsSync()}',
          );
          print(
            '[Invoice Download] File absolute path: ${savedFile.absolute.path}',
          );
        } catch (e) {
          print('[Invoice Download] Failed to write file: $e');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('⚠ Failed to save file: $e'),
                backgroundColor: AppColors.errorColor,
              ),
            );
          }
          return;
        }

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
            backgroundColor: AppColors.successColor,
            textColor: Colors.white,
            fontSize: 14.0,
          );
        } else {
          Fluttertoast.showToast(
            msg: '✓ Downloaded: $fileName',
            toastLength: Toast.LENGTH_LONG,
            gravity: ToastGravity.BOTTOM,
            backgroundColor: AppColors.successColor,
            textColor: Colors.white,
            fontSize: 14.0,
          );
          Share.shareXFiles([XFile(filePath)], text: 'Invoice — $fileName');
        }
      } else {
        String errorMessage = 'Unknown error';
        try {
          if (response.body.isNotEmpty) {
            final errorJson = jsonDecode(response.body) as Map<String, dynamic>;
            errorMessage =
                errorJson['message'] ?? errorJson['error'] ?? response.body;
          } else {
            errorMessage = 'Server returned empty response';
          }
        } catch (e) {
          errorMessage = response.body.isNotEmpty
              ? response.body
              : 'Empty response from server';
        }

        print('[Invoice Download] Error: $errorMessage');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('⚠ Failed: $errorMessage'),
              backgroundColor: AppColors.errorColor,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }
    } catch (e, st) {
      print('[Invoice Download] Exception: $e');
      print('[Invoice Download] Stack trace: $st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.errorColor,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingInvoice = false);
    }
  }

  Future<void> _cancelOrder() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Order'),
        content: const Text(
          'Are you sure you want to cancel this order? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorColor),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _canceling = true);
    try {
      final (success, message) = await ApiService().cancelOrder(_order.orderId!);
      if (!mounted) return;
      if (success) {
        setState(() {
          _order = OrderHistoryEntry(
            incrementId: _order.incrementId,
            orderId: _order.orderId,
            placedAt: _order.placedAt,
            status: 'canceled',
            grandTotal: _order.grandTotal,
            formattedGrandTotal: _order.formattedGrandTotal,
            subTotal: _order.subTotal,
            formattedSubTotal: _order.formattedSubTotal,
            taxTotal: _order.taxTotal,
            discountAmount: _order.discountAmount,
            shippingAmount: _order.shippingAmount,
            formattedShippingAmount: _order.formattedShippingAmount,
            extraChargesTotal: _order.extraChargesTotal,
            extraCharges: _order.extraCharges,
            itemsCount: _order.itemsCount,
            items: _order.items,
            address: _order.address,
            shippingMethodTitle: _order.shippingMethodTitle,
            paymentMethodTitle: _order.paymentMethodTitle,
          );
        });
        // Cancellation never auto-creates a refund — show the server's own
        // guidance (it tells the customer to submit a refund request
        // separately when the order was paid online) rather than a
        // hardcoded claim that a refund is already on its way.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message ?? 'Order canceled successfully.'),
            backgroundColor: AppColors.successColor,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message ?? 'Failed to cancel order.'),
            backgroundColor: AppColors.errorColor,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _canceling = false);
    }
  }

  Widget _headerCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Order ID',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryTextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '#${_order.incrementId}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textColor,
                      ),
                    ),
                  ],
                ),
              ),
              _statusPill(_order.status),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 14,
                color: AppColors.secondaryTextColor,
              ),
              const SizedBox(width: 4),
              Text(
                'Placed at ${_fmtDate(_order.placedAt)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.secondaryTextColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusPill(String status) {
    const infoColor = Color(0xFF1A73E8);
    final s = status.toLowerCase();
    final (bg, fg) = switch (s) {
      'completed' || 'complete' || 'delivered' => (
        AppColors.successColor.withValues(alpha: 0.12),
        AppColors.successColor,
      ),
      'canceled' || 'cancelled' || 'refunded' || 'closed' => (
        AppColors.errorColor.withValues(alpha: 0.12),
        AppColors.errorColor,
      ),
      'pending' || '' => (
        AppColors.secondaryColor.withValues(alpha: 0.18),
        AppColors.secondaryColor,
      ),
      'processing' ||
      'confirmed' ||
      'shipped' ||
      'out_for_delivery' => (infoColor.withValues(alpha: 0.12), infoColor),
      _ => (AppColors.surfaceMutedDark, AppColors.secondaryTextColor),
    };
    final label = s.isEmpty
        ? 'Pending'
        : s == 'out_for_delivery'
        ? 'Out for Delivery'
        : s == 'closed'
        ? 'Refunded'
        : '${status[0].toUpperCase()}${status.substring(1)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: AppColors.textColor,
      ),
    );
  }

  void _openProductDetails(OrderHistoryItem item) {
    final urlKey = item.urlKey;
    if (urlKey == null || urlKey.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ProductDetailsScreen(urlKey: urlKey)),
    );
  }

  /// Per-item cancel/refund badge for [_itemTile] — `null` means the item is
  /// untouched (still being fulfilled normally). Canceled always wins over a
  /// refund entry for the same item (an item can't be both). Only
  /// "Canceled"/"Refunded" (money/stock has actually moved) get the
  /// strikethrough treatment on the item itself — "Refund Pending"/
  /// "Refund Rejected" are informational only, since nothing happened to the
  /// item yet.
  (String label, Color color, bool struckThrough)? _itemStatus(OrderHistoryItem item) {
    if (item.isFullyCanceled) return ('Canceled', AppColors.errorColor, true);

    final refundItems = (_refund?['items'] as List<dynamic>?)
        ?.whereType<Map<String, dynamic>>();
    final refundItem = refundItems?.firstWhere(
      (r) => (r['order_item_id'] as num?)?.toInt() == item.id,
      orElse: () => <String, dynamic>{},
    );
    if (refundItem == null || refundItem.isEmpty) return null;

    final state = (_refund?['state'] as String? ?? '').toLowerCase();
    return switch (state) {
      'refunded' => ('Refunded', AppColors.successColor, true),
      'approved' => ('Refund Approved', const Color(0xFFF59E0B), false),
      'rejected' => ('Refund Rejected', AppColors.errorColor, false),
      _ => ('Refund Pending', AppColors.secondaryColor, false),
    };
  }

  Widget _itemTile(OrderHistoryItem item) {
    final price =
        item.formattedTotal ??
        item.formattedPrice ??
        formatInr(item.total);
    final status = _itemStatus(item);
    final muted = status?.$3 == true;
    return InkWell(
      onTap: () => _openProductDetails(item),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceColor,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 60,
                height: 60,
                child: item.imageUrl != null
                    ? CachedNetworkImage(
                        imageUrl: item.imageUrl!,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          color: AppColors.primaryColor.withValues(alpha: 0.08),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          color: AppColors.primaryColor.withValues(alpha: 0.08),
                          child: const Icon(
                            Icons.image_not_supported_outlined,
                            color: AppColors.primaryColor,
                          ),
                        ),
                      )
                    : Container(
                        color: AppColors.primaryColor.withValues(alpha: 0.08),
                        child: const Icon(
                          Icons.shopping_bag_outlined,
                          color: AppColors.primaryColor,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: muted ? AppColors.secondaryTextColor : AppColors.textColor,
                      decoration: muted ? TextDecoration.lineThrough : null,
                      decorationColor: AppColors.secondaryTextColor,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Qty: ${item.quantity}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryTextColor,
                      decoration: muted ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (status != null) ...[
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: status.$2.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status.$1,
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: status.$2),
                      ),
                    ),
                  ],
                  if (item.productId != null &&
                      _productRatings.containsKey(item.productId)) ...[
                    const SizedBox(height: 5),
                    Row(
                      children: List.generate(5, (i) {
                        final filled =
                            i < (_productRatings[item.productId] ?? 0);
                        return Icon(
                          filled
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 14,
                          color: filled
                              ? const Color(0xFFF59E0B)
                              : AppColors.tertiaryTextColor,
                        );
                      }),
                    ),
                  ],
                ],
              ),
            ),
            Text(
              price,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: muted ? AppColors.secondaryTextColor : AppColors.textColor,
                decoration: muted ? TextDecoration.lineThrough : null,
                decorationColor: AppColors.secondaryTextColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addressCard(OrderHistoryAddress a) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primaryColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.location_on_outlined,
              color: AppColors.primaryColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.fullName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  a.address,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textColor,
                  ),
                ),
                Text(
                  '${a.city}, ${a.state} ${a.postcode}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textColor,
                  ),
                ),
                Text(
                  a.country,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  a.phone,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
                if (a.email.isNotEmpty)
                  Text(
                    a.email,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryTextColor,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kvCard(List<Widget> rows) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(children: rows),
    );
  }

  Widget _kv({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primaryColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: AppColors.primaryColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryTextColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _summaryRow(
            'Subtotal',
            _money(_order.subTotal),
          ),
          if (_order.taxTotal > 0)
            _summaryRow('Tax', _money(_order.taxTotal)),
          if (_order.discountAmount > 0)
            _summaryRow('Discount', '- ${_money(_order.discountAmount)}'),
          for (final charge in _order.extraCharges)
            _summaryRow(charge.name, _money(charge.amount)),
          if (_order.shippingAmount > 0)
            _summaryRow(
              'Delivery Charge',
              _money(_order.shippingAmount),
            ),
          const Divider(height: 20, color: AppColors.dividerColor),
          _summaryRow(
            'Total',
            _money(_order.grandTotal),
            bold: true,
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: bold ? 16 : 14,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                color: bold ? AppColors.textColor : AppColors.secondaryTextColor,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 18 : 14,
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: AppColors.textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _refundStatusCard(Map<String, dynamic> refund) {
    final state = (refund['state'] as String? ?? '').toLowerCase();
    final reason = refund['reason'] as String?;
    final total = refund['grand_total'];
    final totalStr = total != null ? formatInr(total as num) : null;

    final (bg, fg, icon, label, paymentNote) = switch (state) {
      'refunded' => (
        AppColors.successColor.withValues(alpha: 0.08),
        AppColors.successColor,
        Icons.check_circle_outline_rounded,
        'Refund Completed',
        'Payment done — the money has been sent back to you.',
      ),
      'approved' => (
        const Color(0xFFF59E0B).withValues(alpha: 0.1),
        const Color(0xFFF59E0B),
        Icons.hourglass_bottom_rounded,
        'Refund Approved',
        'Payment pending — your refund is approved and will be sent to you shortly.',
      ),
      'rejected' => (
        AppColors.errorColor.withValues(alpha: 0.08),
        AppColors.errorColor,
        Icons.cancel_outlined,
        'Refund Rejected',
        null,
      ),
      _ => (
        AppColors.secondaryColor.withValues(alpha: 0.08),
        AppColors.secondaryColor,
        Icons.hourglass_top_rounded,
        'Refund Pending Review',
        null,
      ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                if (paymentNote != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    paymentNote,
                    style: TextStyle(fontSize: 12.5, color: fg, fontWeight: FontWeight.w600),
                  ),
                ],
                if (totalStr != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Amount: $totalStr',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textColor,
                    ),
                  ),
                ],
                if (reason != null && reason.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Reason: $reason',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryTextColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool loading;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: loading ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          alignment: Alignment.center,
          child: loading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: color, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _RateProductsButton extends StatelessWidget {
  final VoidCallback onTap;
  const _RateProductsButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    const label = 'Rate Your Products';
    return Material(
      color: AppColors.primaryColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.star_rate_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
