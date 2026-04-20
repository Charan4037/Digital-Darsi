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
import '../../../utils/constants/string_constants.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../cart/bloc/cart_bloc.dart';
import '../../cart/bloc/cart_event.dart';
import '../../cart/bloc/cart_state.dart';
import '../../cart/screens/cart_screen.dart';
import '../../profile/screens/profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  final PageController _pageController = PageController();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  static const int _cartTabIndex = 2;

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index;
    });
    _pageController.jumpToPage(index);
    // Note: CartLoadRequested is dispatched from onPageChanged, not here,
    // to avoid double-firing the reload on a single tab tap.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      body: MultiBlocListener(
        listeners: [
          BlocListener<CartBloc, CartState>(
            listenWhen: (p, c) =>
                p.errorMessage != c.errorMessage && c.errorMessage != null,
            listener: (context, state) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content: Text(state.errorMessage ?? 'Something went wrong'),
                  backgroundColor: AppColors.errorColor,
                  behavior: SnackBarBehavior.floating,
                ));
            },
          ),
          BlocListener<CartBloc, CartState>(
            listenWhen: (p, c) => p.lastActionId != c.lastActionId,
            listener: (context, state) {
              final msg = state.lastActionMessage;
              if (msg == null || msg.isEmpty) return;
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content: Text(msg),
                  duration: const Duration(seconds: 2),
                  behavior: SnackBarBehavior.floating,
                ));
            },
          ),
        ],
        child: PageView(
          controller: _pageController,
          onPageChanged: (index) {
            setState(() {
              _currentIndex = index;
            });
            if (index == _cartTabIndex) {
              context.read<CartBloc>().add(const CartLoadRequested());
            }
          },
          children: const [
            _HomePage(),
            _CategoriesPage(),
            CartScreen(),
            ProfileScreen(),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceColor,
          border: const Border(
            top: BorderSide(color: AppColors.dividerColor, width: 0.6),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildBottomNavItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: StringConstants.home,
                  index: 0,
                ),
                _buildBottomNavItem(
                  icon: Icons.grid_view_outlined,
                  activeIcon: Icons.grid_view_rounded,
                  label: StringConstants.categories,
                  index: 1,
                ),
                BlocBuilder<CartBloc, CartState>(
                  buildWhen: (p, c) => p.itemCount != c.itemCount,
                  builder: (context, state) => _buildBottomNavItem(
                    icon: Icons.shopping_bag_outlined,
                    activeIcon: Icons.shopping_bag_rounded,
                    label: StringConstants.cart,
                    index: 2,
                    badgeCount: state.itemCount,
                  ),
                ),
                _buildBottomNavItem(
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  label: StringConstants.profile,
                  index: 3,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
    int badgeCount = 0,
  }) {
    final isActive = _currentIndex == index;

    return GestureDetector(
      onTap: () => _onTabTapped(index),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 64,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            badgeCount > 0
                ? Badge(
                    label: Text(
                      '$badgeCount',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                    child: Icon(
                      isActive ? activeIcon : icon,
                      color: isActive
                          ? AppColors.primaryColor
                          : AppColors.secondaryTextColor,
                      size: 24,
                    ),
                  )
                : Icon(
                    isActive ? activeIcon : icon,
                    color: isActive
                        ? AppColors.primaryColor
                        : AppColors.secondaryTextColor,
                    size: 24,
                  ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.1,
                color: isActive
                    ? AppColors.primaryColor
                    : AppColors.secondaryTextColor,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== HOME PAGE ====================

class _HomePage extends StatefulWidget {
  const _HomePage({Key? key}) : super(key: key);

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> with TickerProviderStateMixin {
  final ApiService _api = ApiService();

  List<CategoryModel> _mainCategories = [];
  int _selectedMainCategoryIndex = 0;
  bool _loadingCategories = true;
  String? _categoryError;

  List<SubCategoryModel> _subCategories = [];
  List<ProductModel> _products = [];
  bool _loadingProducts = false;
  String? _productError;

  // ── Banners (server-driven promotional slides) ──
  List<BannerModel> _banners = const [];
  bool _loadingBanners = true;
  final PageController _bannerController = PageController();
  int _bannerIndex = 0;
  Timer? _bannerAutoScrollTimer;

  // Theme animation
  late AnimationController _themeAnimController;
  late Animation<Color?> _primaryColorAnim;
  late Animation<Color?> _primaryDarkColorAnim;
  CategoryTheme _currentTheme = CategoryTheme.themes[0];

  @override
  void initState() {
    super.initState();
    _themeAnimController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _primaryColorAnim = ColorTween(
      begin: _currentTheme.primary,
      end: _currentTheme.primary,
    ).animate(CurvedAnimation(
      parent: _themeAnimController,
      curve: Curves.easeInOut,
    ));
    _primaryDarkColorAnim = ColorTween(
      begin: _currentTheme.primaryDark,
      end: _currentTheme.primaryDark,
    ).animate(CurvedAnimation(
      parent: _themeAnimController,
      curve: Curves.easeInOut,
    ));
    _loadMainCategories();
    _loadBanners();
  }

  @override
  void dispose() {
    _themeAnimController.dispose();
    _bannerAutoScrollTimer?.cancel();
    _bannerController.dispose();
    super.dispose();
  }

  Future<void> _loadBanners() async {
    setState(() => _loadingBanners = true);
    try {
      final banners = await _api.getBanners(placement: 'home');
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

  /// Rotate banners every 4s when there's more than one. Cancelled automatically
  /// on dispose or whenever the banner list changes.
  void _startBannerAutoScroll() {
    _bannerAutoScrollTimer?.cancel();
    if (_banners.length < 2) return;
    _bannerAutoScrollTimer =
        Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_bannerController.hasClients) return;
      final next = (_bannerIndex + 1) % _banners.length;
      _bannerController.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  void _animateToTheme(CategoryTheme newTheme) {
    _primaryColorAnim = ColorTween(
      begin: _currentTheme.primary,
      end: newTheme.primary,
    ).animate(CurvedAnimation(
      parent: _themeAnimController,
      curve: Curves.easeInOut,
    ));
    _primaryDarkColorAnim = ColorTween(
      begin: _currentTheme.primaryDark,
      end: newTheme.primaryDark,
    ).animate(CurvedAnimation(
      parent: _themeAnimController,
      curve: Curves.easeInOut,
    ));
    _themeAnimController.forward(from: 0).then((_) {
      _currentTheme = newTheme;
    });
  }

  Future<void> _loadMainCategories() async {
    setState(() {
      _loadingCategories = true;
      _categoryError = null;
    });
    try {
      final categories = await _api.getMainCategories();
      setState(() {
        _mainCategories = categories;
        _loadingCategories = false;
      });
      if (categories.isNotEmpty) {
        _onMainCategorySelected(0);
      }
    } catch (e) {
      setState(() {
        _loadingCategories = false;
        _categoryError = e.toString();
      });
    }
  }

  void _onMainCategorySelected(int index) {
    if (index == _selectedMainCategoryIndex && _subCategories.isNotEmpty) return;
    final newTheme = CategoryTheme.getTheme(index);
    _animateToTheme(newTheme);
    setState(() {
      _selectedMainCategoryIndex = index;
      _subCategories = _mainCategories[index].children;
    });
    _loadProducts(_mainCategories[index].id);
  }

  Future<void> _loadProducts(int categoryId) async {
    setState(() {
      _loadingProducts = true;
      _productError = null;
    });
    try {
      final products = await _api.getAllCategoryProducts(categoryId);
      setState(() {
        _products = products;
        _loadingProducts = false;
      });
    } catch (e) {
      setState(() {
        _loadingProducts = false;
        _productError = e.toString();
      });
    }
  }

  IconData _getStoreIcon(String? slug) {
    switch (slug) {
      case 'build-store':
        return Icons.construction_rounded;
      case 'food-store':
        return Icons.restaurant_rounded;
      case 'local-store':
        return Icons.storefront_rounded;
      case 'local-services':
        return Icons.home_repair_service_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _themeAnimController,
      builder: (context, _) {
        final primaryColor = _primaryColorAnim.value ?? _currentTheme.primary;
        final primaryDark =
            _primaryDarkColorAnim.value ?? _currentTheme.primaryDark;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
          ),
          child: Column(
            children: [
              // ── THEMED HEADER ──
              _buildHeader(primaryColor, primaryDark),

              // ── SCROLLABLE BODY ──
              Expanded(
                child: RefreshIndicator(
                  color: primaryColor,
                  onRefresh: () async {
                    await Future.wait<void>([
                      _loadMainCategories(),
                      _loadBanners(),
                    ]);
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      _buildBannerSection(primaryColor),
                      if (_subCategories.isNotEmpty)
                        _buildSubCategoriesGrid(primaryColor),
                      _buildProductsSection(primaryColor),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ═══════════════════════════════════════════════════════════
  //  HEADER  — location / search / store tabs
  // ═══════════════════════════════════════════════════════════
  Widget _buildHeader(Color primaryColor, Color primaryDark) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceColor,
        border: Border(
          bottom: BorderSide(color: AppColors.dividerColor, width: 0.8),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Location row ──
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {},
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: primaryColor.withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.bolt_rounded,
                                          size: 12, color: primaryColor),
                                      const SizedBox(width: 2),
                                      Text(
                                        '15 MIN',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: primaryColor,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'Deliver to',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.secondaryTextColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Row(
                              children: [
                                Icon(Icons.location_on_rounded,
                                    color: AppColors.textColor, size: 18),
                                SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Home — Select address',
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: AppColors.textColor,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Icon(Icons.keyboard_arrow_down_rounded,
                                    color: AppColors.textColor, size: 20),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    _headerIcon(Icons.notifications_none_rounded),
                    const SizedBox(width: 10),
                    _headerIcon(Icons.favorite_border_rounded),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // ── Search bar ──
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: GestureDetector(
                  onTap: () {},
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: AppColors.dividerColor, width: 0.8),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        const Icon(Icons.search_rounded,
                            color: AppColors.secondaryTextColor, size: 22),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Search for products, brands...',
                            style: TextStyle(
                              color: AppColors.secondaryTextColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Container(
                            width: 1,
                            height: 22,
                            color: AppColors.surfaceMutedDark),
                        const SizedBox(width: 12),
                        Icon(Icons.mic_rounded,
                            color: primaryColor, size: 20),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // ── Store tabs (segmented) ──
              _buildStoreTabs(primaryColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerIcon(IconData icon) {
    return GestureDetector(
      onTap: () {},
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.dividerColor, width: 0.8),
        ),
        child: Icon(icon, color: AppColors.textColor, size: 20),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  //  STORE TABS  — horizontal pill chips
  // ═══════════════════════════════════════════════════════════
  Widget _buildStoreTabs(Color primaryColor) {
    if (_loadingCategories) {
      return const CategoryChipsShimmer();
    }
    if (_categoryError != null) {
      return SizedBox(
        height: 44,
        child: Center(
          child: GestureDetector(
            onTap: _loadMainCategories,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.error_outline_rounded,
                    size: 16, color: AppColors.errorColor),
                SizedBox(width: 6),
                Text('Something went wrong — tap to retry',
                    style: TextStyle(
                        color: AppColors.textColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      );
    }
    if (_mainCategories.isEmpty) {
      return const SizedBox(
        height: 44,
        child: Center(
          child: Text(
            'No stores available',
            style: TextStyle(
              color: AppColors.secondaryTextColor,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: _mainCategories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final cat = _mainCategories[index];
          final isSelected = index == _selectedMainCategoryIndex;

          return GestureDetector(
            onTap: () => _onMainCategorySelected(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.textColor
                    : AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected
                      ? AppColors.textColor
                      : AppColors.dividerColor,
                  width: 0.8,
                ),
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _getStoreIcon(cat.slug),
                    size: 18,
                    color: isSelected
                        ? Colors.white
                        : AppColors.secondaryTextColor,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    cat.name,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? Colors.white
                          : AppColors.textColor,
                      letterSpacing: -0.1,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  //  SUB-CATEGORIES GRID
  // ═══════════════════════════════════════════════════════════
  // ═══════════════════════════════════════════════════════════
  //  PROMO BANNER (dynamic, server-driven)
  // ═══════════════════════════════════════════════════════════

  /// Top-of-home banner section. When the backend returns banners we render
  /// them as a swipeable carousel with page indicators and auto-rotation.
  /// While loading we render a subtle shimmer placeholder, and if the API
  /// returns empty we fall back to [_buildPromoBanner] so the home screen
  /// never looks blank during a backend outage.
  Widget _buildBannerSection(Color primaryColor) {
    if (_loadingBanners && _banners.isEmpty) {
      return _buildBannerSkeleton();
    }
    if (_banners.isEmpty) {
      return _buildPromoBanner(primaryColor);
    }
    return _buildBannerCarousel(primaryColor);
  }

  Widget _buildBannerSkeleton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Container(
        height: 136,
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }

  Widget _buildBannerCarousel(Color primaryColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Column(
        children: [
          SizedBox(
            height: 136,
            child: PageView.builder(
              controller: _bannerController,
              itemCount: _banners.length,
              onPageChanged: (i) => setState(() => _bannerIndex = i),
              itemBuilder: (context, index) => _DynamicBannerCard(
                banner: _banners[index],
                accentColor: primaryColor,
                onTap: () => _onBannerTapped(_banners[index]),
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
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active
                        ? primaryColor
                        : AppColors.dividerColor,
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

  /// Resolves a banner's `linkType` to an in-app action. Today we only wire
  /// up `category` navigation — the home tab already hosts categories, so a
  /// category link just scrolls the main-category tab strip. Product/url links
  /// are logged for now and can be hooked up once product-detail routing lands.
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
            '[Home] Banner ${banner.id} tapped (linkType=${banner.linkType.name})');
        break;
    }
  }

  /// Hardcoded fallback banner — displayed only when the backend returns no
  /// banners for the home placement (e.g. during a misconfig or outage) so
  /// the top of the home screen never appears blank.
  Widget _buildPromoBanner(Color primaryColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Container(
        height: 136,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              primaryColor,
              Color.lerp(primaryColor, AppColors.textColor, 0.35)!,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: primaryColor.withValues(alpha: 0.25),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Decorative circles
            Positioned(
              right: -30,
              top: -30,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              right: 40,
              bottom: -20,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'LIMITED TIME',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Up to 40% OFF',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'On your first order',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  //  SUB-CATEGORIES  (circular icons)
  // ═══════════════════════════════════════════════════════════
  Widget _buildSubCategoriesGrid(Color primaryColor) {
    final screenWidth = MediaQuery.of(context).size.width;
    const double hPad = 20;
    const double gap = 12;
    final tileWidth = (screenWidth - (hPad * 2) - (gap * 3)) / 4;
    final circleSize = tileWidth.clamp(60.0, 76.0);
    final tileHeight = circleSize + 38;
    final itemCount = _subCategories.length > 8 ? 8 : _subCategories.length;
    final rowCount = (itemCount / 4).ceil();
    final gridHeight = rowCount * tileHeight + (rowCount - 1) * 14;

    return Padding(
      padding: const EdgeInsets.fromLTRB(hPad, 24, hPad, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Shop by Category',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textColor,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {},
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: AppColors.dividerColor, width: 0.8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View all',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textColor,
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(Icons.arrow_forward_rounded,
                          size: 13, color: AppColors.textColor),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          SizedBox(
            height: gridHeight,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 14,
                crossAxisSpacing: gap,
                mainAxisExtent: tileHeight,
              ),
              itemCount: itemCount,
              itemBuilder: (context, index) {
                final sub = _subCategories[index];
                // Soft rotation of brand-coherent pastels (all very light)
                final pastels = [
                  const Color(0xFFFEF2F0),
                  const Color(0xFFECFDF5),
                  const Color(0xFFEEF2FF),
                  const Color(0xFFFAF5FF),
                  const Color(0xFFFFFBEB),
                  const Color(0xFFF0FDFA),
                  const Color(0xFFFDF2F8),
                  const Color(0xFFF5F3FF),
                ];
                final iconTints = [
                  const Color(0xFFE85C4B),
                  const Color(0xFF059669),
                  const Color(0xFF4F46E5),
                  const Color(0xFF9333EA),
                  const Color(0xFFD97706),
                  const Color(0xFF0D9488),
                  const Color(0xFFDB2777),
                  const Color(0xFF7C3AED),
                ];
                final bg = pastels[index % pastels.length];
                final tint = iconTints[index % iconTints.length];

                return InkWell(
                  borderRadius: BorderRadius.circular(circleSize / 2),
                  onTap: () => _loadProducts(sub.id),
                  child: Column(
                    children: [
                      Container(
                        width: circleSize,
                        height: circleSize,
                        decoration: BoxDecoration(
                          color: bg,
                          shape: BoxShape.circle,
                        ),
                        clipBehavior: Clip.antiAlias,
                        padding: EdgeInsets.all(circleSize * 0.18),
                        child: sub.logoPath != null
                            ? CachedNetworkImage(
                                imageUrl: sub.logoPath!,
                                fit: BoxFit.contain,
                                placeholder: (_, __) => Icon(
                                  Icons.image_outlined,
                                  color: tint.withValues(alpha: 0.4),
                                  size: circleSize * 0.4,
                                ),
                                errorWidget: (_, __, ___) => Icon(
                                  Icons.category_rounded,
                                  color: tint,
                                  size: circleSize * 0.42,
                                ),
                              )
                            : Icon(
                                Icons.category_rounded,
                                color: tint,
                                size: circleSize * 0.42,
                              ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 30,
                        child: Text(
                          sub.name,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textColor,
                            height: 1.25,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  //  PRODUCTS SECTION  (title + grid)
  // ═══════════════════════════════════════════════════════════
  Widget _buildProductsSection(Color primaryColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Just for you',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textColor,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _mainCategories.isNotEmpty
                          ? 'Curated picks from ${_mainCategories[_selectedMainCategoryIndex].name}'
                          : 'Trending products',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.secondaryTextColor,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Content
          if (_loadingProducts)
            const ProductGridShimmer(itemCount: 4)
          else if (_productError != null)
            SizedBox(
              height: 260,
              child: ErrorStateView(
                message: 'We couldn\'t load products right now.',
                onRetry: () {
                  if (_mainCategories.isNotEmpty) {
                    _loadProducts(
                        _mainCategories[_selectedMainCategoryIndex].id);
                  }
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
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 18,
                childAspectRatio: 0.54,
              ),
              itemCount: _products.length,
              itemBuilder: (context, index) => _ProductCard(
                product: _products[index],
                accentColor: primaryColor,
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  PRODUCT CARD
// ═══════════════════════════════════════════════════════════
class _ProductCard extends StatelessWidget {
  final ProductModel product;
  final Color accentColor;

  const _ProductCard({
    Key? key,
    required this.product,
    required this.accentColor,
  }) : super(key: key);

  void _onAddToCart(BuildContext context) {
    context
        .read<CartBloc>()
        .add(CartItemAdded(productId: product.id, quantity: 1));
  }

  @override
  Widget build(BuildContext context) {
    final hasDiscount = product.discountPercent > 0;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Image area with overlayed favorite ──
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFFF7F7F8),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: product.baseImage != null
                          ? CachedNetworkImage(
                              imageUrl: product.baseImage!,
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
                              errorWidget: (_, url, error) {
                                debugPrint('[IMG] Failed: $url — $error');
                                return const Icon(Icons.broken_image_outlined,
                                    size: 32,
                                    color: AppColors.tertiaryTextColor);
                              },
                            )
                          : const Icon(Icons.image_outlined,
                              size: 32, color: AppColors.tertiaryTextColor),
                    ),
                  ),
                  if (hasDiscount)
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.accentColor,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.accentColor
                                  .withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Text(
                          '-${product.discountPercent}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: AppColors.dividerColor, width: 0.8),
                      ),
                      child: const Icon(Icons.favorite_border_rounded,
                          size: 16, color: AppColors.textColor),
                    ),
                  ),
                  if (!product.inStock)
                    Positioned.fill(
                      child: Container(
                        color: Colors.white.withValues(alpha: 0.78),
                        alignment: Alignment.center,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.textColor,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('OUT OF STOCK',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // ── Details ──
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Rating chip
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.successColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '4.3',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.successColor,
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(Icons.star_rounded,
                            size: 11, color: AppColors.successColor),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    product.name,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textColor,
                      height: 1.3,
                      letterSpacing: -0.1,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Spacer(),
                  // Price row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '\u20B9${product.effectivePrice.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textColor,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (product.oldPrice != null) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '\u20B9${product.oldPrice!.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.tertiaryTextColor,
                              decoration: TextDecoration.lineThrough,
                              decorationColor: AppColors.tertiaryTextColor,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Full-width ADD button or qty stepper when in cart
                  BlocBuilder<CartBloc, CartState>(
                    buildWhen: (p, c) {
                      final prevItem = _findCartItem(p.cart, product.id);
                      final currItem = _findCartItem(c.cart, product.id);
                      final prevQty = prevItem?.quantity ?? 0;
                      final currQty = currItem?.quantity ?? 0;
                      final prevItemId = prevItem?.id;
                      final currItemId = currItem?.id;
                      final wasAdding = p.addingProductId == product.id;
                      final isAdding = c.addingProductId == product.id;
                      return prevQty != currQty ||
                          prevItemId != currItemId ||
                          wasAdding != isAdding;
                    },
                    builder: (context, state) {
                      final cartItem = _findCartItem(state.cart, product.id);
                      final isAdding = state.addingProductId == product.id;
                      if (cartItem != null && !isAdding) {
                        return _HomeQuantityStepper(item: cartItem);
                      }
                      final disabled = !product.inStock || isAdding;
                      return SizedBox(
                        width: double.infinity,
                        height: 34,
                        child: Material(
                          color: disabled
                              ? AppColors.surfaceMuted
                              : AppColors.textColor,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: disabled
                                ? null
                                : () => _onAddToCart(context),
                            child: Center(
                              child: isAdding
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.add_shopping_cart_rounded,
                                          size: 14,
                                          color: disabled
                                              ? AppColors.tertiaryTextColor
                                              : Colors.white,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'ADD',
                                          style: TextStyle(
                                            color: disabled
                                                ? AppColors.tertiaryTextColor
                                                : Colors.white,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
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
                ],
              ),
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

class _HomeQuantityStepper extends StatelessWidget {
  final CartItemModel item;

  const _HomeQuantityStepper({Key? key, required this.item}) : super(key: key);

  void _change(BuildContext context, int delta) {
    final next = item.quantity + delta;
    if (next < 1) {
      context.read<CartBloc>().add(CartItemRemoved(item.id));
      return;
    }
    context
        .read<CartBloc>()
        .add(CartItemQuantityChanged(cartItemId: item.id, quantity: next));
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 34,
      child: Material(
        color: AppColors.textColor,
        borderRadius: BorderRadius.circular(10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _StepButton(
              icon: Icons.remove_rounded,
              onTap: () => _change(context, -1),
            ),
            Text(
              '${item.quantity}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
            _StepButton(
              icon: Icons.add_rounded,
              onTap: () => _change(context, 1),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _StepButton({Key? key, required this.icon, required this.onTap})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 40,
        height: 34,
        alignment: Alignment.center,
        child: Icon(icon, size: 18, color: Colors.white),
      ),
    );
  }
}

// ==================== CATEGORIES PAGE ====================

class _CategoriesPage extends StatefulWidget {
  const _CategoriesPage({Key? key}) : super(key: key);

  @override
  _CategoriesPageState createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<_CategoriesPage> {
  final ApiService _api = ApiService();
  List<CategoryModel> _categories = [];
  int _selectedIndex = 0;
  bool _loading = true;
  String? _error;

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
      setState(() {
        _categories = categories;
        _selectedIndex = 0;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  IconData _getStoreIcon(String? slug) {
    switch (slug) {
      case 'build-store':
        return Icons.construction_rounded;
      case 'food-store':
        return Icons.restaurant_rounded;
      case 'local-store':
        return Icons.storefront_rounded;
      case 'local-services':
        return Icons.home_repair_service_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.backgroundColor,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            Expanded(
              child: _loading
                  ? const _CategoriesSidebarShimmer()
                  : _error != null
                      ? ErrorStateView(
                          message: 'We couldn\'t load categories right now.',
                          onRetry: _loadCategories,
                        )
                      : _categories.isEmpty
                          ? const EmptyStateView(
                              icon: Icons.category_outlined,
                              title: 'No categories yet',
                              message:
                                  'Categories will appear here once available.',
                            )
                          : _buildContent(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: const BoxDecoration(
        color: AppColors.surfaceColor,
        border: Border(
          bottom: BorderSide(color: AppColors.dividerColor, width: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Explore',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.secondaryTextColor,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'All Categories',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppColors.textColor,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.dividerColor, width: 0.8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: const Row(
              children: [
                Icon(Icons.search_rounded,
                    color: AppColors.secondaryTextColor, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Search categories',
                    style: TextStyle(
                      color: AppColors.secondaryTextColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final selected = _categories[_selectedIndex];
    final theme = CategoryTheme.getTheme(_selectedIndex);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 96,
          child: _buildSidebar(),
        ),
        Expanded(child: _buildSubCategoryGrid(selected, theme)),
      ],
    );
  }

  Widget _buildSidebar() {
    return Container(
      color: AppColors.surfaceMuted.withValues(alpha: 0.5),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _categories.length,
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final theme = CategoryTheme.getTheme(index);
          final isSelected = index == _selectedIndex;
          return _SidebarItem(
            category: cat,
            theme: theme,
            isSelected: isSelected,
            icon: _getStoreIcon(cat.slug),
            onTap: () => setState(() => _selectedIndex = index),
          );
        },
      ),
    );
  }

  Widget _buildSubCategoryGrid(CategoryModel cat, CategoryTheme theme) {
    if (cat.children.isEmpty) {
      return const EmptyStateView(
        icon: Icons.inventory_2_outlined,
        title: 'No subcategories',
        message: 'Nothing to show here yet.',
      );
    }

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cat.name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textColor,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${cat.children.length} ${cat.children.length == 1 ? 'category' : 'categories'}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: theme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.88,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _SubCategoryCard(
                sub: cat.children[index],
                accent: theme.primary,
                tileIndex: index,
              ),
              childCount: cat.children.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final CategoryModel category;
  final CategoryTheme theme;
  final bool isSelected;
  final IconData icon;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.category,
    required this.theme,
    required this.isSelected,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.surfaceColor
              : Colors.transparent,
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(14),
            bottomRight: Radius.circular(14),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(2, 2),
                  ),
                ]
              : null,
        ),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 3,
              height: isSelected ? 40 : 0,
              decoration: BoxDecoration(
                color: theme.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                theme.primary,
                                Color.lerp(theme.primary,
                                    AppColors.textColor, 0.25)!,
                              ],
                            )
                          : null,
                      color: isSelected
                          ? null
                          : theme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: theme.primary.withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ]
                          : null,
                    ),
                    child: category.logoPath != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: CachedNetworkImage(
                              imageUrl: category.logoPath!,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Icon(
                                icon,
                                color: isSelected
                                    ? Colors.white
                                    : theme.primary,
                                size: 22,
                              ),
                            ),
                          )
                        : Icon(
                            icon,
                            color: isSelected ? Colors.white : theme.primary,
                            size: 22,
                          ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    category.name,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected
                          ? AppColors.textColor
                          : AppColors.secondaryTextColor,
                      height: 1.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubCategoryCard extends StatelessWidget {
  final SubCategoryModel sub;
  final Color accent;
  final int tileIndex;

  const _SubCategoryCard({
    required this.sub,
    required this.accent,
    required this.tileIndex,
  });

  static const List<Color> _pastels = [
    Color(0xFFFEF2F0),
    Color(0xFFECFDF5),
    Color(0xFFEEF2FF),
    Color(0xFFFAF5FF),
    Color(0xFFFFFBEB),
    Color(0xFFF0FDFA),
    Color(0xFFFDF2F8),
    Color(0xFFF5F3FF),
  ];

  @override
  Widget build(BuildContext context) {
    final bg = _pastels[tileIndex % _pastels.length];
    return Material(
      color: AppColors.surfaceColor,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {},
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.dividerColor, width: 0.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(15),
                      topRight: Radius.circular(15),
                    ),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: Center(
                    child: sub.logoPath != null
                        ? CachedNetworkImage(
                            imageUrl: sub.logoPath!,
                            fit: BoxFit.contain,
                            placeholder: (_, __) => Icon(
                              Icons.image_outlined,
                              color: accent.withValues(alpha: 0.35),
                              size: 36,
                            ),
                            errorWidget: (_, __, ___) => Icon(
                              Icons.category_rounded,
                              color: accent.withValues(alpha: 0.75),
                              size: 36,
                            ),
                          )
                        : Icon(
                            Icons.category_rounded,
                            color: accent.withValues(alpha: 0.75),
                            size: 40,
                          ),
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        sub.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textColor,
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: accent,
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
}

class _CategoriesSidebarShimmer extends StatelessWidget {
  const _CategoriesSidebarShimmer();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 96,
          child: Container(
            color: AppColors.surfaceMuted.withValues(alpha: 0.5),
            child: AppShimmer(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 12),
                itemCount: 6,
                itemBuilder: (_, __) => Padding(
                  padding: const EdgeInsets.symmetric(
                      vertical: 10, horizontal: 14),
                  child: Column(
                    children: const [
                      ShimmerBox(width: 44, height: 44, radius: 12),
                      SizedBox(height: 8),
                      ShimmerBox(width: 60, height: 10),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: AppShimmer(
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.88,
              ),
              itemCount: 6,
              itemBuilder: (_, __) => const ShimmerBox(
                height: double.infinity,
                radius: 16,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  DYNAMIC BANNER CARD
// ═══════════════════════════════════════════════════════════

/// Renders a single [BannerModel] as a full-width card inside the carousel.
/// Falls back progressively:
///   - If the banner has an image, show it as the background (with a scrim
///     when there's text on top for legibility).
///   - If not, use `backgroundColor` when supplied, else the screen accent.
///   - Text overlays (tagline / title / subtitle / CTA) are all optional.
class _DynamicBannerCard extends StatelessWidget {
  final BannerModel banner;
  final Color accentColor;
  final VoidCallback onTap;

  const _DynamicBannerCard({
    required this.banner,
    required this.accentColor,
    required this.onTap,
  });

  Color? get _parsedBg {
    final raw = banner.backgroundColor;
    if (raw == null || raw.isEmpty) return null;
    final hex = raw.startsWith('#') ? raw.substring(1) : raw;
    final parsed = int.tryParse(
        hex.length == 6 ? 'FF$hex' : hex,
        radix: 16);
    return parsed == null ? null : Color(parsed);
  }

  bool get _hasOverlayText =>
      (banner.title?.isNotEmpty ?? false) ||
      (banner.subtitle?.isNotEmpty ?? false) ||
      (banner.tagline?.isNotEmpty ?? false) ||
      (banner.ctaLabel?.isNotEmpty ?? false);

  @override
  Widget build(BuildContext context) {
    final bg = _parsedBg ?? accentColor;
    final hasImage = banner.imageUrl != null && banner.imageUrl!.isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: bg,
          gradient: hasImage
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    bg,
                    Color.lerp(bg, AppColors.textColor, 0.35)!,
                  ],
                ),
          boxShadow: [
            BoxShadow(
              color: bg.withValues(alpha: 0.25),
              blurRadius: 20,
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
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          banner.tagline!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    if (banner.title?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 10),
                      Text(
                        banner.title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          height: 1.1,
                        ),
                      ),
                    ],
                    if (banner.subtitle?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 4),
                      Text(
                        banner.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (banner.ctaLabel?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          banner.ctaLabel!,
                          style: TextStyle(
                            color: bg,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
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
    );
  }
}

