import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/order_history_model.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;

/// Screen for rating all products in a completed order.
/// Each product gets a star rating (required) plus optional title and comment.
class RateOrderScreen extends StatefulWidget {
  final OrderHistoryEntry order;

  const RateOrderScreen({super.key, required this.order});

  @override
  State<RateOrderScreen> createState() => _RateOrderScreenState();
}

class _RateOrderScreenState extends State<RateOrderScreen> {
  late final List<_ItemRatingState> _items;
  bool _submitting = false;
  final Map<int, bool> _submitted = {};

  @override
  void initState() {
    super.initState();
    // Collect unique product items (skip null productIds, deduplicate by productId)
    final seen = <int>{};
    _items = widget.order.items
        .where((i) => i.productId != null && seen.add(i.productId!))
        .map((i) => _ItemRatingState(item: i))
        .toList();
    _loadExistingReviews();
  }

  // Fetch the customer's existing reviews and pre-fill any products they've
  // already rated. This lets them update the rating instead of hitting a
  // "already reviewed" error when re-ordering the same product.
  Future<void> _loadExistingReviews() async {
    if (_items.isEmpty) return;
    try {
      final reviews = await ApiService().getCustomerOwnReviews();
      if (!mounted) return;
      var changed = false;
      for (final item in _items) {
        final pid = item.item.productId;
        if (pid == null) continue;
        final review = reviews[pid];
        if (review != null) {
          item.existingReviewId = review.id;
          item.alreadyReviewed = true;
          item.rating = review.rating;
          item.commentController.text = review.comment ?? '';
          changed = true;
        }
      }
      if (changed && mounted) setState(() {});
    } catch (_) {}
  }

  bool get _hasAnyRating => _items.any((s) => s.rating > 0);

  Future<void> _submit() async {
    if (!_hasAnyRating) {
      Fluttertoast.showToast(msg: 'Please rate at least one product.', backgroundColor: AppColors.errorColor, textColor: Colors.white);
      return;
    }
    setState(() => _submitting = true);
    int successCount = 0;
    int skipCount = 0;
    final errors = <String>[];

    for (final state in _items) {
      if (state.rating == 0) continue;
      final productId = state.item.productId!;
      final comment = state.commentController.text.trim().isEmpty
          ? null
          : state.commentController.text.trim();
      try {
        if (state.alreadyReviewed && state.existingReviewId != null) {
          await ApiService().updateProductReview(
            reviewId: state.existingReviewId!,
            rating: state.rating,
            comment: comment,
          );
        } else {
          await ApiService().submitProductReview(
            productId: productId,
            rating: state.rating,
            comment: comment,
          );
        }
        successCount++;
        _submitted[productId] = true;
      } on AlreadyReviewedException {
        skipCount++;
      } catch (e) {
        errors.add(state.item.name);
      }
    }

    if (mounted) setState(() => _submitting = false);

    if (!mounted) return;

    if (errors.isEmpty) {
      final msg = skipCount > 0
          ? 'Thanks! $successCount ${successCount == 1 ? 'review' : 'reviews'} submitted. $skipCount already reviewed.'
          : 'Thanks! Your ${successCount == 1 ? 'review has' : 'reviews have'} been submitted.';
      Fluttertoast.showToast(msg: msg, backgroundColor: AppColors.successColor, textColor: Colors.white);
      Navigator.of(context).pop(true);
    } else {
      Fluttertoast.showToast(
        msg: 'Some reviews failed: ${errors.join(', ')}. Please try again.',
        backgroundColor: AppColors.errorColor,
        textColor: Colors.white,
      );
    }
  }

  @override
  void dispose() {
    for (final s in _items) {
      s.commentController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Rate Your Products',
              style: TextStyle(
                color: AppColors.textColor,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            Text(
              'Order #${widget.order.incrementId}',
              style: const TextStyle(
                color: AppColors.secondaryTextColor,
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
      body: _items.isEmpty
          ? const Center(
              child: Text(
                'No products to review.',
                style: TextStyle(color: AppColors.secondaryTextColor),
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _ProductRatingCard(
                      state: _items[i],
                      onRatingChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                _SubmitBar(
                  enabled: _hasAnyRating && !_submitting,
                  submitting: _submitting,
                  onSubmit: _submit,
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Per-product state
// ---------------------------------------------------------------------------

class _ItemRatingState {
  final OrderHistoryItem item;
  int rating = 0;
  int? existingReviewId;
  bool alreadyReviewed = false;
  final TextEditingController commentController = TextEditingController();

  _ItemRatingState({required this.item});
}

// ---------------------------------------------------------------------------
// Product rating card
// ---------------------------------------------------------------------------

class _ProductRatingCard extends StatefulWidget {
  final _ItemRatingState state;
  final ValueChanged<int> onRatingChanged;

  const _ProductRatingCard({
    required this.state,
    required this.onRatingChanged,
  });

  @override
  State<_ProductRatingCard> createState() => _ProductRatingCardState();
}

class _ProductRatingCardState extends State<_ProductRatingCard> {
  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Product info row
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProductImage(imageUrl: s.item.imageUrl),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.item.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textColor,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Qty: ${s.item.quantity}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.secondaryTextColor,
                        ),
                      ),
                      if (s.alreadyReviewed) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primaryColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Previously reviewed — tap to update',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Star rating row
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.alreadyReviewed ? 'Update Your Rating' : 'Your Rating',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
                const SizedBox(height: 8),
                _StarPicker(
                  rating: s.rating,
                  onChanged: (v) {
                    setState(() => s.rating = v);
                    widget.onRatingChanged(v);
                  },
                ),
                if (s.rating > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    _ratingLabel(s.rating),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _ratingColor(s.rating),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Review comment shown directly once a star rating is selected
          if (s.rating > 0) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: _ReviewTextField(
                controller: s.commentController,
                label: 'Your Review (optional)',
                hint: 'Share your experience with this product…',
                maxLines: 4,
              ),
            ),
          ] else
            const SizedBox(height: 14),
        ],
      ),
    );
  }

  String _ratingLabel(int r) => switch (r) {
        1 => 'Poor',
        2 => 'Fair',
        3 => 'Good',
        4 => 'Very Good',
        5 => 'Excellent',
        _ => '',
      };

  Color _ratingColor(int r) => r >= 4
      ? AppColors.successColor
      : r == 3
          ? AppColors.secondaryColor
          : AppColors.errorColor;
}

// ---------------------------------------------------------------------------
// Star picker widget
// ---------------------------------------------------------------------------

class _StarPicker extends StatelessWidget {
  final int rating;
  final ValueChanged<int> onChanged;

  const _StarPicker({required this.rating, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final filled = i < rating;
        return GestureDetector(
          onTap: () => onChanged(i + 1),
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Icon(
              filled ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 36,
              color: filled ? const Color(0xFFF59E0B) : AppColors.tertiaryTextColor,
            ),
          ),
        );
      }),
    );
  }
}

// ---------------------------------------------------------------------------
// Product image thumbnail
// ---------------------------------------------------------------------------

class _ProductImage extends StatelessWidget {
  final String? imageUrl;
  const _ProductImage({this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 56,
        height: 56,
        child: imageUrl != null
            ? CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                placeholder: (_, __) =>
                    Container(color: AppColors.primaryColor.withValues(alpha: 0.08)),
                errorWidget: (_, __, ___) => _fallback(),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() => Container(
        color: AppColors.primaryColor.withValues(alpha: 0.08),
        child: const Icon(
          Icons.shopping_bag_outlined,
          color: AppColors.primaryColor,
          size: 24,
        ),
      );
}

// ---------------------------------------------------------------------------
// Reusable text field for review title / comment
// ---------------------------------------------------------------------------

class _ReviewTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final int maxLines;

  const _ReviewTextField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.secondaryTextColor,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: maxLines,
          minLines: 1,
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.textColor,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              fontSize: 13,
              color: AppColors.tertiaryTextColor,
            ),
            filled: true,
            fillColor: kPageBg,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.dividerColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.dividerColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:
                  const BorderSide(color: AppColors.primaryColor, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Submit button bar
// ---------------------------------------------------------------------------

class _SubmitBar extends StatelessWidget {
  final bool enabled;
  final bool submitting;
  final VoidCallback onSubmit;

  const _SubmitBar({
    required this.enabled,
    required this.submitting,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: Material(
          color: enabled ? AppColors.textColor : AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: enabled ? onSubmit : null,
            child: Center(
              child: submitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.rate_review_outlined,
                          size: 18,
                          color: enabled
                              ? Colors.white
                              : AppColors.tertiaryTextColor,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Submit Reviews',
                          style: TextStyle(
                            color: enabled
                                ? Colors.white
                                : AppColors.tertiaryTextColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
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
