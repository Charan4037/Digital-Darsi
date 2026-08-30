import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/cart_model.dart';
import '../../../data/models/product_details_model.dart';
import '../../../data/models/product_model.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/core/variant_quantity.dart';
import '../../../utils/theme/app_colors.dart';
import 'home_screen.dart' show kPageBg, kEmerald, kEmeraldDark, kEmeraldLight;
import 'vendor_store_screen.dart';
import '../../cart/bloc/cart_bloc.dart';
import '../../cart/bloc/cart_event.dart';
import '../../cart/bloc/cart_state.dart';

/// Product detail page. Fed by `GET /api/v1/products/{urlKey}` — we hit that
/// endpoint on first build and cache the result in state. The list row already
/// has basic fields (name, price, base image), so we pass those in as a
/// [preview] placeholder for the header while the detail request is in flight.
class ProductDetailsScreen extends StatefulWidget {
  final String urlKey;
  final ProductModel? preview;
  final Color? themeColor;

  const ProductDetailsScreen({
    Key? key,
    required this.urlKey,
    this.preview,
    this.themeColor,
  }) : super(key: key);

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  late Future<ProductDetailsModel> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService().getProductDetails(widget.urlKey);
  }

  void _reload() {
    setState(() {
      _future = ApiService().getProductDetails(widget.urlKey);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: BlocListener<CartBloc, CartState>(
        listenWhen: (p, c) =>
            p.errorMessage != c.errorMessage && c.errorMessage != null,
        listener: (context, state) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(state.errorMessage ?? 'Something went wrong'),
                backgroundColor: AppColors.errorColor,
                behavior: SnackBarBehavior.floating,
              ),
            );
        },
        child: Scaffold(
          backgroundColor: kPageBg,
          body: SafeArea(
            child: FutureBuilder<ProductDetailsModel>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return _LoadingView(preview: widget.preview);
                }
                if (snapshot.hasError) {
                  return Column(
                    children: [
                      _BackBar(title: widget.preview?.name ?? 'Product'),
                      Expanded(
                        child: ErrorStateView(
                          message: 'We couldn\'t load this product.',
                          onRetry: _reload,
                        ),
                      ),
                    ],
                  );
                }
                final product = snapshot.data!;
                final resolvedColor =
                    widget.themeColor ??
                    CategoryTheme.forUrl(
                      widget.preview?.baseImage ?? product.baseImage,
                    ).primary;
                return _DetailsView(
                  product: product,
                  themeColor: resolvedColor,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailsView extends StatefulWidget {
  final ProductDetailsModel product;
  final Color themeColor;
  const _DetailsView({
    Key? key,
    required this.product,
    required this.themeColor,
  }) : super(key: key);

  @override
  State<_DetailsView> createState() => _DetailsViewState();
}

class _DetailsViewState extends State<_DetailsView> {
  late final PageController _pageController;
  int _currentImage = 0;
  int? _selectedVariationIndex;
  late final List<ProductVariation> _allVariations;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();

    // The backend's `variations` array already lists every purchasable
    // option (each with its own productId/price) — no need to synthesize a
    // separate "parent" chip, which used to just duplicate whichever real
    // variation matched the parent's own seeded name/price. Reorder so the
    // smallest quantity (e.g. 500g) shows first, ahead of 1kg, regardless of
    // the order the backend returned them in.
    _allVariations = sortedBySmallestFirst(widget.product.variations);

    if (_allVariations.isNotEmpty) {
      // Pre-select the smallest in-stock option (e.g. 500g over 1kg) rather
      // than whatever order the backend happens to list them in.
      _selectedVariationIndex = defaultVariantIndex(_allVariations);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  ProductVariation? get _selectedVariation {
    final i = _selectedVariationIndex;
    if (i == null) return null;
    if (i < 0 || i >= _allVariations.length) return null;
    return _allVariations[i];
  }

  /// Price the user is actually paying right now — picks the selected
  /// variant's price when available, otherwise the parent product price.
  double get _displayPrice {
    final variant = _selectedVariation;
    final variantPrice = variant?.effectivePrice;
    if (variantPrice != null && variantPrice > 0) return variantPrice;
    return widget.product.effectivePrice;
  }

  /// Product id we send to the cart endpoint. Falls back to the parent id
  /// when the backend didn't ship a per-variant id.
  int get _addToCartProductId =>
      _selectedVariation?.productId ?? widget.product.id;

  bool get _addToCartEnabled {
    if (!widget.product.inStock) return false;
    final variant = _selectedVariation;
    if (variant != null && !variant.inStock) return false;
    return true;
  }

  void _shareProduct() {
    final product = widget.product;
    final urlKey = product.urlKey ?? '';
    final price = formatInr(_displayPrice);
    final text = StringBuffer();
    text.write('Check out *${product.name}* on DarsiOnlineStore!\n');
    text.write('Price: $price\n');
    if ((product.shortDescription ?? '').isNotEmpty) {
      final desc = _stripHtml(product.shortDescription!);
      if (desc.isNotEmpty) text.write('\n$desc\n');
    }
    if (urlKey.isNotEmpty) {
      text.write('\nhttps://digital-darsi-prod.web.app/product/$urlKey');
    }
    Share.share(text.toString());
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final gallery = product.gallery;
    // Same variant-aware fallback as _displayPrice/_PriceAndCartRow — the
    // ribbon must reflect whichever variant is actually selected, not
    // always the parent product's own discount.
    final variant = _selectedVariation;
    final usingVariantPricing = variant != null && variant.price != null;
    final displayDiscountPercent = usingVariantPricing
        ? variant.discountPercent
        : product.discountPercent;
    final hasDiscount = displayDiscountPercent > 0;

    return Column(
      children: [
        _BackBar(title: product.name),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Gallery(
                  gallery: gallery,
                  controller: _pageController,
                  currentIndex: _currentImage,
                  onPageChanged: (i) => setState(() => _currentImage = i),
                  discountPercent: hasDiscount ? displayDiscountPercent : null,
                  inStock: product.inStock,
                  themeColor: widget.themeColor,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _RatingChip(
                        rating: product.averageRating,
                        reviewsCount: product.reviewsCount,
                      ),
                      const SizedBox(height: 12),
                      if ((product.vendorName ?? '').isNotEmpty) ...[
                        InkWell(
                          onTap: product.vendorId != null
                              ? () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => VendorStoreScreen(
                                      vendorId: product.vendorId!,
                                      vendorName: product.vendorName!,
                                      accentColor:
                                          widget.themeColor ?? kEmerald,
                                    ),
                                  ),
                                )
                              : null,
                          borderRadius: BorderRadius.circular(6),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.storefront_outlined,
                                size: 14,
                                color: AppColors.secondaryTextColor,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  'Sold by ${product.vendorName}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.secondaryTextColor,
                                    decoration: product.vendorId != null
                                        ? TextDecoration.underline
                                        : null,
                                    decorationColor:
                                        AppColors.secondaryTextColor,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        product.name,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textColor,
                          height: 1.25,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if (_allVariations.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _VariationsPicker(
                          variations: _allVariations,
                          selectedIndex: _selectedVariationIndex,
                          onSelected: (i) =>
                              setState(() => _selectedVariationIndex = i),
                        ),
                      ],
                      if ((product.shortDescription ?? '').isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text.rich(
                          TextSpan(
                            children: _htmlToSpans(
                              product.shortDescription!,
                              const TextStyle(
                                fontSize: 13.5,
                                color: AppColors.secondaryTextColor,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      _PriceAndCartRow(
                        product: product,
                        displayPrice: _displayPrice,
                        themeColor: widget.themeColor,
                        addToCartProductId: _addToCartProductId,
                        enabled: _addToCartEnabled,
                        selectedVariation: _selectedVariation,
                      ),
                      if (product.isPreorder) ...[
                        const SizedBox(height: 14),
                        _PreorderInfoBanner(product: product),
                      ],
                      const SizedBox(height: 20),
                      _SectionDivider(),
                      if ((product.description ?? '').isNotEmpty) ...[
                        const SizedBox(height: 18),
                        const Text(
                          'Description',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textColor,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text.rich(
                          TextSpan(
                            children: _htmlToSpans(
                              product.description!,
                              const TextStyle(
                                fontSize: 13.5,
                                color: AppColors.secondaryTextColor,
                                height: 1.55,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (product.specs.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        _SectionDivider(),
                        const SizedBox(height: 18),
                        const Text(
                          'Specifications',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textColor,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _SpecsTable(specs: product.specs),
                      ],
                      if (product.reviews.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        _SectionDivider(),
                        const SizedBox(height: 18),
                        _ReviewsSectionHeader(product: product),
                        const SizedBox(height: 12),
                        ...product.reviews
                            .take(5)
                            .map((r) => _ReviewTile(review: r)),
                      ],
                      if (product.relatedProducts.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        _SectionDivider(),
                        const SizedBox(height: 18),
                        const Text(
                          'You may also like',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textColor,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _RelatedList(items: product.relatedProducts),
                      ],
                      if (product.vendorId != null &&
                          (product.vendorName ?? '').isNotEmpty) ...[
                        const SizedBox(height: 22),
                        _SectionDivider(),
                        const SizedBox(height: 18),
                        _VendorStoreBanner(
                          vendorId: product.vendorId!,
                          vendorName: product.vendorName!,
                          themeColor: widget.themeColor ?? kEmerald,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _VariationsPicker extends StatelessWidget {
  final List<ProductVariation> variations;
  final int? selectedIndex;
  final ValueChanged<int> onSelected;

  const _VariationsPicker({
    Key? key,
    required this.variations,
    required this.selectedIndex,
    required this.onSelected,
  }) : super(key: key);

  /// Picks the chip caption. If a value contains the embedded price-bracket
  /// pattern the backend sometimes sends (e.g. `[500g - ₹17.00]`), we trim
  /// off the brackets/price so the chip just shows the option ("500g") and
  /// the price floats out into a small caption below.
  ({String value, String? embeddedPrice}) _splitValue(String raw) {
    final match = RegExp(
      r'^\[\s*(.+?)\s*-\s*(.+?)\s*\]$',
    ).firstMatch(raw.trim());
    if (match != null) {
      return (value: match.group(1) ?? raw, embeddedPrice: match.group(2));
    }
    return (value: raw, embeddedPrice: null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Variants',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.textColor,
            letterSpacing: -0.1,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(variations.length, (i) {
            final v = variations[i];
            final selected = i == selectedIndex;
            final disabled = !v.inStock;
            final parts = _splitValue(v.value);
            final priceLabel =
                v.formattedPrice ??
                (v.effectivePrice != null
                    ? formatInr(v.effectivePrice!)
                    : parts.embeddedPrice);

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
                onTap: disabled ? null : () => onSelected(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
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
                          parts.value.isEmpty ? v.label : parts.value,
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
        ),
      ],
    );
  }
}

/// Renders the scraper's product-description HTML (a known, bounded set of
/// tags — div/p/ul/li/br/strong/b) as styled spans instead of flattening it
/// to plain text. `_stripHtml` (below) collapses every tag AND every
/// whitespace run to a single space, which destroys paragraph breaks and
/// bold section headers alike, turning a structured description into one
/// unreadable blob. This keeps line breaks and bold emphasis without
/// pulling in a full HTML-rendering package for a small, known tag set.
List<InlineSpan> _htmlToSpans(String html, TextStyle baseStyle) {
  if (html.isEmpty) return [TextSpan(text: html, style: baseStyle)];

  var text = html
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n• ')
      .replaceAll(
        RegExp(r'</(p|div|li|ul|ol|h[1-6])>', caseSensitive: false),
        '\n',
      )
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');

  final boldStyle = baseStyle.copyWith(fontWeight: FontWeight.w700);
  final spans = <InlineSpan>[];
  final tagPattern = RegExp(r'<(/?)(strong|b)\s*>', caseSensitive: false);
  var lastEnd = 0;
  var bold = false;

  void addSpan(String raw) {
    final cleaned = _decodeAndCollapse(raw);
    if (cleaned.isNotEmpty) {
      spans.add(TextSpan(text: cleaned, style: bold ? boldStyle : baseStyle));
    }
  }

  for (final match in tagPattern.allMatches(text)) {
    addSpan(text.substring(lastEnd, match.start));
    bold = match.group(1) != '/';
    lastEnd = match.end;
  }
  addSpan(text.substring(lastEnd));

  return spans.isEmpty ? [TextSpan(text: '', style: baseStyle)] : spans;
}

/// Strips any remaining (non-strong/b) tags, decodes entities, and collapses
/// runs of spaces/tabs and excess blank lines. Deliberately does NOT trim()
/// — this runs per-chunk between bold/non-bold boundaries in [_htmlToSpans],
/// and trimming a chunk's edges would eat the space between e.g. "...text "
/// and "<strong>Bold</strong>", jamming the words together.
String _decodeAndCollapse(String input) {
  final noTags = input.replaceAll(RegExp(r'<[^>]*>'), '');
  final decoded = noTags
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"');
  return decoded
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
}

String _stripHtml(String input) {
  if (input.isEmpty) return input;
  final noTags = input.replaceAll(RegExp(r'<[^>]*>'), ' ');
  final decoded = noTags
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"');
  return decoded.replaceAll(RegExp(r'\s+'), ' ').trim();
}

class _BackBar extends StatelessWidget {
  final String title;
  final VoidCallback? onShare;
  const _BackBar({Key? key, required this.title, this.onShare})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: AppColors.textColor,
            ),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surfaceColor,
              shape: const CircleBorder(),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textColor,
                letterSpacing: -0.2,
              ),
            ),
          ),
          if (onShare != null) ...[
            const SizedBox(width: 6),
            IconButton(
              onPressed: onShare,
              icon: const Icon(
                Icons.share_outlined,
                color: AppColors.textColor,
              ),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceColor,
                shape: const CircleBorder(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Gallery extends StatelessWidget {
  final List<String> gallery;
  final PageController controller;
  final int currentIndex;
  final ValueChanged<int> onPageChanged;
  final int? discountPercent;
  final bool inStock;
  final Color themeColor;

  const _Gallery({
    Key? key,
    required this.gallery,
    required this.controller,
    required this.currentIndex,
    required this.onPageChanged,
    required this.discountPercent,
    required this.inStock,
    required this.themeColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.05,
      child: Container(
        margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(24),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (gallery.isEmpty)
              const Center(
                child: Icon(
                  Icons.image_outlined,
                  size: 48,
                  color: AppColors.tertiaryTextColor,
                ),
              )
            else
              PageView.builder(
                controller: controller,
                onPageChanged: onPageChanged,
                itemCount: gallery.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.all(24),
                  child: CachedNetworkImage(
                    imageUrl: gallery[i],
                    fit: BoxFit.contain,
                    placeholder: (_, __) => const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.tertiaryTextColor,
                        ),
                      ),
                    ),
                    errorWidget: (_, __, ___) => const Icon(
                      Icons.broken_image_outlined,
                      size: 40,
                      color: AppColors.tertiaryTextColor,
                    ),
                  ),
                ),
              ),
            if (discountPercent != null && discountPercent! > 0)
              Positioned(
                top: 14,
                left: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: themeColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '-$discountPercent%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            if (!inStock)
              Positioned.fill(
                child: Container(
                  color: Colors.white.withValues(alpha: 0.75),
                  alignment: Alignment.center,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.textColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'OUT OF STOCK',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ),
            if (gallery.length > 1)
              Positioned(
                bottom: 14,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(gallery.length, (i) {
                    final active = i == currentIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: active
                            ? AppColors.textColor
                            : AppColors.tertiaryTextColor.withValues(
                                alpha: 0.6,
                              ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RatingChip extends StatelessWidget {
  final double rating;
  final int reviewsCount;
  const _RatingChip({
    Key? key,
    required this.rating,
    required this.reviewsCount,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final hasRating = rating > 0 && reviewsCount > 0;
    return Row(
      children: [
        if (hasRating) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.successColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 13,
                  color: AppColors.successColor,
                ),
                const SizedBox(width: 3),
                Text(
                  rating.toStringAsFixed(1),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.successColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            reviewsCount > 0
                ? '$reviewsCount ${reviewsCount == 1 ? 'rating' : 'ratings'}'
                : 'No ratings yet',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.secondaryTextColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

/// Explains what "preorder" means for this specific product, shown right
/// under the PREORDER button — the button alone tells a customer what to
/// tap, not why the label is different from every other product's "Add to
/// Cart", so this fills that gap with the actual window/notice/slot count
/// this item's rule carries instead of generic copy.
class _PreorderInfoBanner extends StatelessWidget {
  final ProductDetailsModel product;
  const _PreorderInfoBanner({required this.product});

  @override
  Widget build(BuildContext context) {
    final windowDays = product.preorderWindowDays;
    final minLeadHours = product.preorderMinLeadHours;
    final slotsCount = product.preorderSlotsCount;

    final parts = <String>[
      'This item ships on a preorder schedule — it isn\'t delivered '
          'immediately like a regular order.',
      'After you add it to your cart, you\'ll pick a delivery date '
          '(within the next $windowDays day${windowDays == 1 ? '' : 's'})'
          '${slotsCount > 0 ? ' and a delivery time slot' : ''} before checkout.',
      if (minLeadHours > 0)
        'Slots need at least $minLeadHours hour${minLeadHours == 1 ? '' : 's'} '
            'notice, so very last-minute times may not be available.',
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kEmeraldLight.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kEmerald.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.event_available_rounded,
            size: 18,
            color: kEmeraldDark,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Preorder item',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: kEmeraldDark,
                    letterSpacing: 0.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  parts.join(' '),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.secondaryTextColor,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceAndCartRow extends StatelessWidget {
  final ProductDetailsModel product;
  final double displayPrice;
  final Color themeColor;
  final int addToCartProductId;
  final bool enabled;
  final ProductVariation? selectedVariation;

  const _PriceAndCartRow({
    Key? key,
    required this.product,
    required this.displayPrice,
    required this.themeColor,
    required this.addToCartProductId,
    required this.enabled,
    this.selectedVariation,
  }) : super(key: key);

  void _onAdd(BuildContext context) {
    final selected = <CartItemOption>[];
    final v = selectedVariation;
    // The "Default" entry is a synthetic stand-in for the parent product
    // itself (see _DetailsViewState.initState), not a real chosen
    // attribute — recording it as a CartItemOption would render a
    // "PRODUCT NAME · DEFAULT" chip in the cart for something that was
    // never actually a variant choice.
    if (v != null && v.productId != product.id) {
      final label = v.label.isNotEmpty ? v.label : 'Option';
      final value = v.value.isNotEmpty ? v.value : v.label;
      if (value.isNotEmpty) {
        selected.add(CartItemOption(label: label, value: value));
      }
    }
    context.read<CartBloc>().add(
      CartItemAdded(
        productId: addToCartProductId,
        quantity: v?.minQty ?? product.minQty,
        selectedOptions: selected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Discount info must come from whatever is actually selected — a
    // variant has its own price/specialPrice, unrelated to the parent
    // product's. Comparing displayPrice against product.effectivePrice (the
    // old check) only matched when the selected variant happened to equal
    // the parent's own price, so every other variant silently lost its
    // "% OFF" badge and struck-through MRP even when it had a real discount.
    final variant = selectedVariation;
    final usingVariantPricing = variant != null && variant.price != null;
    final oldPrice = usingVariantPricing ? variant.oldPrice : product.oldPrice;
    final discountPercent = usingVariantPricing
        ? variant.discountPercent
        : product.discountPercent;
    final showDiscount = oldPrice != null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Price on the left
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showDiscount) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: themeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$discountPercent% OFF',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: themeColor,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatInr(displayPrice),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textColor,
                      letterSpacing: -0.6,
                    ),
                  ),
                  if (showDiscount) ...[
                    const SizedBox(width: 8),
                    Text(
                      formatInr(oldPrice),
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.tertiaryTextColor,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: AppColors.tertiaryTextColor,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        // Cart button / stepper on the right
        SizedBox(
          width: 148,
          child: BlocBuilder<CartBloc, CartState>(
            buildWhen: (p, c) {
              final prevItem = _findCartItem(p.cart, addToCartProductId);
              final currItem = _findCartItem(c.cart, addToCartProductId);
              final prevQty = prevItem?.quantity ?? 0;
              final currQty = currItem?.quantity ?? 0;
              final wasAdding = p.addingProductId == addToCartProductId;
              final isAdding = c.addingProductId == addToCartProductId;
              return prevQty != currQty ||
                  prevItem?.id != currItem?.id ||
                  wasAdding != isAdding;
            },
            builder: (context, state) {
              final item = _findCartItem(state.cart, addToCartProductId);
              final isAdding = state.addingProductId == addToCartProductId;
              if (item != null && !isAdding) {
                return _BottomQuantityStepper(item: item);
              }
              final disabled = !enabled || isAdding;
              // Preorder gates the whole product (all its variants), same as
              // the storefront grid — reflects ProductDetailsModel.isPreorder
              // resolved once for this product on the details API call.
              final isPreorder = product.isPreorder;
              final buttonColor = disabled
                  ? AppColors.surfaceMuted
                  : (isPreorder ? kEmerald : AppColors.textColor);
              return SizedBox(
                height: 52,
                child: Material(
                  color: buttonColor,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: disabled ? null : () => _onAdd(context),
                    child: Center(
                      child: isAdding
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isPreorder
                                      ? Icons.event_available_rounded
                                      : Icons.add_shopping_cart_rounded,
                                  size: 16,
                                  color: disabled
                                      ? AppColors.tertiaryTextColor
                                      : Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  !enabled
                                      ? 'Unavailable'
                                      : isPreorder
                                      ? 'Preorder'
                                      : (selectedVariation?.minQty ??
                                                product.minQty) >
                                            1
                                      ? 'Add ${selectedVariation?.minQty ?? product.minQty}'
                                      : 'Add to Cart',
                                  style: TextStyle(
                                    color: disabled
                                        ? AppColors.tertiaryTextColor
                                        : Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SectionDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Divider(
      height: 1,
      thickness: 1,
      color: AppColors.dividerColor,
    );
  }
}

/// Closing CTA on the product page — a second, more explicit way to reach
/// the vendor's store beyond the small "Sold by …" line up in the header,
/// so a user who scrolled straight to the bottom (past specs/reviews/
/// related products) still has an obvious way to browse everything else
/// this seller has. Navigates to the exact same [VendorStoreScreen] as the
/// header link — same destination, just a second, easier-to-notice entry
/// point.
class _VendorStoreBanner extends StatelessWidget {
  final int vendorId;
  final String vendorName;
  final Color themeColor;

  const _VendorStoreBanner({
    required this.vendorId,
    required this.vendorName,
    required this.themeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: themeColor.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => VendorStoreScreen(
              vendorId: vendorId,
              vendorName: vendorName,
              accentColor: themeColor,
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: themeColor.withValues(alpha: 0.18)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: themeColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.storefront_rounded,
                  size: 18,
                  color: themeColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'View all products from $vendorName',
                  // No maxLines/ellipsis — the vendor name should always be
                  // fully readable here, even if it wraps to a second line.
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textColor,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 20, color: themeColor),
            ],
          ),
        ),
      ),
    );
  }
}

/// Renders the product specification table as alternating key/value rows.
class _SpecsTable extends StatelessWidget {
  final List<ProductSpec> specs;
  const _SpecsTable({Key? key, required this.specs}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.dividerColor),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: List.generate(specs.length, (i) {
          final s = specs[i];
          return Container(
            color: i.isEven ? AppColors.dividerColor.withOpacity(0.25) : null,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    s.name,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 6,
                  child: Text(
                    s.value,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.secondaryTextColor,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _ReviewsSectionHeader extends StatelessWidget {
  final ProductDetailsModel product;
  const _ReviewsSectionHeader({Key? key, required this.product})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    final reviews = product.reviews;
    final count = product.reviewsCount;
    final avg = product.averageRating;

    // Count per star (1-5)
    final dist = List.filled(5, 0);
    for (final r in reviews) {
      final star = r.rating.round().clamp(1, 5);
      dist[star - 1]++;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left: average + title
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ratings & Reviews',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.textColor,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              avg.toStringAsFixed(1),
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                color: AppColors.textColor,
                letterSpacing: -1,
              ),
            ),
            Row(
              children: List.generate(5, (i) {
                final filled = i < avg.round();
                return Icon(
                  filled ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 14,
                  color: filled
                      ? const Color(0xFFF59E0B)
                      : AppColors.tertiaryTextColor,
                );
              }),
            ),
            const SizedBox(height: 2),
            Text(
              '$count ${count == 1 ? 'rating' : 'ratings'}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.secondaryTextColor,
              ),
            ),
          ],
        ),
        const SizedBox(width: 20),
        // Right: distribution bars
        Expanded(
          child: Column(
            children: List.generate(5, (i) {
              final star = 5 - i;
              final barCount = dist[star - 1];
              final fraction = count > 0 ? barCount / count : 0.0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Text(
                      '$star',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryTextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.star_rounded,
                      size: 11,
                      color: Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: fraction,
                          minHeight: 6,
                          backgroundColor: AppColors.dividerColor,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFFF59E0B),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 22,
                      child: Text(
                        '$barCount',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryTextColor,
                        ),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final ProductReviewModel review;
  const _ReviewTile({Key? key, required this.review}) : super(key: key);

  String _fmtDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final starCount = review.rating.round().clamp(1, 5);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.name ?? 'Anonymous',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textColor,
                      ),
                    ),
                    if (review.createdAt != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        _fmtDate(review.createdAt!),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.tertiaryTextColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Star row
              Row(
                children: List.generate(
                  5,
                  (i) => Icon(
                    i < starCount
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 14,
                    color: i < starCount
                        ? const Color(0xFFF59E0B)
                        : AppColors.tertiaryTextColor,
                  ),
                ),
              ),
            ],
          ),
          if ((review.title ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              review.title!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textColor,
              ),
            ),
          ],
          if ((review.comment ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              _stripHtml(review.comment!),
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.secondaryTextColor,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RelatedList extends StatelessWidget {
  final List<RelatedProductModel> items;
  const _RelatedList({Key? key, required this.items}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 236,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final r = items[i];
          return Container(
            width: 140,
            decoration: BoxDecoration(
              color: AppColors.surfaceColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.dividerColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    color: AppColors.surfaceMuted,
                    padding: const EdgeInsets.all(12),
                    child: r.baseImage != null
                        ? CachedNetworkImage(
                            imageUrl: r.baseImage!,
                            fit: BoxFit.contain,
                            errorWidget: (_, __, ___) => const Icon(
                              Icons.broken_image_outlined,
                              color: AppColors.tertiaryTextColor,
                            ),
                          )
                        : const Icon(
                            Icons.image_outlined,
                            color: AppColors.tertiaryTextColor,
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textColor,
                          height: 1.25,
                        ),
                      ),
                      if (r.averageRating > 0) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 12,
                              color: Color(0xFFFFB300),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              r.averageRating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.secondaryTextColor,
                              ),
                            ),
                            if (r.reviewsCount > 0) ...[
                              const SizedBox(width: 2),
                              Text(
                                '(${r.reviewsCount})',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.tertiaryTextColor,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                      if (r.price != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          formatInr(r.price!),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textColor,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BottomQuantityStepper extends StatelessWidget {
  final CartItemModel item;
  const _BottomQuantityStepper({Key? key, required this.item})
    : super(key: key);

  bool get _isAtMaxQty => item.maxQty != null && item.quantity >= item.maxQty!;

  bool get _isAtMinQty => item.quantity <= item.minQty || item.quantity <= 1;

  void _change(BuildContext context, int delta) {
    final next = item.quantity + delta;

    // Stays reachable even at the floor/cap (see build()) so tapping it
    // still surfaces the "why" toast instead of doing nothing.
    if (delta > 0 && item.maxQty != null && next > item.maxQty!) {
      _showLimitToast(
        context,
        'You can add this item up to ${item.maxQty} only',
      );
      return;
    }

    if (delta < 0 && next < item.minQty) {
      if (next < 1) {
        context.read<CartBloc>().add(CartItemRemoved(item.id));
        return;
      }
      _showLimitToast(context, 'You need at least ${item.minQty} of this item');
      return;
    }

    context.read<CartBloc>().add(
      CartItemQuantityChanged(cartItemId: item.id, quantity: next),
    );
  }

  void _showLimitToast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Material(
        color: AppColors.textColor,
        borderRadius: BorderRadius.circular(14),
        child: Row(
          children: [
            _StepperButton(
              icon: Icons.remove_rounded,
              onTap: () => _change(context, -1),
              dimmed: _isAtMinQty,
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${item.quantity} in cart',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ),
            _StepperButton(
              icon: Icons.add_rounded,
              onTap: () => _change(context, 1),
              dimmed: _isAtMaxQty,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool dimmed;
  const _StepperButton({
    Key? key,
    required this.icon,
    required this.onTap,
    this.dimmed = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 52,
        height: 52,
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 22,
          color: (onTap == null || dimmed) ? Colors.white38 : Colors.white,
        ),
      ),
    );
  }
}

CartItemModel? _findCartItem(CartModel? cart, int productId) {
  if (cart == null) return null;
  for (final item in cart.items) {
    if (item.productId == productId) return item;
  }
  return null;
}

class _LoadingView extends StatelessWidget {
  final ProductModel? preview;
  const _LoadingView({Key? key, required this.preview}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _BackBar(title: preview?.name ?? 'Product'),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1.05,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: preview?.baseImage != null
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: CachedNetworkImage(
                              imageUrl: preview!.baseImage!,
                              fit: BoxFit.contain,
                            ),
                          )
                        : const Center(
                            child: Icon(
                              Icons.image_outlined,
                              size: 48,
                              color: AppColors.tertiaryTextColor,
                            ),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: AppShimmer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        ShimmerBox(width: 80, height: 18, radius: 6),
                        SizedBox(height: 14),
                        ShimmerBox(width: double.infinity, height: 22),
                        SizedBox(height: 10),
                        ShimmerBox(width: 220, height: 22),
                        SizedBox(height: 18),
                        ShimmerBox(width: 140, height: 26),
                        SizedBox(height: 24),
                        ShimmerBox(width: double.infinity, height: 14),
                        SizedBox(height: 8),
                        ShimmerBox(width: double.infinity, height: 14),
                        SizedBox(height: 8),
                        ShimmerBox(width: 260, height: 14),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
