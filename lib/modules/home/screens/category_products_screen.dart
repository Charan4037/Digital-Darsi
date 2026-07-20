import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/category_model.dart';
import '../../../data/models/product_model.dart';
import '../../../utils/core/state_views.dart';
import 'home_screen.dart';

/// One screen of the nested catalogue — the same layout the website uses.
///
/// Every category, at any depth, shows the same two sections:
///   1. its direct sub-categories (tap one to drill deeper)
///   2. the products that sit directly at this level
///
/// So the user walks the tree exactly like Flipkart:
///   Local Store → Electronics → Household Appliances →
///   Heating & Cooling Appliances → Air Coolers
/// A leaf category simply has no sub-categories section, just products.
///
/// Backed by `GET /api/v1/categories/{id}/browse`.
class CategoryProductsScreen extends StatefulWidget {
  final int categoryId;
  final String categoryName;
  final Color accentColor;

  const CategoryProductsScreen({
    Key? key,
    required this.categoryId,
    required this.categoryName,
    this.accentColor = kEmerald,
  }) : super(key: key);

  @override
  State<CategoryProductsScreen> createState() => _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends State<CategoryProductsScreen> {
  static const int _pageSize = 20;

  final ApiService _api = ApiService();
  final ScrollController _scrollController = ScrollController();

  CategoryBrowseModel? _browse;
  final List<ProductModel> _products = [];
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _currentPage = 1;
  int _lastPage = 1;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || _loading) return;
    if (_currentPage >= _lastPage) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
      _products.clear();
      _currentPage = 1;
      _lastPage = 1;
    });
    try {
      final result = await _api.getCategoryBrowse(
        widget.categoryId,
        page: 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _browse = result;
        _products.addAll(result.products.products);
        _currentPage = result.products.currentPage;
        _lastPage = result.products.lastPage;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final result = await _api.getCategoryBrowse(
        widget.categoryId,
        page: _currentPage + 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _products.addAll(result.products.products);
        _currentPage = result.products.currentPage;
        _lastPage = result.products.lastPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  /// Drill one level deeper — opens the tapped sub-category as its own
  /// browse screen. Same widget, so the nesting is unbounded.
  void _openSubcategory(BrowseSubcategory sub) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryProductsScreen(
          categoryId: sub.id,
          categoryName: sub.name,
          accentColor: widget.accentColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // No store main-category strip here — the Home screen already shows it.
    // An inner page just shows this category's own sub-categories + products.
    final media = MediaQuery.of(context);
    final clampedScaler = media.textScaler.clamp(minScaleFactor: 0.8, maxScaleFactor: 1.15);

    return Scaffold(
      backgroundColor: kPageBg,
      body: MediaQuery(
        data: media.copyWith(
          textScaler: clampedScaler,
        ),
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final crumbs = _browse?.breadcrumb ?? const <CategoryCrumb>[];
    final trail = crumbs.map((c) => c.name).join('  ›  ');
    return Container(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Material(
                color: kInk,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).maybePop(),
                  child: const SizedBox(
                    width: 42,
                    height: 42,
                    child: Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      trail.isEmpty ? 'CATEGORY' : trail.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: kBlueAccent,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _browse?.category.name ?? widget.categoryName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: kInk,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: ProductGridShimmer(itemCount: 6),
      );
    }
    if (_error != null) {
      return ErrorStateView(
        message: 'We couldn\'t load this category right now.',
        onRetry: _loadInitial,
      );
    }

    final subcategories = _browse?.subcategories ?? const <BrowseSubcategory>[];
    final hasSubs = subcategories.isNotEmpty;
    final hasProducts = _products.isNotEmpty;

    if (!hasSubs && !hasProducts) {
      return RefreshIndicator(
        onRefresh: _loadInitial,
        color: widget.accentColor,
        child: ListView(
          children: [
            const SizedBox(height: 80),
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.6,
              child: const EmptyStateView(
                icon: Icons.inventory_2_outlined,
                title: 'Nothing here yet',
                message: 'Items in this category will appear here soon.',
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadInitial,
      color: widget.accentColor,
      child: CustomScrollView(
        controller: _scrollController,
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
          // ─── Sub-categories ───────────────────────────────────────────
          if (hasSubs) ...[
            SliverToBoxAdapter(
              child: SubcategorySection(
                subcategories: subcategories,
                accent: widget.accentColor,
                onTap: _openSubcategory,
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],

          // ─── Products ─────────────────────────────────────────────────
          if (hasProducts)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    const Text(
                      'PRODUCTS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: kBlueAccent,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_browse?.products.total ?? _products.length}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: kMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (hasProducts)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, rowIdx) {
                  final rowCount = (_products.length + 1) ~/ 2;
                  final leftIdx = rowIdx * 2;
                  final rightIdx = leftIdx + 1;
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: rowIdx == rowCount - 1 ? 0 : 16,
                    ),
                    child: ProductRow(
                      left: _products[leftIdx],
                      right: rightIdx < _products.length
                          ? _products[rightIdx]
                          : null,
                      themeColor: widget.accentColor,
                      accentColor: widget.accentColor.withValues(alpha: 0.1),
                    ),
                  );
                }, childCount: (_products.length + 1) ~/ 2),
              ),
            ),

          // ─── Footer (load-more / end-of-list) ─────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              child: Center(
                  child: _loadingMore
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: widget.accentColor,
                          ),
                        )
                    : (hasProducts && _currentPage >= _lastPage)
                    ? const Text(
                        'You\'ve reached the end',
                        style: TextStyle(
                          fontSize: 12,
                          color: kEyebrow,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The "Shop by category" grid — a tappable tile per sub-category. Reused on
/// the browse screen and on the Home tab.
String _formatCategoryName(String name) {
  if (name.isEmpty) return '';
  return name.split(' ').map((word) {
    if (word.isEmpty) return '';
    return word[0].toUpperCase() + word.substring(1).toLowerCase();
  }).join(' ');
}

class SubcategorySection extends StatelessWidget {
  final List<BrowseSubcategory> subcategories;
  final Color accent;
  final ValueChanged<BrowseSubcategory> onTap;

  const SubcategorySection({
    super.key,
    required this.subcategories,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // 4-up grid of tiles; the page itself scrolls when there are many.
    const gap = 12.0;
    final tileWidth = (MediaQuery.of(context).size.width - 32 - gap * 3) / 4;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Shop by Category',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: kInk,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Explore collections from this store',
            style: TextStyle(
              fontSize: 12.5,
              color: kEyebrow,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: gap,
            runSpacing: 16,
            children: [
              for (final sub in subcategories)
                SizedBox(
                  width: tileWidth,
                  child: _SubcategoryTile(
                    sub: sub,
                    accent: accent,
                    onTap: () => onTap(sub),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SubcategoryTile extends StatelessWidget {
  final BrowseSubcategory sub;
  final Color accent;
  final VoidCallback onTap;

  const _SubcategoryTile({
    required this.sub,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (sub.logoUrl != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: CachedNetworkImage(
                        imageUrl: sub.logoUrl!,
                        fit: BoxFit.contain,
                        placeholder: (_, __) => Container(color: kPillBg),
                        errorWidget: (_, __, ___) => Icon(
                          Icons.category_rounded,
                          color: accent,
                          size: 26,
                        ),
                      ),
                    )
                  else
                    Container(
                      color: kPillBg,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.category_rounded,
                        color: accent,
                        size: 26,
                      ),
                    ),
                  // A small chevron badge marks tiles that drill deeper.
                  if (sub.hasChildren)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white,
                          size: 13,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            _formatCategoryName(sub.name),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: kInk,
              height: 1.25,
            ),
          ),
          if (sub.productCount > 0) ...[
            const SizedBox(height: 2),
            Text(
              '${sub.productCount} ${sub.productCount == 1 ? 'item' : 'items'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                color: kMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// (The store main-category tab strip lives on the Home screen only —
//  `_MainCategoryTabs` was removed from this inner screen to avoid showing
//  the same strip twice.)
