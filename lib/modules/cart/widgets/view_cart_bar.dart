import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../utils/theme/app_colors.dart';
import '../bloc/cart_bloc.dart';
import '../bloc/cart_event.dart';
import '../bloc/cart_state.dart';
import '../screens/cart_screen.dart';

/// Compact "View cart" pill modelled after Blinkit's bottom shortcut:
/// circular cart icon on the left, two-line label, chevron on the right.
/// Hides itself when the cart is empty.
class ViewCartBar extends StatelessWidget {
  const ViewCartBar({Key? key}) : super(key: key);

  void _openCart(BuildContext context) {
    context.read<CartBloc>().add(const CartLoadRequested());
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const Scaffold(
          backgroundColor: AppColors.backgroundColor,
          body: CartScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CartBloc, CartState>(
      buildWhen: (p, c) => p.itemCount != c.itemCount,
      builder: (context, state) {
        final count = state.itemCount;
        if (count <= 0) return const SizedBox.shrink();
        final itemLabel = '$count ${count == 1 ? 'item' : 'items'}';

        return Material(
          color: AppColors.textColor,
          borderRadius: BorderRadius.circular(28),
          elevation: 6,
          shadowColor: Colors.black.withValues(alpha: 0.25),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () => _openCart(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.shopping_cart_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'View cart',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        itemLabel,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
