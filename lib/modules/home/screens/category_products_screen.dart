import 'package:flutter/material.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/product_model.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../cart/widgets/view_cart_bar.dart';
import 'home_screen.dart';

/// Full-screen list of products belonging to a (sub)category. Pushed from the
/// Categories tab when the user taps a subcategory tile.
class CategoryProductsScreen extends StatefulWidget {
  final int categoryId;
  final String categoryName;
  final Color accentColor;

  const CategoryProductsScreen({
    Key? key,
    required this.categoryId,
    required this.categoryName,
    this.accentColor = AppColors.primaryColor,
  }) : super(key: key);

  @override
  State<CategoryProductsScreen> createState() => _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends State<CategoryProductsScreen> {
  static const int _pageSize = 20;

  final ApiService _api = ApiService();
  final ScrollController _scrollController = ScrollController();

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
      final result = await _api.getCategoryProducts(
        widget.categoryId,
        page: 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _products.addAll(result.products);
        _currentPage = result.currentPage;
        _lastPage = result.lastPage;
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
      final result = await _api.getCategoryProducts(
        widget.categoryId,
        page: _currentPage + 1,
        limit: _pageSize,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceColor,
        foregroundColor: AppColors.textColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: Text(
          widget.categoryName,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textColor,
            letterSpacing: -0.3,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.6),
          child: Divider(
            height: 0.6,
            thickness: 0.6,
            color: AppColors.dividerColor,
          ),
        ),
      ),
      body: _buildBody(),
      floatingActionButton: const ViewCartBar(),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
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
        message: 'We couldn\'t load products right now.',
        onRetry: _loadInitial,
      );
    }
    if (_products.isEmpty) {
      return const EmptyStateView(
        icon: Icons.inventory_2_outlined,
        title: 'No products yet',
        message: 'Products in this category will appear here soon.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadInitial,
      color: widget.accentColor,
      child: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 18,
                childAspectRatio: 0.54,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => ProductCard(
                  product: _products[index],
                  accentColor: widget.accentColor,
                ),
                childCount: _products.length,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: Center(
                child: _loadingMore
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.tertiaryTextColor,
                        ),
                      )
                    : (_currentPage >= _lastPage && _products.isNotEmpty)
                        ? const Text(
                            'You\'ve reached the end',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.tertiaryTextColor,
                              fontWeight: FontWeight.w500,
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
