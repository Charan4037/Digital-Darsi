import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/banner_model.dart';
import '../../../data/models/cart_model.dart';
import '../../../data/models/category_model.dart';
import '../../../data/models/product_model.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/locale/locale_service.dart';
import '../../../utils/theme/app_colors.dart';
import '../../cart/bloc/cart_bloc.dart';
import '../../cart/bloc/cart_event.dart';
import '../../cart/bloc/cart_state.dart';
import '../../cart/screens/cart_screen.dart';
import '../../profile/screens/profile_screen.dart';
import 'category_products_screen.dart';
import 'product_details_screen.dart';
import 'search_screen.dart';
import 'variant_picker_sheet.dart';

// ════════════════════════════════════════════════════════════════
//  DESIGN TOKENS  — single source of truth for the new UI
// ════════════════════════════════════════════════════════════════
const Color kEmerald = Color(0xFF10B981); // emerald-500
const Color kEmeraldDark = Color(0xFF059669); // emerald-600
const Color kEmeraldLight = Color(0xFFD1FAE5); // emerald-100
const Color kPageBg = Color(0xFFF8FAFC); // slate-50
const Color kInk = Color(0xFF0F172A); // slate-900
const Color kInkSoft = Color(0xFF1E293B); // slate-800
const Color kCardBorder = Color(0xFFEEF2F6);
const Color kEyebrow = Color(0xFF94A3B8); // slate-400
const Color kMuted = Color(0xFF64748B); // slate-500
const Color kPillBg = Color(0xFFF1F5F9); // slate-100
const Color kRedBadge = Color(0xFFEF4444);
const Color kBlueAccent = Color(0xFF3B82F6);
const Color kAmberAccent = Color(0xFFF59E0B);

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  // Nav indices:   0=Home, 1=Categories, 2=Cart (push-only), 3=Profile
  // Stack indices: 0=Home, 1=Categories, 2=Profile
  // Cart is NOT a persistent tab — it is pushed over the shell via the root
  // navigator so the bottom nav does not appear on cart/checkout screens.
  final List<GlobalKey<NavigatorState>> _navKeys = List.generate(
    3,
    (_) => GlobalKey<NavigatorState>(),
  );

  int _navToStack(int navIndex) => navIndex == 3 ? 2 : navIndex;

  void _onTabTapped(int index) {
    if (index == 2) {
      // Cart: load fresh data then push as a full-screen route outside the shell.
      context.read<CartBloc>().add(const CartLoadRequested());
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const CartScreen()),
      );
      return;
    }
    final stackIdx = _navToStack(index);
    if (index == _currentIndex) {
      _navKeys[stackIdx].currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() => _currentIndex = index);
  }

  Widget _tabNavigator(int index, Widget root) {
    return Navigator(
      key: _navKeys[index],
      onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => root),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // The system back button pops the active tab's navigator first; only
      // when that tab is at its root (and we're not on Home) do we fall back
      // to the Home tab.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final nav = _navKeys[_navToStack(_currentIndex)].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
        }
      },
      child: Scaffold(
        backgroundColor: kPageBg,
        body: MultiBlocListener(
          listeners: [
            BlocListener<CartBloc, CartState>(
              listenWhen: (p, c) =>
                  p.errorMessage != c.errorMessage && c.errorMessage != null,
              listener: (context, state) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        state.errorMessage ?? 'Something went wrong',
                      ),
                      backgroundColor: AppColors.errorColor,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
              },
            ),
            BlocListener<CartBloc, CartState>(
              listenWhen: (p, c) => p.lastActionId != c.lastActionId,
              listener: (context, state) {
                final msg = state.lastActionMessage;
                if (msg == null || msg.isEmpty) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(msg),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
              },
            ),
          ],
          // IndexedStack keeps every tab alive (state preserved) and shows
          // the active one. Cart is excluded — it is a root-navigator push.
          child: IndexedStack(
            index: _navToStack(_currentIndex),
            children: [
              _tabNavigator(0, const _HomePage()),
              _tabNavigator(1, const _CategoriesPage()),
              _tabNavigator(2, const ProfileScreen()),
            ],
          ),
        ),
        bottomNavigationBar: _BottomNav(
          currentIndex: _currentIndex,
          onTap: _onTabTapped,
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  BOTTOM NAV  — uppercase labels, emerald active state with bar
// ════════════════════════════════════════════════════════════════
class _BottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _BottomNav({required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: kCardBorder, width: 0.6)),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navItem(
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
                label: 'HOME',
                index: 0,
              ),
              _navItem(
                icon: Icons.grid_view_outlined,
                activeIcon: Icons.grid_view_rounded,
                label: 'CATEGORIES',
                index: 1,
              ),
              BlocBuilder<CartBloc, CartState>(
                buildWhen: (p, c) => p.itemCount != c.itemCount,
                builder: (context, state) => _navItem(
                  icon: Icons.shopping_cart_outlined,
                  activeIcon: Icons.shopping_cart_rounded,
                  label: 'CART',
                  index: 2,
                  badgeCount: state.itemCount,
                ),
              ),
              _navItem(
                icon: Icons.person_outline_rounded,
                activeIcon: Icons.person_rounded,
                label: 'PROFILE',
                index: 3,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
    int badgeCount = 0,
  }) {
    final active = currentIndex == index;
    final color = active ? kEmeraldDark : kEyebrow;
    return Expanded(
      child: InkWell(
        onTap: () => onTap(index),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              badgeCount > 0
                  ? Badge(
                      backgroundColor: kRedBadge,
                      label: Text(
                        '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      child: Icon(
                        active ? activeIcon : icon,
                        size: 23,
                        color: color,
                      ),
                    )
                  : Icon(active ? activeIcon : icon, size: 23, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 9.5,
                  color: color,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 2.5,
                width: active ? 22 : 0,
                decoration: BoxDecoration(
                  color: kEmeraldDark,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  HOME PAGE
// ════════════════════════════════════════════════════════════════
// Fixed height of the pinned category-tab strip (must match the bar built
// by _buildCategoryStripBar).
const double _kCategoryStripHeight = 104;

/// Pins the Home category-tab strip to the top of the scroll view while the
/// brand row / store tabs / search bar above it scroll away.
class _CategoryStripHeader extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;

  const _CategoryStripHeader({required this.height, required this.child});

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return child;
  }

  @override
  bool shouldRebuild(covariant _CategoryStripHeader oldDelegate) =>
      oldDelegate.height != height || oldDelegate.child != child;
}

class _HomePage extends StatefulWidget {
  const _HomePage();

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
  final ApiService _api = ApiService();

  List<CategoryModel> _mainCategories = [];
  int _selectedMainCategoryIndex = 0;
  bool _loadingCategories = true;
  String? _categoryError;

  List<SubCategoryModel> _subCategories = [];
  List<ProductModel> _products = [];
  bool _loadingProducts = false;
  String? _productError;

  static const int _productsPerPage = 20;
  final ScrollController _bodyScrollController = ScrollController();
  int _productsPage = 1;
  int _productsLastPage = 1;
  bool _loadingMoreProducts = false;
  int? _currentCategoryId;

  // Home category tab strip — which of the selected store's categories is
  // active. null = "All" (the whole store).
  int? _selectedCategoryId;

  // Sub-categories of the active category tab — shown as tappable tiles on
  // Home so the user can drill deeper. Empty for "All" or a leaf category.
  List<BrowseSubcategory> _subcategoryTiles = const [];

  // Server-driven promo banners
  List<BannerModel> _banners = const [];
  bool _loadingBanners = true;
  final PageController _bannerController = PageController();
  int _bannerIndex = 0;
  Timer? _bannerAutoScrollTimer;

  @override
  void initState() {
    super.initState();
    _bodyScrollController.addListener(_onBodyScroll);
    LocaleService.notifier.addListener(_onLocaleChanged);
    // Banners load per store — driven by _onMainCategorySelected once the
    // store list arrives.
    _loadMainCategories();
  }

  void _onLocaleChanged() {
    if (!mounted) return;
    _loadMainCategories();
  }

  @override
  void dispose() {
    _bannerAutoScrollTimer?.cancel();
    _bannerController.dispose();
    _bodyScrollController.removeListener(_onBodyScroll);
    _bodyScrollController.dispose();
    LocaleService.notifier.removeListener(_onLocaleChanged);
    super.dispose();
  }

  void _onBodyScroll() {
    if (!_bodyScrollController.hasClients) return;
    final pos = _bodyScrollController.position;
    if (pos.pixels < pos.maxScrollExtent - 400) return;
    if (_loadingProducts || _loadingMoreProducts) return;
    if (_currentCategoryId == null) return;
    if (_productsPage >= _productsLastPage) return;
    _loadMoreProducts();
  }

  Future<void> _loadBanners(String? storeSlug) async {
    setState(() => _loadingBanners = true);
    try {
      final banners = await _api.getBanners(
        placement: 'home',
        storeSlug: storeSlug,
      );
      if (!mounted) return;
      setState(() {
        _banners = banners;
        _loadingBanners = false;
        _bannerIndex = 0;
      });
      _startBannerAutoScroll();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _banners = const [];
        _loadingBanners = false;
      });
    }
  }

  void _startBannerAutoScroll() {
    _bannerAutoScrollTimer?.cancel();
    if (_banners.length < 2) return;
    _bannerAutoScrollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_bannerController.hasClients) return;
      final next = (_bannerIndex + 1) % _banners.length;
      _bannerController.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  Future<void> _loadMainCategories() async {
    setState(() {
      _loadingCategories = true;
      _categoryError = null;
    });
    try {
      final categories = await _api.getMainCategories();
      if (!mounted) return;
      setState(() {
        _mainCategories = categories;
        _loadingCategories = false;
      });
      if (categories.isNotEmpty) {
        _onMainCategorySelected(0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCategories = false;
        _categoryError = e.toString();
      });
    }
  }

  void _onMainCategorySelected(int index) {
    // Temporary diagnostic — confirms in `flutter run` console output
    // that the selection handler fired and which index the tile sent.
    // Remove once the colour-change issue is verified resolved.
    debugPrint(
      '[Home] _onMainCategorySelected: $index (was=$_selectedMainCategoryIndex, '
      'cat="${index < _mainCategories.length ? _mainCategories[index].name : "?"}")',
    );

    // Always re-run setState so the tile decoration rebuilds even if the
    // user re-taps the already-selected store. Skipping the products
    // reload in that case is the only optimisation we keep.
    final isSameIndex = index == _selectedMainCategoryIndex;
    setState(() {
      _selectedMainCategoryIndex = index;
      _subCategories = _mainCategories[index].children;
      // Switching to a different store resets the category strip to "All".
      if (!isSameIndex) _selectedCategoryId = null;
    });
    if (!isSameIndex || _products.isEmpty) {
      _loadProducts(_mainCategories[index].id);
    }
    // Each store has its own promotional banners — reload them on switch.
    if (!isSameIndex || _banners.isEmpty) {
      _loadBanners(_mainCategories[index].slug);
    }
  }

  /// Home category tab strip: filter the page to one of the selected store's
  /// categories. null = "All" — show the whole store.
  void _onCategoryTabSelected(int? categoryId) {
    if (categoryId == _selectedCategoryId) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedCategoryId = categoryId);
    final storeId = _mainCategories[_selectedMainCategoryIndex].id;
    _loadProducts(categoryId ?? storeId);
  }

  /// Name of the active category tab, or null when "All" is selected.
  String? get _selectedCategoryName {
    if (_selectedCategoryId == null) return null;
    for (final s in _subCategories) {
      if (s.id == _selectedCategoryId) return s.name;
    }
    return null;
  }

  Future<void> _loadProducts(int categoryId) async {
    setState(() {
      _loadingProducts = true;
      _productError = null;
      _products = const [];
      _subcategoryTiles = const [];
      _productsPage = 1;
      _productsLastPage = 1;
      _currentCategoryId = categoryId;
    });
    try {
      // browse → sub-categories + the category's (whole-subtree) products.
      final result = await _api.getCategoryBrowse(
        categoryId,
        page: 1,
        limit: _productsPerPage,
      );
      if (!mounted || _currentCategoryId != categoryId) return;
      setState(() {
        _products = result.products.products;
        _subcategoryTiles = result.subcategories;
        _productsPage = result.products.currentPage;
        _productsLastPage = result.products.lastPage;
        _loadingProducts = false;
      });
    } catch (e) {
      if (!mounted || _currentCategoryId != categoryId) return;
      setState(() {
        _loadingProducts = false;
        _productError = e.toString();
      });
    }
  }

  Future<void> _loadMoreProducts() async {
    final categoryId = _currentCategoryId;
    if (categoryId == null) return;
    if (_loadingMoreProducts || _productsPage >= _productsLastPage) return;
    setState(() => _loadingMoreProducts = true);
    final nextPage = _productsPage + 1;
    try {
      final result = await _api.getCategoryBrowse(
        categoryId,
        page: nextPage,
        limit: _productsPerPage,
      );
      if (!mounted || _currentCategoryId != categoryId) return;
      setState(() {
        _products = [..._products, ...result.products.products];
        _productsPage = result.products.currentPage;
        _productsLastPage = result.products.lastPage;
        _loadingMoreProducts = false;
      });
    } catch (_) {
      if (!mounted || _currentCategoryId != categoryId) return;
      setState(() => _loadingMoreProducts = false);
    }
  }

  IconData _storeIcon(String? slug) {
    switch (slug) {
      case 'build-store':
      case 'dd-buildstore':
        return Icons.handyman_rounded;
      case 'food-store':
      case 'dd-foodstore':
        return Icons.restaurant_rounded;
      case 'local-store':
        return Icons.shopping_cart_rounded;
      case 'local-services':
        return Icons.grid_view_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
      child: Container(
        color: kPageBg,
        child: Column(
          children: [
            // Status-bar area — kept emerald so it blends with the header
            // and with the category strip when it pins beneath it.
            Container(color: kEmerald, height: topInset),
            Expanded(
              child: RefreshIndicator(
                color: kEmerald,
                onRefresh: () async {
                  final slug = _mainCategories.isNotEmpty
                      ? _mainCategories[_selectedMainCategoryIndex].slug
                      : null;
                  await Future.wait<void>([
                    _loadMainCategories(),
                    _loadBanners(slug),
                  ]);
                },
                child: CustomScrollView(
                  controller: _bodyScrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    // Brand row + store tabs + search — scrolls away.
                    SliverToBoxAdapter(child: _buildHeaderTop()),
                    // Category tabs — pinned to the top once scrolled.
                    if (_subCategories.isNotEmpty)
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _CategoryStripHeader(
                          height: _kCategoryStripHeight,
                          child: _buildCategoryStripBar(),
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 18)),
                    SliverToBoxAdapter(child: _buildPromoBanner()),
                    const SliverToBoxAdapter(child: SizedBox(height: 24)),
                    // When a category tab is active, show its sub-categories
                    // as tappable tiles — tapping one drills deeper.
                    if (_selectedCategoryId != null &&
                        _subcategoryTiles.isNotEmpty)
                      SliverToBoxAdapter(
                        child: SubcategorySection(
                          subcategories: _subcategoryTiles,
                          accent: kEmerald,
                          onTap: (sub) => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CategoryProductsScreen(
                                categoryId: sub.id,
                                categoryName: sub.name,
                                accentColor: kEmerald,
                              ),
                            ),
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(child: _buildProductsSection()),
                    if (_loadingMoreProducts)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: kEmerald,
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── HEADER ──────────────────────────────────────────────────────
  // The header is split in two: the top part (brand row + store tabs +
  // search) scrolls away, while the category strip below pins to the top.

  Widget _buildHeaderTop() {
    return Container(
      color: kEmerald,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTopBar(),
            const SizedBox(height: 16),
            _buildStoreTiles(),
            const SizedBox(height: 16),
            _buildSearchBar(),
          ],
        ),
      ),
    );
  }

  /// The category-tab strip — fixed height so it can pin via
  /// [SliverPersistentHeader]. Emerald background with a rounded bottom so
  /// it reads as a pinned bar once the rest of the header scrolls away.
  Widget _buildCategoryStripBar() {
    return Container(
      height: _kCategoryStripHeight,
      decoration: const BoxDecoration(
        color: kEmerald,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: _buildCategoryTabs(),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.shopping_cart_outlined,
            color: Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'DIGITAL DARSI',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                ),
              ),
              SizedBox(height: 1),
              Row(
                children: [
                  Icon(
                    Icons.location_on_rounded,
                    color: Color(0xCCFFFFFF),
                    size: 12,
                  ),
                  SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      'MUMBAI, MAHARASHTRA',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xCCFFFFFF),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.person_outline_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            Positioned(
              top: 4,
              right: 6,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: kRedBadge,
                  shape: BoxShape.circle,
                  border: Border.all(color: kEmerald, width: 1.5),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const SearchScreen()));
      },
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(
              Icons.search_rounded,
              color: Colors.white.withValues(alpha: 0.85),
              size: 20,
            ),
            const SizedBox(width: 10),
            Text(
              'Search stores, items...',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreTiles() {
    if (_loadingCategories) {
      return SizedBox(
        height: 92,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          // Negative left margin so the first skeleton tile starts flush with
          // the parent's 16px padding edge — keeps the empty state visually
          // aligned with the loaded tiles below.
          padding: EdgeInsets.zero,
          itemCount: 4,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, __) => Container(
            width: 96,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
      );
    }
    if (_categoryError != null) {
      return SizedBox(
        height: 60,
        child: Center(
          child: GestureDetector(
            onTap: _loadMainCategories,
            child: const Text(
              'Tap to retry loading stores',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }
    if (_mainCategories.isEmpty) {
      return const SizedBox(height: 60);
    }

    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        // The parent already provides 16px horizontal padding — keep the
        // list flush with that edge so the first tile aligns with the
        // search bar above.
        padding: EdgeInsets.zero,
        physics: const BouncingScrollPhysics(),
        itemCount: _mainCategories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => _StoreTile(
          name: _mainCategories[i].name,
          icon: _storeIcon(_mainCategories[i].slug),
          selected: i == _selectedMainCategoryIndex,
          onTap: () => _onMainCategorySelected(i),
        ),
      ),
    );
  }

  // ── PROMO BANNER ────────────────────────────────────────────────
  Widget _buildPromoBanner() {
    if (_loadingBanners && _banners.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          height: 130,
          decoration: BoxDecoration(
            color: kPillBg,
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      );
    }
    if (_banners.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: _StaticPromoCard(),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          SizedBox(
            height: 130,
            child: PageView.builder(
              controller: _bannerController,
              itemCount: _banners.length,
              onPageChanged: (i) => setState(() => _bannerIndex = i),
              itemBuilder: (context, i) => _DynamicBannerCard(
                banner: _banners[i],
                onTap: () => _onBannerTapped(_banners[i]),
              ),
            ),
          ),
          if (_banners.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_banners.length, (i) {
                final active = i == _bannerIndex;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? kEmerald : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }

  void _onBannerTapped(BannerModel banner) {
    switch (banner.linkType) {
      case BannerLinkType.category:
        final id = int.tryParse(banner.linkRef ?? '');
        if (id == null) return;
        final idx = _mainCategories.indexWhere((c) => c.id == id);
        if (idx >= 0) _onMainCategorySelected(idx);
        break;
      case BannerLinkType.product:
      case BannerLinkType.url:
      case BannerLinkType.none:
        debugPrint(
          '[Home] Banner ${banner.id} tapped (linkType=${banner.linkType.name})',
        );
        break;
    }
  }

  // ── CATEGORY TAB STRIP ──────────────────────────────────────────
  // The selected store's categories, as a horizontal tab strip pinned
  // directly under the store tiles (Flipkart layout). Tapping a tab
  // filters the products below; the leading "All" tab shows the whole
  // store.
  Widget _buildCategoryTabs() {
    // Lives inside the emerald header — transparent background, white text.
    return SizedBox(
      height: 86,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        children: [
          _HomeCategoryTab(
            label: 'All',
            fallbackIcon: Icons.grid_view_rounded,
            selected: _selectedCategoryId == null,
            onTap: () => _onCategoryTabSelected(null),
          ),
          const SizedBox(width: 6),
          for (final sub in _subCategories) ...[
            _HomeCategoryTab(
              label: sub.name,
              imageUrl: sub.logoPath,
              selected: _selectedCategoryId == sub.id,
              onTap: () => _onCategoryTabSelected(sub.id),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  // ── PRODUCTS SECTION ────────────────────────────────────────────
  Widget _buildProductsSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _selectedCategoryName ?? 'Selected for You',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: kInk,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _selectedCategoryName == null
                ? 'Flash deals and top picks'
                : 'Products in this category',
            style: const TextStyle(
              fontSize: 12.5,
              color: kEyebrow,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          if (_loadingProducts)
            const ProductGridShimmer(itemCount: 4)
          else if (_productError != null)
            SizedBox(
              height: 260,
              child: ErrorStateView(
                message: 'We couldn\'t load products right now.',
                onRetry: () {
                  if (_mainCategories.isEmpty) return;
                  final storeId =
                      _mainCategories[_selectedMainCategoryIndex].id;
                  _loadProducts(_selectedCategoryId ?? storeId);
                },
              ),
            )
          else if (_products.isEmpty)
            const SizedBox(
              height: 220,
              child: EmptyStateView(
                icon: Icons.inventory_2_outlined,
                title: 'No products yet',
                message: 'Check back soon for new arrivals in this store.',
              ),
            )
          else
            // Each row is wrapped in IntrinsicHeight so the two cards in
            // that row stretch to match the taller card's natural height.
            // Different rows have different heights, so a row with a long
            // product name doesn't force every other row to waste space.
            for (
              var rowIdx = 0;
              rowIdx < ((_products.length + 1) ~/ 2);
              rowIdx++
            ) ...[
              if (rowIdx > 0) const SizedBox(height: 16),
              ProductRow(
                left: _products[rowIdx * 2],
                right: rowIdx * 2 + 1 < _products.length
                    ? _products[rowIdx * 2 + 1]
                    : null,
              ),
            ],
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  STORE TILE  — square selector in the emerald header.
//
//  Intentionally simple: GestureDetector + Container, no Material /
//  InkWell / AnimatedContainer / IntrinsicWidth wrappers. Earlier
//  iterations of this tile combined all of the above and the user
//  reported the selection colour wasn't changing — the most likely
//  culprit was the IntrinsicWidth + AnimatedContainer interaction
//  computing a stale intrinsic size on rebuild. Plain widgets here
//  rebuild deterministically on every setState.
// ════════════════════════════════════════════════════════════════
class _StoreTile extends StatelessWidget {
  // Icon-square dimensions. Label below sits in a SizedBox of the same
  // width so the tile presents as a fixed-width unit in the horizontal
  // ListView — longer names truncate cleanly with an ellipsis instead
  // of bleeding into the next tile.
  static const double _tileWidth = 100;
  static const double _iconBoxHeight = 56;

  final String name;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _StoreTile({
    required this.name,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color iconBg = selected
        ? Colors.white
        : Colors.white.withValues(alpha: 0.15);
    final Color iconColor = selected ? kEmeraldDark : Colors.white;
    final Color labelColor = selected
        ? Colors.white
        : Colors.white.withValues(alpha: 0.80);

    return GestureDetector(
      // Opaque so taps in the gap between the icon square and the label
      // (and on either side of the icon within the tile's _tileWidth box)
      // route to onTap instead of falling through to the horizontal
      // ListView's scroll recognizer.
      behavior: HitTestBehavior.opaque,
      onTap: () {
        // Temporary diagnostic — confirms in `flutter run` console output
        // that the tap reached the handler. Remove once verified.
        debugPrint('[StoreTile] tap → "$name" (selected=$selected)');
        HapticFeedback.selectionClick();
        onTap();
      },
      child: SizedBox(
        width: _tileWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: _iconBoxHeight,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(18),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : null,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22, color: iconColor),
            ),
            const SizedBox(height: 8),
            Text(
              name.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
                color: labelColor,
              ),
            ),
            const SizedBox(height: 4),
            // Underline indicator for the selected tile.
            Container(
              width: selected ? 24 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  HOME CATEGORY TAB  — one tab in the home category strip
// ════════════════════════════════════════════════════════════════
class _HomeCategoryTab extends StatelessWidget {
  final String label;
  final String? imageUrl;
  final IconData fallbackIcon;
  final bool selected;
  final VoidCallback onTap;

  const _HomeCategoryTab({
    required this.label,
    this.imageUrl,
    this.fallbackIcon = Icons.category_rounded,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Rendered on the emerald header: white image tiles, white labels;
    // the selected tab is full-opacity with a white underline, the rest
    // are dimmed.
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: selected ? 1.0 : 0.66,
        child: SizedBox(
          width: 70,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: imageUrl != null
                    ? CachedNetworkImage(
                        imageUrl: imageUrl!,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(color: kPillBg),
                        errorWidget: (_, __, ___) =>
                            Icon(fallbackIcon, color: kEmerald, size: 22),
                      )
                    : Icon(fallbackIcon, color: kEmerald, size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                label.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.3,
                  height: 1.15,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: selected ? 18 : 0,
                height: 2.5,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  PROMO BANNER VARIANTS
// ════════════════════════════════════════════════════════════════
class _StaticPromoCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 130,
      decoration: BoxDecoration(
        color: kEmerald,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: kEmerald.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -20,
            top: -22,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            right: 50,
            bottom: -28,
            child: Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'PROMO',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.6,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'SAVE UP TO\n50% OFF',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'ON FRESH ARRIVALS',
                  style: TextStyle(
                    color: Color(0xCCFFFFFF),
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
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

class _DynamicBannerCard extends StatelessWidget {
  final BannerModel banner;
  final VoidCallback onTap;

  const _DynamicBannerCard({required this.banner, required this.onTap});

  Color? get _parsedBg {
    final raw = banner.backgroundColor;
    if (raw == null || raw.isEmpty) return null;
    final hex = raw.startsWith('#') ? raw.substring(1) : raw;
    final parsed = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
    return parsed == null ? null : Color(parsed);
  }

  bool get _hasOverlayText =>
      (banner.title?.isNotEmpty ?? false) ||
      (banner.subtitle?.isNotEmpty ?? false) ||
      (banner.tagline?.isNotEmpty ?? false) ||
      (banner.ctaLabel?.isNotEmpty ?? false);

  @override
  Widget build(BuildContext context) {
    final bg = _parsedBg ?? kEmerald;
    final hasImage = banner.imageUrl != null && banner.imageUrl!.isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: bg.withValues(alpha: 0.25),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasImage)
              CachedNetworkImage(
                imageUrl: banner.imageUrl!,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            if (hasImage && _hasOverlayText)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.black.withValues(alpha: 0.45),
                      Colors.black.withValues(alpha: 0.05),
                    ],
                  ),
                ),
              ),
            if (_hasOverlayText)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (banner.tagline?.isNotEmpty ?? false)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          banner.tagline!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ),
                    if (banner.title?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 8),
                      Text(
                        banner.title!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          height: 1.05,
                        ),
                      ),
                    ],
                    if (banner.subtitle?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 4),
                      Text(
                        banner.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xCCFFFFFF),
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  PRODUCT CARD  — squircle, OFF pill, heart, variant pills, ADD
// ════════════════════════════════════════════════════════════════
class ProductCard extends StatelessWidget {
  final ProductModel product;
  // Kept for backwards-compat with category_products_screen — visually we
  // always render in the new emerald-based palette now.
  final Color accentColor;

  const ProductCard({
    Key? key,
    required this.product,
    this.accentColor = kEmerald,
  }) : super(key: key);

  void _onAddToCart(BuildContext context) {
    if (product.hasVariants) {
      VariantPickerSheet.show(context, product);
      return;
    }
    context.read<CartBloc>().add(
      CartItemAdded(productId: product.id, quantity: 1),
    );
  }

  void _openDetails(BuildContext context) {
    final key = (product.urlKey != null && product.urlKey!.isNotEmpty)
        ? product.urlKey!
        : product.sku;
    if (key.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProductDetailsScreen(urlKey: key, preview: product),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasDiscount = product.discountPercent > 0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openDetails(context),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: kCardBorder, width: 0.8),
          boxShadow: [
            BoxShadow(
              color: kInk.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Container(
                decoration: const BoxDecoration(color: Color(0xFFF8FAFC)),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: product.baseImage != null
                            ? CachedNetworkImage(
                                imageUrl: product.baseImage!,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => const Center(
                                  child: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFFCBD5E1),
                                    ),
                                  ),
                                ),
                                errorWidget: (_, __, ___) => const Icon(
                                  Icons.broken_image_outlined,
                                  size: 32,
                                  color: Color(0xFFCBD5E1),
                                ),
                              )
                            : const Icon(
                                Icons.image_outlined,
                                size: 32,
                                color: Color(0xFFCBD5E1),
                              ),
                      ),
                    ),
                    if (hasDiscount)
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: kRedBadge,
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: kRedBadge.withValues(alpha: 0.35),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            '${product.discountPercent}% OFF',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: kInk.withValues(alpha: 0.08),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.favorite_border_rounded,
                          size: 15,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                    if (!product.inStock)
                      Positioned.fill(
                        child: Container(
                          color: Colors.white.withValues(alpha: 0.78),
                          alignment: Alignment.center,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: kInk,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'OUT OF STOCK',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Body uses Expanded + Spacer so the price+ADD row always sits
            // at the bottom of the card. When the parent wraps the row in
            // IntrinsicHeight, both cards in a row stretch to the taller
            // one's natural height — the Spacer absorbs the difference in
            // the shorter card so its price stays bottom-aligned with the
            // taller card's price.
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 13,
                          color: kAmberAccent,
                        ),
                        const SizedBox(width: 2),
                        const Text(
                          '4.3',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: kInk,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Flexible(
                          child: Text(
                            'DELIVER IN 15M',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: kBlueAccent,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Name renders at its natural height — 1 line for short
                    // names, 2 lines for long names. No Expanded/Align
                    // wrapper that would squash it on small devices.
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                        height: 1.3,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (product.hasVariants) ...[
                      const SizedBox(height: 8),
                      _buildVariantPills(),
                    ],
                    // Spacer pushes the price+ADD row to the bottom of the
                    // card. Without it, all the content would clump at the
                    // top and the price row would float in the middle of
                    // taller (row-stretched) cards.
                    const Spacer(),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            '₹${product.effectivePrice.toStringAsFixed(0)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: kInk,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        BlocBuilder<CartBloc, CartState>(
                          buildWhen: (p, c) {
                            final prev = _findCartItem(p.cart, product.id);
                            final curr = _findCartItem(c.cart, product.id);
                            return (prev?.quantity ?? 0) !=
                                    (curr?.quantity ?? 0) ||
                                (prev?.id) != (curr?.id) ||
                                (p.addingProductId == product.id) !=
                                    (c.addingProductId == product.id);
                          },
                          builder: (context, state) {
                            final item = _findCartItem(state.cart, product.id);
                            final isAdding =
                                state.addingProductId == product.id;
                            if (item != null && !isAdding) {
                              return _MiniStepper(item: item);
                            }
                            final disabled = !product.inStock || isAdding;
                            return _AddButton(
                              isLoading: isAdding,
                              disabled: disabled,
                              onTap: disabled
                                  ? null
                                  : () => _onAddToCart(context),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVariantPills() {
    // We don't know the variant labels at the card level — show two
    // placeholder pills so the layout matches the reference. The real
    // labels come up in the picker sheet.
    return Row(
      children: const [
        _VariantPill(label: 'OPTION 1', selected: true),
        SizedBox(width: 6),
        _VariantPill(label: 'OPTION 2', selected: false),
      ],
    );
  }
}

/// Two-up product row that stretches both cards to the taller card's
/// natural height. Use this instead of `GridView` with a fixed
/// `childAspectRatio` — that approach forces every card to the same
/// shape regardless of name length, which truncates long names on
/// narrow phones. With `ProductRow`, each row is laid out independently
/// so different rows can have different heights based on their content.
///
/// `right` is nullable so an odd-numbered product list can render the
/// trailing single card on the left while reserving the slot on the
/// right (keeps the page layout symmetrical).
class ProductRow extends StatelessWidget {
  final ProductModel left;
  final ProductModel? right;
  final double gap;

  const ProductRow({
    Key? key,
    required this.left,
    required this.right,
    this.gap = 14,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: ProductCard(product: left)),
          SizedBox(width: gap),
          Expanded(
            child: right != null
                ? ProductCard(product: right!)
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _VariantPill extends StatelessWidget {
  final String label;
  final bool selected;
  const _VariantPill({required this.label, required this.selected});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: selected ? kEmerald : kPillBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: selected ? Colors.white : kMuted,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final bool isLoading;
  final bool disabled;
  final VoidCallback? onTap;

  const _AddButton({
    required this.isLoading,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Material(
        color: disabled ? kPillBg : kEmerald,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(
              child: isLoading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'ADD',
                      style: TextStyle(
                        color: disabled ? kEyebrow : Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniStepper extends StatelessWidget {
  final CartItemModel item;
  const _MiniStepper({required this.item});

  void _change(BuildContext context, int delta) {
    final next = item.quantity + delta;
    if (next < 1) {
      context.read<CartBloc>().add(CartItemRemoved(item.id));
      return;
    }
    context.read<CartBloc>().add(
      CartItemQuantityChanged(cartItemId: item.id, quantity: next),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: kEmerald,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _change(context, -1),
            customBorder: const CircleBorder(),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Icon(Icons.remove_rounded, color: Colors.white, size: 16),
            ),
          ),
          Text(
            '${item.quantity}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          InkWell(
            onTap: () => _change(context, 1),
            customBorder: const CircleBorder(),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Icon(Icons.add_rounded, color: Colors.white, size: 16),
            ),
          ),
        ],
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

// ════════════════════════════════════════════════════════════════
//  CATEGORIES PAGE  — department cards stacked vertically
// ════════════════════════════════════════════════════════════════
class _CategoriesPage extends StatefulWidget {
  const _CategoriesPage();

  @override
  _CategoriesPageState createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<_CategoriesPage> {
  final ApiService _api = ApiService();
  List<CategoryModel> _categories = [];
  bool _loading = true;
  String? _error;

  // Per-department accent colors keyed by index, matching the reference:
  // green for food, red for local, blue for build, plum for services.
  static const List<_DepartmentAccent> _accents = [
    _DepartmentAccent(bg: kEmerald, icon: Icons.restaurant_rounded),
    _DepartmentAccent(bg: kRedBadge, icon: Icons.shopping_cart_rounded),
    _DepartmentAccent(bg: kBlueAccent, icon: Icons.handyman_rounded),
    _DepartmentAccent(bg: Color(0xFF8B5CF6), icon: Icons.grid_view_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final categories = await _api.getMainCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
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

  @override
  Widget build(BuildContext context) {
    return Container(
      color: kPageBg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const Divider(height: 1, color: kCardBorder),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Categories',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: kInk,
              letterSpacing: -0.6,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'EXPLORE BY DEPARTMENT',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              color: kBlueAccent,
              letterSpacing: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const _CategoriesPageShimmer();
    }
    if (_error != null) {
      return ErrorStateView(
        message: 'We couldn\'t load categories right now.',
        onRetry: _loadCategories,
      );
    }
    if (_categories.isEmpty) {
      return const EmptyStateView(
        icon: Icons.category_outlined,
        title: 'No categories yet',
        message: 'Categories will appear here once available.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
      itemCount: _categories.length,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (_, i) => _DepartmentCard(
        category: _categories[i],
        accent: _accents[i % _accents.length],
      ),
    );
  }
}

class _DepartmentAccent {
  final Color bg;
  final IconData icon;
  const _DepartmentAccent({required this.bg, required this.icon});
}

class _DepartmentCard extends StatelessWidget {
  final CategoryModel category;
  final _DepartmentAccent accent;

  const _DepartmentCard({required this.category, required this.accent});

  @override
  Widget build(BuildContext context) {
    final subs = category.children.take(6).toList();
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CategoryProductsScreen(
            categoryId: category.id,
            categoryName: category.name,
            accentColor: accent.bg,
          ),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: kCardBorder, width: 0.8),
          boxShadow: [
            BoxShadow(
              color: kInk.withValues(alpha: 0.04),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.bg,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: accent.bg.withValues(alpha: 0.30),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Icon(accent.icon, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'DEPARTMENT',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: kBlueAccent,
                            letterSpacing: 1.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: kInk,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: accent.bg, size: 24),
                ],
              ),
              const SizedBox(height: 16),
              if (subs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'No subcategories yet.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: kMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 110,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.zero,
                    itemCount: subs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) =>
                        _SubThumb(sub: subs[i], accent: accent.bg),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubThumb extends StatelessWidget {
  final SubCategoryModel sub;
  final Color accent;

  const _SubThumb({required this.sub, required this.accent});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CategoryProductsScreen(
              categoryId: sub.id,
              categoryName: sub.name,
              accentColor: accent,
            ),
          ),
        );
      },
      child: SizedBox(
        width: 78,
        child: Column(
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: kPageBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kCardBorder, width: 0.8),
              ),
              clipBehavior: Clip.antiAlias,
              child: sub.logoPath != null
                  ? CachedNetworkImage(
                      imageUrl: sub.logoPath!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: kPillBg),
                      errorWidget: (_, __, ___) => Container(
                        color: kPillBg,
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.category_rounded,
                          color: accent,
                          size: 28,
                        ),
                      ),
                    )
                  : Container(
                      color: kPillBg,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.category_rounded,
                        color: accent,
                        size: 28,
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            Text(
              sub.name.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                color: kInk,
                letterSpacing: 0.6,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoriesPageShimmer extends StatelessWidget {
  const _CategoriesPageShimmer();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
        itemCount: 3,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (_, __) => const ShimmerBox(height: 180, radius: 24),
      ),
    );
  }
}
