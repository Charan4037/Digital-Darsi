import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/category_model.dart';
import '../../../data/models/product_model.dart';
import '../../../utils/constants/string_constants.dart';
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
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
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
  }

  @override
  void dispose() {
    _themeAnimController.dispose();
    super.dispose();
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
            statusBarIconBrightness: Brightness.light,
          ),
          child: Column(
            children: [
              // ── THEMED HEADER ──
              _buildHeader(primaryColor, primaryDark),

              // ── SCROLLABLE BODY ──
              Expanded(
                child: RefreshIndicator(
                  color: primaryColor,
                  onRefresh: _loadMainCategories,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      if (_subCategories.isNotEmpty)
                        _buildSubCategoriesGrid(primaryColor),
                      _buildProductsSection(primaryColor),
                      const SizedBox(height: 24),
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
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [primaryDark, primaryColor],
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(20),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Location row ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 0),
                child: Row(
                  children: [
                    const Icon(Icons.location_on_rounded,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {},
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Delivery in 15 mins',
                              style: TextStyle(
                                fontSize: 11,
                                color: Color(0xBBFFFFFF),
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    'Home — Select address',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: Colors.white,
                                    size: 18),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    _headerIcon(Icons.notifications_none_rounded),
                    const SizedBox(width: 6),
                    _headerIcon(Icons.person_outline_rounded),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // ── Search bar (white) ──
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GestureDetector(
                  onTap: () {},
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded,
                            color: primaryColor, size: 22),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Search products, brands & more',
                            style: TextStyle(
                              color: AppColors.secondaryTextColor,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Container(
                            width: 1,
                            height: 20,
                            color: AppColors.borderColor),
                        const SizedBox(width: 10),
                        Icon(Icons.mic_none_rounded,
                            color: primaryColor, size: 20),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // ── Store tabs (horizontal pill chips) ──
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
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  //  STORE TABS  — horizontal pill chips
  // ═══════════════════════════════════════════════════════════
  Widget _buildStoreTabs(Color primaryColor) {
    if (_loadingCategories) {
      return const SizedBox(
        height: 38,
        child: Center(
            child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))),
      );
    }
    if (_categoryError != null) {
      return SizedBox(
        height: 38,
        child: Center(
          child: GestureDetector(
            onTap: _loadMainCategories,
            child: const Text('Tap to retry',
                style: TextStyle(color: Colors.white, fontSize: 13)),
          ),
        ),
      );
    }

    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _mainCategories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _mainCategories[index];
          final isSelected = index == _selectedMainCategoryIndex;

          return GestureDetector(
            onTap: () => _onMainCategorySelected(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color:
                    isSelected ? Colors.white : Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _getStoreIcon(cat.slug),
                    size: 18,
                    color: isSelected
                        ? primaryColor
                        : Colors.white,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    cat.name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? primaryColor
                          : Colors.white,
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
  static const List<Color> _tileBgColors = [
    Color(0xFFFFF3E0),
    Color(0xFFE8F5E9),
    Color(0xFFE3F2FD),
    Color(0xFFFCE4EC),
    Color(0xFFF3E5F5),
    Color(0xFFFFF8E1),
    Color(0xFFE0F2F1),
    Color(0xFFEDE7F6),
    Color(0xFFFBE9E7),
    Color(0xFFE8EAF6),
    Color(0xFFF1F8E9),
    Color(0xFFFFECB3),
  ];

  Widget _buildSubCategoriesGrid(Color primaryColor) {
    final screenWidth = MediaQuery.of(context).size.width;
    // 4 columns, 16px side padding, 10px gap between items
    final tileWidth = (screenWidth - 32 - 30) / 4; // ~78px on a 360 screen
    final tileHeight = tileWidth + 30; // tile image + 30 for text
    final itemCount = _subCategories.length > 8 ? 8 : _subCategories.length;
    final rowCount = (itemCount / 4).ceil();
    final gridHeight = rowCount * tileHeight + (rowCount - 1) * 10;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section header
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Shop by Category',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textColor,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {},
                child: Text(
                  'See all >',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: primaryColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Grid — fixed height to avoid overflow
          SizedBox(
            height: gridHeight,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: tileHeight,
              ),
              itemCount: itemCount,
              itemBuilder: (context, index) {
                final sub = _subCategories[index];
                final bgColor = _tileBgColors[index % _tileBgColors.length];

                return GestureDetector(
                  onTap: () => _loadProducts(sub.id),
                  child: Column(
                    children: [
                      // Square tile
                      Container(
                        width: tileWidth,
                        height: tileWidth,
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        clipBehavior: Clip.antiAlias,
                        padding: const EdgeInsets.all(10),
                        child: sub.logoPath != null
                            ? CachedNetworkImage(
                                imageUrl: sub.logoPath!,
                                fit: BoxFit.contain,
                                placeholder: (_, __) => Icon(
                                  Icons.image_outlined,
                                  color: primaryColor.withValues(alpha: 0.2),
                                  size: tileWidth * 0.4,
                                ),
                                errorWidget: (_, __, ___) => Icon(
                                  Icons.category_rounded,
                                  color: primaryColor.withValues(alpha: 0.4),
                                  size: tileWidth * 0.45,
                                ),
                              )
                            : Icon(
                                Icons.category_rounded,
                                color: primaryColor.withValues(alpha: 0.4),
                                size: tileWidth * 0.45,
                              ),
                      ),
                      const SizedBox(height: 4),
                      // Name — exactly 2 lines max
                      SizedBox(
                        height: 26,
                        child: Text(
                          sub.name,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textColor,
                            height: 1.2,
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
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Text(
            _mainCategories.isNotEmpty
                ? '${_mainCategories[_selectedMainCategoryIndex].name} Products'
                : 'Products',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textColor,
            ),
          ),
          const SizedBox(height: 10),

          // Content
          if (_loadingProducts)
            const SizedBox(
              height: 200,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_productError != null)
            SizedBox(
              height: 200,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 40, color: AppColors.secondaryTextColor),
                    const SizedBox(height: 8),
                    const Text('Failed to load products',
                        style:
                            TextStyle(color: AppColors.secondaryTextColor)),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () {
                        if (_mainCategories.isNotEmpty) {
                          _loadProducts(
                              _mainCategories[_selectedMainCategoryIndex].id);
                        }
                      },
                      child:
                          Text('Retry', style: TextStyle(color: primaryColor)),
                    ),
                  ],
                ),
              ),
            )
          else if (_products.isEmpty)
            const SizedBox(
              height: 160,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inventory_2_outlined,
                        size: 40, color: AppColors.secondaryTextColor),
                    SizedBox(height: 8),
                    Text('No products available yet',
                        style: TextStyle(
                            color: AppColors.secondaryTextColor,
                            fontSize: 14)),
                  ],
                ),
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.65,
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
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Image ──
          Expanded(
            flex: 5,
            child: Container(
              width: double.infinity,
              color: const Color(0xFFF8F8F8),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: product.baseImage != null
                          ? CachedNetworkImage(
                              imageUrl: product.baseImage!,
                              fit: BoxFit.contain,
                              placeholder: (_, __) => Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color:
                                        accentColor.withValues(alpha: 0.3),
                                  ),
                                ),
                              ),
                              errorWidget: (_, url, error) {
                                debugPrint('[IMG] Failed: $url — $error');
                                return const Icon(Icons.broken_image_outlined,
                                    size: 28,
                                    color: AppColors.secondaryTextColor);
                              },
                            )
                          : const Icon(Icons.image_outlined,
                              size: 28, color: AppColors.borderColor),
                    ),
                  ),
                  if (hasDiscount)
                    Positioned(
                      top: 6,
                      left: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: accentColor,
                          borderRadius: const BorderRadius.only(
                            topRight: Radius.circular(4),
                            bottomRight: Radius.circular(4),
                          ),
                        ),
                        child: Text(
                          '${product.discountPercent}% OFF',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                      child: const Icon(Icons.favorite_border_rounded,
                          size: 14, color: AppColors.secondaryTextColor),
                    ),
                  ),
                  if (!product.inStock)
                    Positioned.fill(
                      child: Container(
                        color: Colors.white.withValues(alpha: 0.7),
                        alignment: Alignment.center,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.grey[800],
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('OUT OF STOCK',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // ── Details ──
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textColor,
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                // Price + ADD
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '\u20B9${product.effectivePrice.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textColor,
                            ),
                          ),
                          if (product.oldPrice != null)
                            Text(
                              '\u20B9${product.oldPrice!.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.secondaryTextColor,
                                decoration: TextDecoration.lineThrough,
                                decorationColor: AppColors.secondaryTextColor,
                              ),
                            ),
                        ],
                      ),
                    ),
                    BlocBuilder<CartBloc, CartState>(
                      buildWhen: (p, c) {
                        final wasAdding = p.addingProductId == product.id;
                        final isAdding = c.addingProductId == product.id;
                        return wasAdding != isAdding;
                      },
                      builder: (context, state) {
                        final isAdding = state.addingProductId == product.id;
                        final disabled = !product.inStock || isAdding;
                        return SizedBox(
                          height: 28,
                          child: Material(
                            color: disabled
                                ? accentColor.withValues(alpha: 0.5)
                                : accentColor,
                            borderRadius: BorderRadius.circular(6),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: disabled
                                  ? null
                                  : () => _onAddToCart(context),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                child: Center(
                                  child: isAdding
                                      ? const SizedBox(
                                          width: 12,
                                          height: 12,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text(
                                          'ADD',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _api.getMainCategories();
      setState(() {
        _categories = categories;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'All Categories',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.textColor,
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _categories.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final cat = _categories[index];
                      final theme = CategoryTheme.getTheme(index);
                      return ExpansionTile(
                        tilePadding:
                            const EdgeInsets.symmetric(horizontal: 16),
                        childrenPadding: const EdgeInsets.only(
                            left: 32, right: 16, bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                              color: theme.primary.withValues(alpha: 0.2)),
                        ),
                        collapsedShape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: AppColors.borderColor),
                        ),
                        backgroundColor: AppColors.surfaceColor,
                        collapsedBackgroundColor: AppColors.surfaceColor,
                        leading: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: theme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: cat.logoPath != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: CachedNetworkImage(
                                    imageUrl: cat.logoPath!,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => Icon(
                                      Icons.category_rounded,
                                      color: theme.primary,
                                    ),
                                  ),
                                )
                              : Icon(
                                  Icons.category_rounded,
                                  color: theme.primary,
                                ),
                        ),
                        title: Text(
                          cat.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textColor,
                          ),
                        ),
                        subtitle: Text(
                          '${cat.childCount} subcategories',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.secondaryTextColor,
                          ),
                        ),
                        children: cat.children.map((sub) {
                          return ListTile(
                            dense: true,
                            leading: Icon(Icons.subdirectory_arrow_right,
                                size: 18, color: theme.primary),
                            title: Text(
                              sub.name,
                              style: const TextStyle(fontSize: 14),
                            ),
                            onTap: () {},
                          );
                        }).toList(),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

