import 'package:flutter/material.dart';

import '../../../data/models/checkout_models.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show HomeScreen, kPageBg;

/// Shown after a successful checkout. Displays the order increment id and
/// gives the user a single button back to the home screen. The cart has
/// already been cleared by the checkout bloc's listener before we land here.
///
/// [orders] normally has one entry. A cart mixing regular and preorder items
/// places two independent orders (see CheckoutService.CreateOrderFromCartAsync
/// on the backend) — in that case both are shown as separate, unlinked cards
/// under one shared heading.
class OrderSuccessScreen extends StatelessWidget {
  final List<PlacedOrder> orders;
  const OrderSuccessScreen({super.key, required this.orders});

  @override
  Widget build(BuildContext context) {
    final first = orders.isNotEmpty ? orders.first : null;
    return Scaffold(
      backgroundColor: kPageBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: AppColors.successColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.check_circle,
                  color: AppColors.successColor,
                  size: 64,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Order Placed!',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                first?.message ?? 'Thank you for your purchase.',
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.secondaryTextColor,
                ),
                textAlign: TextAlign.center,
              ),
              if (orders.isNotEmpty) ...[
                const SizedBox(height: 24),
                ...orders.map((o) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _OrderIdCard(order: o),
                    )),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                        builder: (_) => const HomeScreen()),
                    (route) => false,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Continue Shopping',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderIdCard extends StatelessWidget {
  final PlacedOrder order;
  const _OrderIdCard({required this.order});

  @override
  Widget build(BuildContext context) {
    if (order.incrementId == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        children: [
          Text(
            order.isPreorder ? 'Preorder ID' : 'Order ID',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.secondaryTextColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '#${order.incrementId}',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.textColor,
            ),
          ),
        ],
      ),
    );
  }
}
