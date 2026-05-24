import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../utils/core/state_views.dart';
import '../../home/screens/home_screen.dart'
    show
        kPageBg,
        kInk,
        kEyebrow,
        kCardBorder,
        kEmeraldDark,
        kMuted,
        ProductRow;
import '../bloc/wishlist_bloc.dart';
import '../bloc/wishlist_event.dart';
import '../bloc/wishlist_state.dart';

class WishlistScreen extends StatefulWidget {
  const WishlistScreen({Key? key}) : super(key: key);

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  @override
  void initState() {
    super.initState();
    context.read<WishlistBloc>().add(const WishlistLoadRequested());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: kInk,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'MY WISHLIST',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: kInk,
            letterSpacing: 2.0,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: kCardBorder),
        ),
      ),
      body: BlocConsumer<WishlistBloc, WishlistState>(
        listenWhen: (p, c) =>
            p.lastActionId != c.lastActionId ||
            (p.errorMessage != c.errorMessage && c.errorMessage != null),
        listener: (context, state) {
          if (state.errorMessage != null) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.errorMessage!),
                  behavior: SnackBarBehavior.floating,
                ),
              );
          } else if (state.lastActionMessage != null) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.lastActionMessage!),
                  duration: const Duration(seconds: 2),
                  behavior: SnackBarBehavior.floating,
                ),
              );
          }
        },
        builder: (context, state) {
          if (state.status == WishlistStatus.loading) {
            return const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 30),
              child: ProductGridShimmer(itemCount: 6),
            );
          }
          if (state.items.isEmpty) {
            return RefreshIndicator(
              color: kEmeraldDark,
              onRefresh: () async => context
                  .read<WishlistBloc>()
                  .add(const WishlistLoadRequested()),
              child: ListView(
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.6,
                    child: const EmptyStateView(
                      icon: Icons.favorite_border_rounded,
                      title: 'No saved items yet',
                      message:
                          'Tap the heart icon on any product to save it here.',
                    ),
                  ),
                ],
              ),
            );
          }
          return RefreshIndicator(
            color: kEmeraldDark,
            onRefresh: () async => context
                .read<WishlistBloc>()
                .add(const WishlistLoadRequested()),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 30),
              itemCount: (state.items.length + 1) ~/ 2,
              itemBuilder: (context, rowIdx) => Padding(
                padding: EdgeInsets.only(top: rowIdx == 0 ? 0 : 16),
                child: ProductRow(
                  left: state.items[rowIdx * 2].product,
                  right: rowIdx * 2 + 1 < state.items.length
                      ? state.items[rowIdx * 2 + 1].product
                      : null,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Header count chip shown next to the title ─────────────────────────────
class _CountChip extends StatelessWidget {
  final int count;
  const _CountChip(this.count);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count saved',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: Color(0xFFEF4444),
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
