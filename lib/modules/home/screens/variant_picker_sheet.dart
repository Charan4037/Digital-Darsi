import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/cart_model.dart';
import '../../../data/models/product_details_model.dart';
import '../../../data/models/product_model.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/core/variant_quantity.dart';
import '../../../utils/theme/app_colors.dart';
import '../../cart/bloc/cart_bloc.dart';
import '../../cart/bloc/cart_event.dart';
import 'home_screen.dart' show kEmerald;

/// Modal bottom sheet that lets a user pick a variant of a configurable
/// product without opening the full details screen. Pushed from product
/// cards (home grid, category screen, etc.) when [ProductModel.hasVariants]
/// is true.
///
/// Lifecycle: opens with the card's existing preview (image + name + base
/// price visible immediately), fetches the full product detail in the
/// background to populate the variant chips with their child productIds and
/// prices, and dismisses on a successful add-to-cart.
class VariantPickerSheet extends StatefulWidget {
  final ProductModel preview;

  const VariantPickerSheet({Key? key, required this.preview}) : super(key: key);

  /// Convenience helper so callers don't have to remember the modal config.
  static Future<void> show(BuildContext context, ProductModel preview) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => VariantPickerSheet(preview: preview),
    );
  }

  @override
  State<VariantPickerSheet> createState() => _VariantPickerSheetState();
}

class _VariantPickerSheetState extends State<VariantPickerSheet> {
  final ApiService _api = ApiService();

  ProductDetailsModel? _details;
  String? _error;
  bool _loading = true;
  int? _selectedIndex;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Backend exposes the rich-variants payload only on /api/v1/products/{urlKey}
      // — fall back to the SKU as a slug when the listing didn't ship one
      // (matches the rest of the app's lookup convention).
      final key =
          (widget.preview.urlKey != null && widget.preview.urlKey!.isNotEmpty)
          ? widget.preview.urlKey!
          : widget.preview.sku;
      if (key.isEmpty) {
        throw Exception('Product key missing');
      }
      final details = await _api.getProductDetails(key);
      if (!mounted) return;
      setState(() {
        _details = details;
        _loading = false;
        // Auto-select the smallest in-stock variant (e.g. 500g over 1kg) so
        // the user can add with a single tap when they don't care to choose.
        if (_sortedVariations.isNotEmpty) {
          _selectedIndex = defaultVariantIndex(_sortedVariations);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  // Reordered so the smallest quantity (e.g. 500g) shows first, ahead of
  // 1kg, regardless of the order the backend returned them in.
  List<ProductVariation> get _sortedVariations =>
      sortedBySmallestFirst(_details?.variations ?? const []);

  ProductVariation? get _selectedVariation {
    final i = _selectedIndex;
    final list = _sortedVariations;
    if (i == null || i < 0 || i >= list.length) return null;
    return list[i];
  }

  double get _displayPrice {
    final variant = _selectedVariation;
    final variantPrice = variant?.effectivePrice;
    if (variantPrice != null && variantPrice > 0) return variantPrice;
    return _details?.effectivePrice ?? widget.preview.effectivePrice;
  }

  int get _addToCartProductId =>
      _selectedVariation?.productId ?? _details?.id ?? widget.preview.id;

  int get _addToCartQuantity =>
      _selectedVariation?.minQty ?? _details?.minQty ?? widget.preview.minQty;

  /// Prefer the freshly-loaded detail's preorder status once available;
  /// fall back to the card's preview so the sheet doesn't flash "ADD TO
  /// CART" then swap to "PREORDER" once the fetch completes.
  bool get _isPreorder => _details?.isPreorder ?? widget.preview.isPreorder;

  bool get _addEnabled {
    if (_loading || _error != null) return false;
    final details = _details;
    if (details == null) return false;
    if (!details.inStock) return false;
    final variant = _selectedVariation;
    if (variant != null && !variant.inStock) return false;
    return true;
  }

  void _onAdd() {
    final variant = _selectedVariation;
    // Carry the chosen attributes (and SKU when known) into the cart event.
    // The backend's add-to-cart response often omits these, so without this
    // hint the cart row can't tell the user *which* SKU/variant they chose
    // — even configurable products with a single variant.
    final selected = <CartItemOption>[];
    if (variant != null) {
      final label = variant.label.isNotEmpty ? variant.label : 'Option';
      final value = variant.value.isNotEmpty ? variant.value : variant.label;
      if (value.isNotEmpty) {
        selected.add(CartItemOption(label: label, value: value));
      }
    }
    context.read<CartBloc>().add(
      CartItemAdded(
        productId: _addToCartProductId,
        quantity: _addToCartQuantity,
        selectedOptions: selected,
      ),
    );
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * 0.8),
        child: Material(
          color: AppColors.surfaceColor,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildHandle(),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHeader(),
                        const SizedBox(height: 20),
                        _buildBody(),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
                _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHandle() {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Container(
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.dividerColor,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final preview = widget.preview;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.all(6),
          child: preview.baseImage != null
              ? CachedNetworkImage(
                  imageUrl: preview.baseImage!,
                  fit: BoxFit.contain,
                  errorWidget: (_, __, ___) => const Icon(
                    Icons.image_outlined,
                    color: AppColors.tertiaryTextColor,
                  ),
                )
              : const Icon(
                  Icons.image_outlined,
                  color: AppColors.tertiaryTextColor,
                ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                preview.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textColor,
                  letterSpacing: -0.2,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose a variant',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondaryTextColor.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded, color: AppColors.textColor),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.tertiaryTextColor,
            ),
          ),
        ),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: ErrorStateView(
          message: 'We couldn\'t load this product.',
          onRetry: _loadDetails,
        ),
      );
    }

    final variations = _sortedVariations;
    if (variations.isEmpty) {
      // Edge case: backend said hasVariants but the detail came back empty.
      // Render an empty-state with an enabled add (which falls back to the
      // parent product) so the user isn't stuck.
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'No variants available — adding the standard option.',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.secondaryTextColor,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(variations.length, (i) {
        final v = variations[i];
        final selected = i == _selectedIndex;
        final disabled = !v.inStock;
        final priceLabel =
            v.formattedPrice ??
            (v.effectivePrice != null ? formatInr(v.effectivePrice!) : null);

        final bgColor = selected
            ? AppColors.textColor
            : disabled
            ? AppColors.surfaceMuted
            : AppColors.surfaceColor;
        final fgColor = selected
            ? Colors.white
            : disabled
            ? AppColors.tertiaryTextColor
            : AppColors.textColor;
        final borderColor = selected
            ? AppColors.textColor
            : AppColors.dividerColor;

        return Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: disabled ? null : () => setState(() => _selectedIndex = i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border.all(color: borderColor, width: 1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text(
                      v.value.isEmpty ? v.label : v.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: fgColor,
                        letterSpacing: -0.1,
                        decoration: disabled
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                      ),
                    ),
                  ),
                  if (priceLabel != null && priceLabel.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      priceLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? Colors.white.withValues(alpha: 0.85)
                            : AppColors.secondaryTextColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildFooter() {
    final disabled = !_addEnabled;
    final qty = _addToCartQuantity;
    final priceText = _loading ? '—' : formatInr(_displayPrice * qty);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.dividerColor, width: 0.6),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  qty > 1 ? 'Total (Qty: $qty)' : 'Total',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.secondaryTextColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  priceText,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textColor,
                    letterSpacing: -0.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: SizedBox(
              height: 48,
              child: Material(
                color: disabled
                    ? AppColors.surfaceMuted
                    : (_isPreorder ? kEmerald : AppColors.textColor),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: disabled ? null : _onAdd,
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isPreorder
                              ? Icons.event_available_rounded
                              : Icons.add_shopping_cart_rounded,
                          size: 18,
                          color: disabled
                              ? AppColors.tertiaryTextColor
                              : Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isPreorder ? 'PREORDER' : 'ADD TO CART',
                          style: TextStyle(
                            color: disabled
                                ? AppColors.tertiaryTextColor
                                : Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
