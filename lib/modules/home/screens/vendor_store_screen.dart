import 'package:flutter/material.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/product_model.dart';
import '../../../data/models/vendor_store_model.dart';
import '../../../utils/core/state_views.dart';
import 'home_screen.dart';

/// Public vendor storefront — opened by tapping "Sold by …" on a product's
/// details page. Shows the vendor's profile, a category filter, and their
/// product grid (reusing the same [ProductRow]/[ProductCard] the rest of the
/// app uses, via [ApiService.getVendorProducts]).
///
/// Backed by Controllers/Shop/ShopVendorController.cs.
class VendorStoreScreen extends StatefulWidget {
  final int vendorId;
  final String vendorName;
  final Color accentColor;

  const VendorStoreScreen({
    Key? key,
    required this.vendorId,
    required this.vendorName,
    this.accentColor = kEmerald,
  }) : super(key: key);

  @override
  State<VendorStoreScreen> createState() => _VendorStoreScreenState();
}

class _VendorStoreScreenState extends State<VendorStoreScreen> {
  static const int _pageSize = 20;

  final ApiService _api = ApiService();
  final ScrollController _scrollController = ScrollController();

  VendorProfile? _profile;
  List<VendorCategoryTag> _categories = const [];
  final List<ProductModel> _products = [];

  bool _loadingProfile = true;
  bool _loadingProducts = true;
  bool _loadingMore = false;
  String? _profileError;
  String? _productsError;
  int _currentPage = 1;
  int _lastPage = 1;
  int? _selectedCategoryId; // null = "All"

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadProfileAndCategories();
    _loadProducts(reset: true);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || _loadingProducts) return;
    if (_currentPage >= _lastPage) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 240) {
      _loadMoreProducts();
    }
  }

  Future<void> _loadProfileAndCategories() async {
    setState(() {
      _loadingProfile = true;
      _profileError = null;
    });
    try {
      final results = await Future.wait([
        _api.getVendorProfile(widget.vendorId),
        _api.getVendorCategories(widget.vendorId),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = results[0] as VendorProfile;
        _categories = results[1] as List<VendorCategoryTag>;
        _loadingProfile = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _profileError = e.toString();
        _loadingProfile = false;
      });
    }
  }

  Future<void> _loadProducts({bool reset = false}) async {
    setState(() {
      _loadingProducts = true;
      _productsError = null;
      if (reset) {
        _products.clear();
        _currentPage = 1;
        _lastPage = 1;
      }
    });
    try {
      final result = await _api.getVendorProducts(
        widget.vendorId,
        page: 1,
        limit: _pageSize,
        categoryId: _selectedCategoryId,
      );
      if (!mounted) return;
      setState(() {
        _products
          ..clear()
          ..addAll(result.products);
        _currentPage = result.currentPage;
        _lastPage = result.lastPage;
        _loadingProducts = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingProducts = false;
        _productsError = e.toString();
      });
    }
  }

  Future<void> _loadMoreProducts() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final result = await _api.getVendorProducts(
        widget.vendorId,
        page: _currentPage + 1,
        limit: _pageSize,
        categoryId: _selectedCategoryId,
      );
      if (!mounted) return;
      setState(() {
        _products.addAll(result.products);
        _currentPage = result.currentPage;
        _lastPage = result.lastPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _selectCategory(int? categoryId) {
    if (_selectedCategoryId == categoryId) return;
    setState(() => _selectedCategoryId = categoryId);
    _loadProducts(reset: true);
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      _loadProfileAndCategories(),
      _loadProducts(reset: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final clampedScaler = media.textScaler.clamp(minScaleFactor: 0.8, maxScaleFactor: 1.15);

    return Scaffold(
      backgroundColor: kPageBg,
      body: MediaQuery(
        data: media.copyWith(textScaler: clampedScaler),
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
    final productCount = _profile?.productCount;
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
                    child: Icon(Icons.arrow_back_rounded, color: Colors.white, size: 19),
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
                      _profile?.name ?? widget.vendorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: kInk,
                        letterSpacing: -0.4,
                      ),
                    ),
                    if (productCount != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '$productCount ${productCount == 1 ? 'product' : 'products'}',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kEyebrow),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryChips() {
    if (_categories.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _categories.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          if (i == 0) {
            return _CategoryChip(
              label: 'All',
              selected: _selectedCategoryId == null,
              accent: widget.accentColor,
              onTap: () => _selectCategory(null),
            );
          }
          final cat = _categories[i - 1];
          return _CategoryChip(
            label: cat.name,
            selected: _selectedCategoryId == cat.id,
            accent: widget.accentColor,
            onTap: () => _selectCategory(cat.id),
          );
        },
      ),
    );
  }

  Widget _buildBody() {
    if (_loadingProfile && _profile == null) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: ProductGridShimmer(itemCount: 6),
      );
    }
    if (_profileError != null && _profile == null) {
      return ErrorStateView(
        message: 'We couldn\'t load this store right now.',
        onRetry: _refreshAll,
      );
    }

    final hasProducts = _products.isNotEmpty;

    return RefreshIndicator(
      onRefresh: _refreshAll,
      color: widget.accentColor,
      child: CustomScrollView(
        controller: _scrollController,
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          SliverToBoxAdapter(child: _buildCategoryChips()),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),

          if (_loadingProducts && !hasProducts)
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverToBoxAdapter(child: ProductGridShimmer(itemCount: 6)),
            )
          else if (_productsError != null && !hasProducts)
            SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorStateView(
                message: 'We couldn\'t load products for this store.',
                onRetry: () => _loadProducts(reset: true),
              ),
            )
          else if (!hasProducts)
            SliverFillRemaining(
              hasScrollBody: false,
              child: const EmptyStateView(
                icon: Icons.inventory_2_outlined,
                title: 'No products here yet',
                message: 'This store hasn\'t listed anything in this category.',
              ),
            )
          else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, rowIdx) {
                  final rowCount = (_products.length + 1) ~/ 2;
                  final leftIdx = rowIdx * 2;
                  final rightIdx = leftIdx + 1;
                  return Padding(
                    padding: EdgeInsets.only(bottom: rowIdx == rowCount - 1 ? 0 : 16),
                    child: ProductRow(
                      left: _products[leftIdx],
                      right: rightIdx < _products.length ? _products[rightIdx] : null,
                      themeColor: widget.accentColor,
                      accentColor: widget.accentColor.withValues(alpha: 0.1),
                    ),
                  );
                }, childCount: (_products.length + 1) ~/ 2),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                child: Center(
                  child: _loadingMore
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: widget.accentColor),
                        )
                      : (_currentPage >= _lastPage)
                          ? const Text(
                              'You\'ve reached the end',
                              style: TextStyle(fontSize: 12, color: kEyebrow, fontWeight: FontWeight.w700),
                            )
                          : const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? accent : Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: selected ? accent : const Color(0xFFE2E8F0)),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : kMuted,
          ),
        ),
      ),
    );
  }
}
