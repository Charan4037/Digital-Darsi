import 'package:flutter/material.dart';
import 'dart:io' show Platform, File, Directory;
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/media_scanner.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kInk, kCardBorder, kEyebrow, kPillBg;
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

  // Fail-closed: the status-advance button stays hidden until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['orders']?.canWrite ?? false);
    }).catchError((_) {});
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
      final url = '${AdminApiService.baseUrl}/api/admin/orders/${widget.orderId}/invoice';
      final token = await AuthStorage.instance.getAccessToken();

      if (token == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Not authenticated. Please log in again.'),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          duration: const Duration(seconds: 5),
        ));
        return;
      }

      print('[Invoice Download] Fetching from: $url');
      final response = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token'},
      );

      print('[Invoice Download] Response status: ${response.statusCode}');
      print('[Invoice Download] Response size: ${response.bodyBytes.length} bytes');

      if (!mounted) return;

      if (response.statusCode == 200) {
        // Request permission for public Downloads folder
        PermissionStatus status = await Permission.manageExternalStorage.request();
        print('[Invoice Download] Permission status: $status');

        if (status.isDenied) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: const Text('⚠ Storage permission denied. Cannot save to Downloads.'),
            backgroundColor: kDanger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: const Duration(seconds: 5),
          ));
          return;
        }

        Directory? saveDir;
        String dirPath = '';

        // Use public Downloads folder
        if (Platform.isAndroid) {
          saveDir = await getExternalStorageDirectory();
          if (saveDir != null) {
            // Navigate to public Download directory
            dirPath = saveDir.path.replaceAll('/Android/data/com.digitaldarsi.digital_darsi_app/files', '/Download');
            print('[Invoice Download] Using public Downloads: $dirPath');
          }
        } else {
          saveDir = await getDownloadsDirectory();
          dirPath = saveDir?.path ?? '';
          print('[Invoice Download] Using Downloads: $dirPath');
        }

        if (dirPath.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: const Text('⚠ Could not access Downloads folder'),
            backgroundColor: kDanger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ));
          return;
        }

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
        print('[Invoice Download] File saved successfully, size: ${file.lengthSync()} bytes');

        if (Platform.isAndroid) {
          // Without this, the PDF sits in Download/ on disk but stays
          // invisible in the system Downloads app / Files app.
          await MediaScanner.scanFile(file.absolute.path);
        }

        // System notification carries the tap-to-open action (see
        // PushNotificationService) — a plain native Toast below is just
        // fire-and-forget confirmation, so there's no SnackBar auto-dismiss
        // timer to fight with (Toast is OS-managed and always self-clears).
        PushNotificationService.instance.showFileDownloadedNotification(
          title: 'Invoice downloaded',
          body: fileName,
          filePath: filePath,
        );

        Fluttertoast.showToast(
          msg: '✓ Downloaded: $fileName',
          toastLength: Toast.LENGTH_LONG,
          gravity: ToastGravity.BOTTOM,
          backgroundColor: kAdminPrimary,
          textColor: Colors.white,
          fontSize: 14.0,
        );
      } else {
        String errorMessage = 'Unknown error';
        try {
          final errorJson = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorJson['message'] ?? errorJson['error'] ?? response.body;
        } catch (e) {
          errorMessage = response.body.isNotEmpty ? response.body : 'Unknown error';
        }
        print('[Invoice Download] Error: $errorMessage');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('⚠ Failed: $errorMessage'),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          duration: const Duration(seconds: 5),
        ));
      }
    } catch (e, st) {
      print('[Invoice Download] Exception: $e');
      print('[Invoice Download] Stack trace: $st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          duration: const Duration(seconds: 5),
        ));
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
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Status updated to ${newStatus.label}'),
        backgroundColor: kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _updating = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: kDanger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar(
        order?.incrementId ?? 'Order',
        actions: order == null
            ? null
            : [
                Padding(
                  padding: const EdgeInsets.only(right: AdminSpace.lg),
                  child: Center(child: StatusPill(label: order.status.label, color: order.status.color)),
                ),
              ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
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
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Vendor', _buildVendorCard(order)),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Customer', _buildCustomerCard(order)),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Order Items', _buildItems(order)),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Payment Summary', _buildPaymentSummary(order)),
                            const SizedBox(height: AdminSpace.lg),
                            _buildSection('Delivery Address', _buildAddress(order)),
                            const SizedBox(height: AdminSpace.xl),
                            _buildDownloadInvoiceButton(),
                            const SizedBox(height: AdminSpace.sm),
                            if (order.status != AdminOrderStatus.completed && order.status != AdminOrderStatus.cancelled)
                              _buildUpdateStatusButton(order),
                            const SizedBox(height: AdminSpace.sm),
                          ],
                        ),
                      ),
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
                  decoration: BoxDecoration(color: kDanger.withValues(alpha: 0.1), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const Icon(Icons.cancel_rounded, color: kDanger, size: 20),
                ),
                const SizedBox(width: 12),
                const Text('Order Cancelled', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kDanger)),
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
                              border: Border.all(color: done ? kAdminPrimary : kCardBorder),
                            ),
                            alignment: Alignment.center,
                            child: done
                                ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                                : Text('${idx + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kEyebrow)),
                          ),
                          const SizedBox(height: 4),
                          Text(step.label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: done ? kAdminPrimary : kEyebrow), textAlign: TextAlign.center),
                        ],
                      ),
                      if (idx < steps.length - 1)
                        Expanded(
                          child: Container(
                            height: 2,
                            margin: const EdgeInsets.only(bottom: 14),
                            color: idx < currentIdx ? kAdminPrimary : kCardBorder,
                          ),
                        ),
                    ],
                  ),
                );
              }).toList(),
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
            decoration: BoxDecoration(color: kAdminPrimary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: const Icon(Icons.storefront_rounded, size: 20, color: kAdminPrimary),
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
            decoration: BoxDecoration(color: kWarning.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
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
                      decoration: const BoxDecoration(color: kAdminPrimary, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(item.name, style: AdminText.body.copyWith(fontWeight: FontWeight.w700))),
                    Text('x${item.qty}', style: AdminText.caption.copyWith(color: kInk, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 12),
                    Text('₹${(item.price * item.qty).toStringAsFixed(0)}', style: AdminText.title),
                  ],
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildPaymentSummary(AdminOrder order) {
    return AdminCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          _SummaryRow(label: 'Payment Method', value: order.paymentMethod),
          const SizedBox(height: 8),
          const Divider(height: 1, color: kCardBorder),
          const SizedBox(height: 8),
          _SummaryRow(label: 'Grand Total', value: '₹${order.grandTotal.toStringAsFixed(0)}', bold: true),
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

    if (nextStatus == null || !_canWrite) return const SizedBox.shrink();

    return AdminFilledButton(
      label: 'Mark as ${nextStatus.label}',
      icon: Icons.check_circle_rounded,
      loading: _updating,
      onPressed: () => _updateStatus(nextStatus),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  const _SummaryRow({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: bold ? AdminText.body.copyWith(fontWeight: FontWeight.w700) : AdminText.subtitle),
        Text(value, style: bold ? AdminText.price : AdminText.body.copyWith(color: kInk, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
