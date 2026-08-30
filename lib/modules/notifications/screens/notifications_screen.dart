import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/models/notification_model.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../admin/screens/admin_order_detail_screen.dart';
import '../../home/screens/home_screen.dart' show kPageBg;
import '../../home/screens/product_details_screen.dart';
import '../../home/screens/vendor_store_screen.dart';
import '../../orders/screens/order_detail_screen.dart';

/// In-app notification inbox (last 30 days, server-enforced) — opened from
/// the bell icon on Home, and from a push notification tap (see
/// PushNotificationService.tapStream / consumePendingTap, wired in
/// HomeScreen). Backed by `GET /api/shop/notifications`.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const int _pageSize = 20;

  final _api = ApiService();
  final List<AppNotification> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _currentPage = 1;
  int _lastPage = 1;

  @override
  void initState() {
    super.initState();
    // Deliberately sequenced, not concurrent: mark-all-read only starts
    // once _load()'s GET has already resolved and _items holds the real
    // per-notification isRead values from the server. Firing both at once
    // would race — mark-all could flip rows to read server-side before (or
    // just as) the initial GET returns, making the unread/read distinction
    // the list renders effectively invisible. The POST itself is still
    // fire-and-forget (not awaited) so it doesn't delay the list appearing.
    _load().then((_) => _api.markNotificationsRead());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _api.getNotifications(page: 1, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _currentPage = result.currentPage;
        _lastPage = result.lastPage;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'We couldn\'t load your notifications.';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _currentPage >= _lastPage) return;
    setState(() => _loadingMore = true);
    try {
      final result = await _api.getNotifications(page: _currentPage + 1, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _items.addAll(result.items);
        _currentPage = result.currentPage;
        _lastPage = result.lastPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _openNotification(AppNotification n) async {
    // Route by type to wherever the notification is actually about — an
    // order, a product, a vendor's storefront, or just the home screen for
    // general announcements. Anything without a recognized deep-link target
    // falls back to a detail sheet with the full title/body/image, since
    // the list row truncates long text.
    switch (n.type) {
      case 'order.placed':
        if (n.orderId == null) break;
        final order = await _api.getCustomerOrderDetail(n.orderId!);
        if (!mounted || order == null) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(order: order)));
        return;

      case 'admin.order.placed':
        if (n.orderId == null) break;
        if (!await AuthStorage.instance.getIsAdmin()) break;
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => AdminOrderDetailScreen(orderId: n.orderId!)));
        return;

      case 'product':
        if (n.productUrlKey == null) break;
        Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailsScreen(urlKey: n.productUrlKey!)));
        return;

      case 'vendor':
        if (n.vendorId == null) break;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VendorStoreScreen(vendorId: n.vendorId!, vendorName: n.vendorName ?? ''),
          ),
        );
        return;

      case 'home':
        Navigator.popUntil(context, (route) => route.isFirst);
        return;
    }
    _showDetailSheet(n);
  }

  void _showDetailSheet(AppNotification n) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NotificationDetailSheet(notification: n),
    );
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
          'Notifications',
          style: TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const ListTileShimmer(itemCount: 6, tileHeight: 84)
            : _error != null
                ? ErrorStateView(message: _error!, onRetry: _load)
                : _items.isEmpty
                    ? const _EmptyNotificationsView()
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (notif) {
                            if (notif.metrics.pixels >= notif.metrics.maxScrollExtent - 200) {
                              _loadMore();
                            }
                            return false;
                          },
                          child: ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _items.length + (_loadingMore ? 1 : 0),
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              if (index >= _items.length) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: Center(
                                    child: SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryColor),
                                    ),
                                  ),
                                );
                              }
                              return _NotificationTile(
                                notification: _items[index],
                                onTap: () => _openNotification(_items[index]),
                              );
                            },
                          ),
                        ),
                      ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;
  const _NotificationTile({required this.notification, required this.onTap});

  IconData get _icon {
    switch (notification.type) {
      case 'order.placed':
        return Icons.receipt_long_rounded;
      case 'sale':
      case 'promotion':
        return Icons.local_offer_rounded;
      case 'product':
        return Icons.shopping_bag_rounded;
      case 'vendor':
        return Icons.storefront_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  Color get _accent {
    switch (notification.type) {
      case 'order.placed':
        return AppColors.accentColor;
      case 'sale':
      case 'promotion':
        return AppColors.secondaryColor;
      case 'product':
      case 'vendor':
        return AppColors.successColor;
      default:
        return AppColors.primaryColor;
    }
  }

  String get _relativeTime {
    final diff = DateTime.now().difference(notification.createdAt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    final d = notification.createdAt;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.dividerColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Leading(imageUrl: notification.imageUrl, icon: _icon, accent: _accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          notification.title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: notification.isRead ? FontWeight.w600 : FontWeight.w800,
                            color: AppColors.textColor,
                            height: 1.25,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!notification.isRead) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primaryColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'NEW',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      Text(
                        _relativeTime,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.tertiaryTextColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    notification.body,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryTextColor,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppColors.tertiaryTextColor, size: 20),
          ],
        ),
      ),
    );
  }
}

class _Leading extends StatelessWidget {
  const _Leading({required this.imageUrl, required this.icon, required this.accent});

  final String? imageUrl;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    if (imageUrl == null || imageUrl!.isEmpty) {
      return _iconTile();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: CachedNetworkImage(
        imageUrl: imageUrl!,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        placeholder: (context, url) => _iconTile(),
        errorWidget: (context, url, error) => _iconTile(),
      ),
    );
  }

  Widget _iconTile() {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 24, color: accent),
    );
  }
}

/// Full-content view for a tapped notification that isn't deep-link-aware
/// (anything but "order.placed") — the list row truncates title/body, so
/// this is where the rest of it is actually readable.
class _NotificationDetailSheet extends StatelessWidget {
  const _NotificationDetailSheet({required this.notification});

  final AppNotification notification;

  String get _fullDate {
    final d = notification.createdAt;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    final period = d.hour < 12 ? 'AM' : 'PM';
    return '${d.day} ${months[d.month - 1]} ${d.year}, $hour12:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = notification.imageUrl != null && notification.imageUrl!.isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          decoration: BoxDecoration(
            color: AppColors.surfaceColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.85,
            ),
            child: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (hasImage) ...[
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: CachedNetworkImage(
                      imageUrl: notification.imageUrl!,
                      width: double.infinity,
                      height: 170,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      notification.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _fullDate,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.tertiaryTextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      notification.body,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.secondaryTextColor,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyNotificationsView extends StatelessWidget {
  const _EmptyNotificationsView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.notifications_none_rounded,
              size: 72,
              color: AppColors.primaryColor.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            const Text(
              'No notifications yet',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.textColor,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Order updates and announcements will appear here.',
              style: TextStyle(color: AppColors.secondaryTextColor),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
