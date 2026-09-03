import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../main.dart' show appRouteObserver;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/home_refresh_signal.dart';
import '../../../data/services/deep_link_service.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../data/services/roadblock_session_gate.dart';
import '../../../data/models/banner_model.dart';
import '../../../data/models/cart_model.dart';
import '../../../data/models/category_model.dart';
import '../../../data/models/product_model.dart';
import '../../../data/models/roadblock_model.dart';
import '../widgets/roadblock_popup.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/core/variant_quantity.dart';
import '../../../utils/locale/locale_service.dart';
import '../../../utils/theme/app_colors.dart';
import '../../../utils/constants/string_constants.dart';
import '../../cart/bloc/cart_bloc.dart';
import '../../cart/bloc/cart_event.dart';
import '../../cart/bloc/cart_state.dart';
import '../../admin/screens/admin_order_detail_screen.dart';
import '../../cart/screens/cart_screen.dart';
import '../../notifications/screens/notifications_screen.dart';
import '../../orders/screens/order_detail_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../../wishlist/bloc/wishlist_bloc.dart';
import '../../wishlist/bloc/wishlist_event.dart';
import '../../wishlist/bloc/wishlist_state.dart';
import 'category_products_screen.dart';
import 'product_details_screen.dart';
import 'search_screen.dart';
import 'variant_picker_sheet.dart';
import 'vendor_store_screen.dart';
import 'flipkart_category_icon.dart';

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

class _HomeScreenState extends State<HomeScreen>
    with RouteAware, WidgetsBindingObserver {
  int _currentIndex = 0;

  // Nav indices:   0=Home, 1=Categories, 2=Cart (push-only), 3=Profile
  // Stack indices: 0=Home, 1=Categories, 2=Profile
  // Cart is NOT a persistent tab — it is pushed over the shell via the root
  // navigator so the bottom nav does not appear on cart/checkout screens.
  final List<GlobalKey<NavigatorState>> _navKeys = List.generate(
    3,
    (_) => GlobalKey<NavigatorState>(),
  );

  // Used to call scrollToTop()/refreshUnreadCount() on the home page.
  final _homePageKey = GlobalKey<_HomePageState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = DeepLinkService.instance.pendingUrlKey;
      if (pending != null) {
        DeepLinkService.instance.clearPending();
        RoadblockSessionGate.suppressForThisLaunch();
        _openProductFromDeepLink(pending);
      }
      // Cold start via a tapped push notification (app was terminated) —
      // PushNotificationService.initialize() captured this before the UI
      // existed to navigate anywhere; consume it now that we can.
      final pendingTap = PushNotificationService.instance.consumePendingTap();
      if (pendingTap != null) {
        RoadblockSessionGate.suppressForThisLaunch();
        _handlePushTap(pendingTap);
      }
    });
    DeepLinkService.instance.startListening(_openProductFromDeepLink);
    // Foreground/background tap on a push (app already running) — see
    // PushNotificationService._onMessageOpened. Every push currently routed
    // through NotificationService also gets an in-app inbox row, so simply
    // opening the inbox surfaces whatever was tapped without needing
    // per-type deep-link routing here.
    PushNotificationService.instance.tapStream.addListener(_onPushTapped);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    appRouteObserver.subscribe(this, ModalRoute.of(context)!);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appRouteObserver.unsubscribe(this);
    DeepLinkService.instance.stopListening();
    PushNotificationService.instance.tapStream.removeListener(_onPushTapped);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // main.dart's resume handler marks HomeRefreshSignal dirty (and resets
    // the HTTP clients / invalidates the categories cache) once the app has
    // been backgrounded long enough that cached data may be stale — this is
    // the other half of that: Home only ever fetched its categories/banners
    // once in _HomePageState.initState, with nothing to re-trigger it on
    // resume, so a stuck or stale fetch would otherwise sit there forever.
    if (state == AppLifecycleState.resumed && HomeRefreshSignal.consumeDirty()) {
      _homePageKey.currentState?.refreshCatalogData(preserveSelection: true);
    }
  }

  void _onPushTapped() {
    final data = PushNotificationService.instance.tapStream.value;
    if (data == null) return;
    _handlePushTap(data);
  }

  /// Routes a tapped push by its `type` — mirrors the in-app inbox's own
  /// per-type routing (see NotificationsScreen._openNotification) so a push
  /// tap lands in the same place as tapping its inbox row would, instead of
  /// always opening the generic inbox first. Falls back to the inbox for
  /// every other type, or if the specific target can't be resolved (order
  /// missing/inaccessible, admin access revoked mid-session, etc.).
  Future<void> _handlePushTap(Map<String, dynamic> data) async {
    switch (data['type']) {
      case 'admin.order.placed':
        final orderId = int.tryParse('${data['orderId']}');
        if (orderId != null && await AuthStorage.instance.getIsAdmin()) {
          if (!mounted) return;
          Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => AdminOrderDetailScreen(orderId: orderId),
            ),
          );
          return;
        }
        break;

      case 'order.placed':
        final orderId = int.tryParse('${data['orderId']}');
        if (orderId != null) {
          final order = await ApiService().getCustomerOrderDetail(orderId);
          if (order != null) {
            if (!mounted) return;
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(
                builder: (_) => OrderDetailScreen(order: order),
              ),
            );
            return;
          }
        }
        break;
    }
    _openNotifications();
  }

  void _openNotifications() {
    if (!mounted) return;
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }

  // Called when a root-navigator route (cart / checkout / order-success) is
  // popped and HomeScreen becomes the top route again.
  @override
  void didPopNext() {
    if (_currentIndex == 0) {
      _homePageKey.currentState?.scrollToTop();
    }
    // Covers returning from NotificationsScreen (which marks everything
    // read on open) as well as any other route that might have changed
    // read state — cheap enough to just always re-check.
    _homePageKey.currentState?.refreshUnreadCount();
    // Only refetch categories/banners when an admin screen actually changed
    // their sort order — not on every pop (e.g. returning from Cart), which
    // would otherwise refetch and flicker for no reason.
    if (HomeRefreshSignal.consumeDirty()) {
      _homePageKey.currentState?.refreshCatalogData(preserveSelection: false);
    }
  }

  void _openProductFromDeepLink(String urlKey) {
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => ProductDetailsScreen(urlKey: urlKey)),
    );
  }

  int _navToStack(int navIndex) => navIndex == 3 ? 2 : navIndex;

  void _onTabTapped(int index) {
    if (index == 2) {
      // Cart: load fresh data then push as a full-screen route outside the shell.
      context.read<CartBloc>().add(const CartLoadRequested());
      Navigator.of(
        context,
        rootNavigator: true,
      ).push(MaterialPageRoute(builder: (_) => const CartScreen()));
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
    final media = MediaQuery.of(context);
    final clampedScaler = media.textScaler.clamp(
      minScaleFactor: 0.8,
      maxScaleFactor: 1.15,
    );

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
        body: MediaQuery(
          // Strip the bottom inset here to mirror what Scaffold normally
          // does for its body when a bottomNavigationBar is present. `media`
          // was captured above via MediaQuery.of(context) before this
          // Scaffold existed, so it still carries the raw device bottom
          // inset (e.g. gesture-nav height). Left untouched, that raw inset
          // gets re-injected into every tab/pushed screen below, so any
          // nested SafeArea(bottom: true) (e.g. ProductDetailsScreen) pads
          // again for space the real _BottomNav already occupies — showing
          // up as an empty grey strip above the nav bar.
          data: media.copyWith(
            textScaler: clampedScaler,
            padding: media.padding.copyWith(bottom: 0),
          ),
          child: MultiBlocListener(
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
              BlocListener<WishlistBloc, WishlistState>(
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
              BlocListener<WishlistBloc, WishlistState>(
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
            ],
            // IndexedStack keeps every tab alive (state preserved) and shows
            // the active one. Cart is excluded — it is a root-navigator push.
            child: IndexedStack(
              index: _navToStack(_currentIndex),
              children: [
                _tabNavigator(0, _HomePage(key: _homePageKey)),
                _tabNavigator(1, const _CategoriesPage()),
                _tabNavigator(2, const ProfileScreen()),
              ],
            ),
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
const double _kCategoryStripHeight = 96;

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
  const _HomePage({super.key});

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
  final ApiService _api = ApiService();

  // Android is free to kill the whole app process while it's backgrounded
  // (common under memory pressure, or on battery-aggressive OEM builds) —
  // reopening it then cold-starts straight through SplashScreen, wiping
  // every bit of in-memory state, including which store tab was selected.
  // Persisting the slug here (and reading it back below on the first load
  // this process) is what makes reopening the app land back on "Food
  // Store" instead of always resetting to the first tab — the same
  // behavior major shopping apps give you.
  static const _lastStoreSlugKey = 'last_selected_store_slug';

  List<CategoryModel> _mainCategories = [];
  int _selectedMainCategoryIndex = 0;
  // Tracks the selected store's identity (not just its index) so a reorder
  // that changes which store sits at a given index — see _loadMainCategories
  // — doesn't get mistaken for "still the same store" by _onMainCategorySelected.
  int? _selectedStoreId;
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

  // Drives the dot on the bell icon in _buildTopBar. 0 (no badge) for
  // guests too — getUnreadNotificationCount() just returns 0 on a 401
  // rather than erroring.
  int _unreadNotifications = 0;

  // Sub-categories of the active category tab — shown as tappable tiles on
  // Home so the user can drill deeper. Empty for "All" or a leaf category.
  List<BrowseSubcategory> _subcategoryTiles = const [];

  // Server-driven promo banners
  List<BannerModel> _banners = const [];
  bool _loadingBanners = true;
  final PageController _bannerController = PageController();
  int _bannerIndex = 0;
  Timer? _bannerAutoScrollTimer;
  // Guards against stale concurrent banner responses (same pattern as _currentCategoryId).
  String? _currentBannerStoreSlug;

  Color _storeThemeColor(String? slug) {
    return CategoryTheme.forSlug(slug).primary;
  }

  Color _storeAccentColor(String? slug) {
    return CategoryTheme.forSlug(slug).primaryLight;
  }

  String _storeEmoji(String? slug) {
    return CategoryTheme.emojiForSlug(slug);
  }

  Color get _currentThemeColor {
    if (_mainCategories.isEmpty ||
        _selectedMainCategoryIndex >= _mainCategories.length) {
      return const Color(0xFF109D59);
    }
    return _storeThemeColor(_mainCategories[_selectedMainCategoryIndex].slug);
  }

  Color get _currentAccentColor {
    if (_mainCategories.isEmpty ||
        _selectedMainCategoryIndex >= _mainCategories.length) {
      return const Color(0xFFE8F5E9);
    }
    return _storeAccentColor(_mainCategories[_selectedMainCategoryIndex].slug);
  }

  @override
  void initState() {
    super.initState();
    _bodyScrollController.addListener(_onBodyScroll);
    LocaleService.notifier.addListener(_onLocaleChanged);
    // Banners load per store — driven by _onMainCategorySelected once the
    // store list arrives.
    _loadMainCategories();
    refreshUnreadCount();
  }

  void _onLocaleChanged() {
    if (!mounted) return;
    _api.invalidateMainCategories();
    // Clear products and reset the category tab so _onMainCategorySelected's
    // guard (_products.isEmpty) forces a fresh product fetch in the new locale.
    setState(() {
      _products = const [];
      _subcategoryTiles = const [];
      _selectedCategoryId = null;
      _productsPage = 1;
      _productsLastPage = 1;
    });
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

  void scrollToTop() {
    if (_bodyScrollController.hasClients) {
      _bodyScrollController.jumpTo(0);
    }
  }

  /// Called on first load and whenever HomeScreen regains focus (see
  /// HomeScreenState.didPopNext) — e.g. after the inbox marks everything
  /// read, or a fresh login/logout changes whose notifications apply.
  Future<void> refreshUnreadCount() async {
    final count = await _api.getUnreadNotificationCount();
    if (!mounted) return;
    setState(() => _unreadNotifications = count);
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
    _currentBannerStoreSlug = storeSlug;
    _bannerAutoScrollTimer?.cancel();
    setState(() {
      _loadingBanners = true;
      _banners = const [];
    });
    try {
      final banners = await _api.getBanners(
        placement: 'home',
        storeSlug: storeSlug,
      );
      if (!mounted) return;
      // Discard response if the user already switched to a different store.
      if (_currentBannerStoreSlug != storeSlug) return;
      setState(() {
        _banners = banners;
        _loadingBanners = false;
        _bannerIndex = 0;
      });
      _startBannerAutoScroll();
    } catch (_) {
      if (!mounted) return;
      if (_currentBannerStoreSlug != storeSlug) return;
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

  /// [preserveSelection] keeps whichever store tab is currently selected
  /// across the reload (matched by slug, since a reorder changes list
  /// indices) — used for organic refreshes (locale change, manual
  /// pull-to-refresh) so those don't silently bounce the user away from
  /// what they're browsing. Admin-triggered refreshes (see
  /// HomeScreen.didPopNext / HomeRefreshSignal) pass `false` instead, since
  /// an admin who just moved a store to position 1 expects that store to
  /// be the one shown, not whatever was previously selected.
  Future<void> _loadMainCategories({bool preserveSelection = true}) async {
    _api.invalidateMainCategories();
    var previousSlug =
        preserveSelection &&
            _mainCategories.isNotEmpty &&
            _selectedMainCategoryIndex < _mainCategories.length
        ? _mainCategories[_selectedMainCategoryIndex].slug
        : null;
    // No in-memory selection yet — this is the first load of a fresh process
    // (real cold start, or Android having killed the app while backgrounded
    // and recreated it on reopen). Fall back to whichever store the user had
    // open last time instead of always landing on the first tab.
    if (previousSlug == null && preserveSelection && _mainCategories.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      previousSlug = prefs.getString(_lastStoreSlugKey);
    }
    if (!mounted) return;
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
        final preservedIndex = previousSlug == null
            ? -1
            : categories.indexWhere((c) => c.slug == previousSlug);
        _onMainCategorySelected(preservedIndex >= 0 ? preservedIndex : 0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCategories = false;
        _categoryError = e.toString();
      });
    }
  }

  /// Refetches categories, the current store's banners, and the currently
  /// visible product list, discarding the cached copies — same work
  /// `onRefresh` below does, exposed so HomeScreen.didPopNext can trigger it
  /// after an admin edit elsewhere (see HomeRefreshSignal) without waiting
  /// for a manual pull-to-refresh. Products are included because vendor
  /// sort-order changes re-rank products within a category (see
  /// CategoryController.QueryCategoryProductsAsync on the backend).
  ///
  /// [preserveSelection] forwards to [_loadMainCategories]. When false (the
  /// admin-triggered path), the newly-first store becomes selected, and
  /// _loadMainCategories already fetches that store's banners/products via
  /// _onMainCategorySelected — so there's nothing left to fetch for the old
  /// (about to be abandoned) selection.
  Future<void> refreshCatalogData({bool preserveSelection = true}) async {
    if (!preserveSelection) {
      await _loadMainCategories(preserveSelection: false);
      return;
    }
    final slug = _mainCategories.isNotEmpty
        ? _mainCategories[_selectedMainCategoryIndex].slug
        : null;
    final categoryId =
        _selectedCategoryId ??
        (_mainCategories.isNotEmpty
            ? _mainCategories[_selectedMainCategoryIndex].id
            : null);
    await Future.wait<void>([
      _loadMainCategories(),
      _loadBanners(slug),
      if (categoryId != null) _loadProducts(categoryId),
    ]);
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
    //
    // Compared by store id, not index: after an admin reorder, the same
    // index can now point at a different store (see _loadMainCategories),
    // and comparing raw indices would wrongly treat that as "no change".
    final newStoreId = _mainCategories[index].id;
    final isSameStore = newStoreId == _selectedStoreId;
    setState(() {
      _selectedMainCategoryIndex = index;
      _selectedStoreId = newStoreId;
      _subCategories = _mainCategories[index].children;
      // Switching to a different store resets the category strip to "All".
      if (!isSameStore) _selectedCategoryId = null;
    });
    if (!isSameStore) {
      // Genuine store switch — _selectedCategoryId was just reset to null
      // above, so load the new store's root/"All" view.
      _loadProducts(_mainCategories[index].id);
      final newSlug = _mainCategories[index].slug;
      if (newSlug != null && newSlug.isNotEmpty) {
        unawaited(_persistSelectedStoreSlug(newSlug));
      }
    } else if (_products.isEmpty) {
      // Same store re-confirmed (e.g. the reselect _loadMainCategories does
      // after a refresh) — a concurrent caller (see refreshCatalogData) may
      // already be loading _selectedCategoryId's products and have cleared
      // _products right before this ran, which used to read as "nothing
      // loaded, fetch the store root" and race that concurrent call —
      // sometimes clobbering it with the store's own sub-categories instead
      // of whichever sub-category tab was actually selected. Load for the
      // real current selection instead so there's nothing to race.
      _loadProducts(_selectedCategoryId ?? _mainCategories[index].id);
    }
    // Each store has its own promotional banners — reload them on switch.
    if (!isSameStore || _banners.isEmpty) {
      _loadBanners(_mainCategories[index].slug);
    }
    _maybeShowRoadblock();
  }

  Future<void> _persistSelectedStoreSlug(String slug) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastStoreSlugKey, slug);
  }

  /// Shows the home-screen roadblock popups, at most once per app session
  /// (see [RoadblockSessionGate]) — global, independent of which store tab
  /// triggered this check. Keeps retrying on every store-tab switch/refresh
  /// until it actually succeeds, so neither a transient fetch failure nor
  /// an admin uploading a popup after the app was already open permanently
  /// misses the window to show it.
  Future<void> _maybeShowRoadblock() async {
    if (!RoadblockSessionGate.canCheck) return;
    final roadblocks = await _api.getRoadblocks();
    if (roadblocks.isEmpty || !mounted || !RoadblockSessionGate.canCheck) {
      return;
    }
    RoadblockSessionGate.markShown();
    await _showRoadblocksInSequence(roadblocks);
  }

  /// Shows each active roadblock one after another — the next only appears
  /// once the current one is dismissed. If the user taps a popup to
  /// navigate somewhere, that ends the sequence for this session instead of
  /// continuing to interrupt them with whatever's left in the queue.
  Future<void> _showRoadblocksInSequence(List<RoadblockModel> roadblocks) async {
    for (final roadblock in roadblocks) {
      if (!mounted) return;
      final tapped = await showRoadblockPopup(context, roadblock);
      if (tapped) {
        await _navigateForLink(
          linkType: roadblock.linkType,
          linkRef: roadblock.linkRef,
        );
        return;
      }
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

  // Re-fetches the current category's product list in the background,
  // swapping the data in once it arrives — no loading spinner, no clearing
  // `_products` first (unlike _loadProducts, which is for switching
  // categories and is expected to show a loading state). Called whenever a
  // product details screen is popped back to this list, so admin edits made
  // while it was open (price, images, stock) show up here immediately
  // instead of only after an app restart. Errors are swallowed — this is a
  // passive background refresh, not a user-initiated action, so it should
  // never interrupt the user with an error for something they didn't ask for.
  Future<void> _refreshProductsQuietly() async {
    final categoryId = _currentCategoryId;
    if (categoryId == null) return;
    try {
      final result = await _api.getCategoryBrowse(
        categoryId,
        page: 1,
        limit: _productsPerPage,
      );
      if (!mounted || _currentCategoryId != categoryId) return;
      setState(() {
        // Splice the refreshed page-1 items in place of the current head of
        // `_products` and keep whatever further pages infinite-scroll had
        // already appended, instead of replacing the whole list outright.
        // This used to always overwrite `_products` with just this page-1
        // fetch, which silently discarded any pages 2+ the user had already
        // scrolled into — shrinking the list out from under the
        // ScrollController and snapping the scroll position back near the
        // top the moment this "quiet" refresh landed. Leaving
        // `_productsPage`/`_productsLastPage` untouched keeps
        // `_loadMoreProducts`'s pagination bookkeeping exactly as it was.
        final freshHead = result.products.products;
        _products = [...freshHead, ..._products.skip(freshHead.length)];
        _subcategoryTiles = result.subcategories;
      });
    } catch (_) {
      // Keep showing the last good data.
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
            // Status-bar area — blends with the dynamic store header
            Container(color: _currentThemeColor, height: topInset),
            Expanded(
              child: RefreshIndicator(
                color: _currentThemeColor,
                onRefresh: refreshCatalogData,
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
                    const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    SliverToBoxAdapter(child: _buildPromoBanner()),
                    const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    // Sub-category tiles for the active view — tapping one
                    // drills deeper. On "All" (_selectedCategoryId == null)
                    // the backend already excludes the store's direct
                    // sub-categories here (those are the tab strip above),
                    // returning the next level down instead, so this never
                    // duplicates the strip.
                    if (_subcategoryTiles.isNotEmpty) ...[
                      SliverToBoxAdapter(
                        child: SubcategorySection(
                          subcategories: _subcategoryTiles,
                          accent: _currentThemeColor,
                          horizontalScroll: _selectedCategoryId == null,
                          onTap: (sub) => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CategoryProductsScreen(
                                categoryId: sub.id,
                                categoryName: sub.name,
                                accentColor: _currentThemeColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    ],
                    SliverToBoxAdapter(child: _buildProductsSectionHeader()),
                    ..._buildProductsSliver(),
                    if (_loadingMoreProducts)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: _currentThemeColor,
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
      color: _currentThemeColor,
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
  /// [SliverPersistentHeader]. Dynamic store theme background with a rounded bottom so
  /// it reads as a pinned bar once the rest of the header scrolls away.
  Widget _buildCategoryStripBar() {
    return Container(
      height: _kCategoryStripHeight,
      color: _currentThemeColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: _buildCategoryTabs(),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 38,
          height: 38,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(4.0),
            child: Image.asset(
              'assets/images/app_logo.png',
              fit: BoxFit.contain,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            StringConstants.appName,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.15),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            icon: Badge(
              isLabelVisible: _unreadNotifications > 0,
              backgroundColor: kRedBadge,
              smallSize: 10,
              child: const Icon(
                Icons.notifications,
                color: Colors.white,
                size: 22,
              ),
            ),
            onPressed: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
          ),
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
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, color: Colors.grey, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                Loc.get('search_hint'),
                style: const TextStyle(
                  color: Colors.grey,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Icon(Icons.mic, color: Color(0xFF109D59), size: 22),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreTiles() {
    if (_loadingCategories) {
      return SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          itemCount: 4,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, __) => Container(
            width: 110,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.10),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
      );
    }
    if (_categoryError != null) {
      return SizedBox(
        height: 44,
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
      return const SizedBox(height: 44);
    }

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        physics: const BouncingScrollPhysics(),
        itemCount: _mainCategories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => _StoreTile(
          name: _mainCategories[i].name,
          emoji: _storeEmoji(_mainCategories[i].slug),
          selected: i == _selectedMainCategoryIndex,
          themeColor: _storeThemeColor(_mainCategories[i].slug),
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
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      );
    }
    if (_banners.isEmpty) {
      return const SizedBox.shrink();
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
                    color: active
                        ? _currentThemeColor
                        : const Color(0xFFCBD5E1),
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

  Future<void> _onBannerTapped(BannerModel banner) async {
    await _navigateForLink(
      linkType: banner.linkType,
      linkRef: banner.linkRef,
      title: banner.title,
    );
  }

  /// Shared category/product/vendor/url navigation for anything driven by a
  /// [BannerLinkType] + linkRef pair — used by both the banner carousel
  /// ([_onBannerTapped]) and the roadblock popup ([_maybeShowRoadblock]),
  /// so they never fall out of sync on how a link type resolves.
  Future<void> _navigateForLink({
    required BannerLinkType linkType,
    String? linkRef,
    String? title,
  }) async {
    switch (linkType) {
      case BannerLinkType.category:
        final id = int.tryParse(linkRef ?? '');
        if (id == null) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CategoryProductsScreen(
              categoryId: id,
              categoryName: title ?? 'Category',
              accentColor: _currentThemeColor,
            ),
          ),
        );
        break;
      case BannerLinkType.product:
        final urlKey = linkRef;
        if (urlKey == null || urlKey.isEmpty) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProductDetailsScreen(urlKey: urlKey),
          ),
        );
        break;
      case BannerLinkType.vendor:
        final id = int.tryParse(linkRef ?? '');
        if (id == null) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => VendorStoreScreen(
              vendorId: id,
              vendorName: title ?? 'Vendor',
              accentColor: _currentThemeColor,
            ),
          ),
        );
        break;
      case BannerLinkType.url:
        final raw = linkRef;
        if (raw == null || raw.isEmpty) return;
        final uri = Uri.tryParse(raw);
        if (uri == null) return;
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
        break;
      case BannerLinkType.none:
        debugPrint('[Home] Link tapped (no link)');
        break;
    }
  }

  // ── CATEGORY TAB STRIP ──────────────────────────────────────────
  Widget _buildCategoryTabs() {
    return SizedBox(
      height: 90,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        children: [
          _HomeCategoryTab(
            label: 'All',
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

  Widget _buildProductsSectionHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _selectedCategoryName ?? Loc.get('just_for_you'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
                ? Loc.get('curated_picks')
                : 'Products in this category',
            style: const TextStyle(
              fontSize: 12.5,
              color: kEyebrow,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // Returns slivers for the product grid so items are built lazily as the
  // user scrolls rather than all 20 at once (which was causing 60+ frame skips).
  List<Widget> _buildProductsSliver() {
    if (_loadingProducts || _loadingCategories) {
      return [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ProductGridShimmer(itemCount: 4),
          ),
        ),
      ];
    }
    if (_productError != null) {
      return [
        SliverToBoxAdapter(
          child: SizedBox(
            height: 340,
            child: ErrorStateView(
              message: 'We couldn\'t load products right now.',
              onRetry: () {
                if (_mainCategories.isEmpty) return;
                final storeId = _mainCategories[_selectedMainCategoryIndex].id;
                _loadProducts(_selectedCategoryId ?? storeId);
              },
            ),
          ),
        ),
      ];
    }
    if (_products.isEmpty) {
      return [
        const SliverToBoxAdapter(
          child: SizedBox(
            height: 280,
            child: EmptyStateView(
              icon: Icons.inventory_2_outlined,
              title: 'No products yet',
              message: 'Check back soon for new arrivals in this store.',
            ),
          ),
        ),
      ];
    }
    final rowCount = (_products.length + 1) ~/ 2;
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.builder(
          itemCount: rowCount,
          itemBuilder: (context, rowIdx) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: rowIdx < rowCount - 1 ? 16.0 : 0,
              ),
              child: ProductRow(
                left: _products[rowIdx * 2],
                right: rowIdx * 2 + 1 < _products.length
                    ? _products[rowIdx * 2 + 1]
                    : null,
                themeColor: _currentThemeColor,
                accentColor: _currentAccentColor,
                onReturnFromDetails: _refreshProductsQuietly,
              ),
            );
          },
        ),
      ),
    ];
  }
}

class _StoreTile extends StatelessWidget {
  final String name;
  final String emoji;
  final bool selected;
  final Color themeColor;
  final VoidCallback onTap;

  const _StoreTile({
    required this.name,
    required this.emoji,
    required this.selected,
    required this.themeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final backgroundColor = selected
        ? Colors.white
        : Colors.white.withOpacity(0.15);
    final textColor = selected ? themeColor : Colors.white;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            Text(
              name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w900 : FontWeight.bold,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatCategoryName(String name) {
  final upper = name.toUpperCase();
  if (upper == 'ALL') return 'All';
  if (name.isEmpty) return '';
  return name
      .split(' ')
      .map((word) {
        if (word.isEmpty) return '';
        return word[0].toUpperCase() + word.substring(1).toLowerCase();
      })
      .join(' ');
}

// ════════════════════════════════════════════════════════════════
//  HOME CATEGORY TAB  — one tab in the home category strip
// ════════════════════════════════════════════════════════════════
class _HomeCategoryTab extends StatelessWidget {
  final String label;
  final String? imageUrl;
  final bool selected;
  final VoidCallback onTap;

  const _HomeCategoryTab({
    required this.label,
    this.imageUrl,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final capsuleBg = selected
        ? Colors.white.withOpacity(0.22)
        : Colors.transparent;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 82,
        color: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 4),
            Container(
              width: 52,
              height: 38,
              decoration: BoxDecoration(
                color: capsuleBg,
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: FlipkartCategoryIcon(
                categoryName: label,
                isSelected: selected,
                imageUrl: imageUrl,
                outlineColor: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Align(
                alignment: Alignment.center,
                child: Text(
                  _formatCategoryName(label),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    color: selected
                        ? Colors.white
                        : Colors.white.withOpacity(0.75),
                    height: 1.1,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            // Thick white active underline indicator bar resting at the bottom
            Container(
              width: 50,
              height: 3,
              decoration: BoxDecoration(
                color: selected ? Colors.white : Colors.transparent,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  PROMO BANNER VARIANTS
// ════════════════════════════════════════════════════════════════
class _StaticPromoCard extends StatelessWidget {
  final Color themeColor;
  const _StaticPromoCard({required this.themeColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 130,
      decoration: BoxDecoration(
        color: themeColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: themeColor.withOpacity(0.30),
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
                color: Colors.white.withOpacity(0.08),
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
                color: Colors.white.withOpacity(0.06),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.22),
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
                  ],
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

  @override
  Widget build(BuildContext context) {
    final hasImage = banner.imageUrl != null && banner.imageUrl!.isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.12),
              blurRadius: 8,
              offset: const Offset(0, 4),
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
                errorWidget: (_, __, ___) =>
                    Container(color: const Color(0xFFF1F5F9)),
              )
            else
              Container(color: const Color(0xFFF1F5F9)),
            // Dark gradient overlay
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(0.12),
                    Colors.black.withOpacity(0.68),
                  ],
                ),
              ),
            ),
            // Content
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD54F),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: const Text(
                          'OFFERS %',
                          style: TextStyle(
                            color: Color(0xFF1E201E),
                            fontSize: 8,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'EXCLUSIVE',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (banner.title?.isNotEmpty ?? false)
                    Text(
                      banner.title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                  if (banner.subtitle?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 2),
                    Text(
                      banner.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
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
  final Color? _themeColor;
  final Color? _accentColor;
  // Fires after the details screen is popped, however it was dismissed
  // (back button, gesture, or programmatically) — lets the list silently
  // re-fetch so an admin edit made while the details screen was open shows
  // up here too, instead of only on the details page or after an app
  // restart.
  final VoidCallback? onReturnFromDetails;

  const ProductCard({
    Key? key,
    required this.product,
    Color? themeColor,
    Color? accentColor,
    this.onReturnFromDetails,
  }) : _themeColor = themeColor,
       _accentColor = accentColor,
       super(key: key);

  Color get themeColor {
    if (_themeColor != null && _themeColor != kEmerald) return _themeColor;
    return CategoryTheme.forUrl(product.baseImage).primary;
  }

  Color get accentColor {
    if (_accentColor != null && _themeColor != kEmerald) return _accentColor;
    return CategoryTheme.forUrl(product.baseImage).primaryLight;
  }

  void _onAddToCart(BuildContext context) {
    if (product.hasVariants) {
      VariantPickerSheet.show(context, product);
      return;
    }
    context.read<CartBloc>().add(
      CartItemAdded(productId: product.id, quantity: product.minQty),
    );
  }

  Future<void> _openDetails(BuildContext context) async {
    final key = (product.urlKey != null && product.urlKey!.isNotEmpty)
        ? product.urlKey!
        : product.sku;
    if (key.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProductDetailsScreen(
          urlKey: key,
          preview: product,
          themeColor: themeColor,
        ),
      ),
    );
    onReturnFromDetails?.call();
  }

  String _sizeText() {
    if (product.variations.isNotEmpty) {
      final variations = product.variations;
      return variations[defaultVariantIndex(variations)].value.toUpperCase();
    }
    return '1 UNIT';
  }

  @override
  Widget build(BuildContext context) {
    final hasDiscount = product.discountPercent > 0;
    final originalPrice = product.oldPrice ?? product.price ?? 0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openDetails(context),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF0F2F5), width: 1.0),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000),
              blurRadius: 16,
              offset: Offset(0, 6),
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
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: product.baseImage != null
                            ? CachedNetworkImage(
                                imageUrl: product.baseImage!,
                                fit: BoxFit.cover,
                                placeholder: (_, __) =>
                                    const ColoredBox(color: Color(0xFFF0F2F5)),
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
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFEAEE),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${product.discountPercent}% OFF',
                            style: const TextStyle(
                              color: Color(0xFFD32F2F),
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                    BlocBuilder<WishlistBloc, WishlistState>(
                      buildWhen: (p, c) {
                        final pSaved = p.isSaved(product.id);
                        final cSaved = c.isSaved(product.id);
                        final pToggling = p.togglingProductId == product.id;
                        final cToggling = c.togglingProductId == product.id;
                        return pSaved != cSaved || pToggling != cToggling;
                      },
                      builder: (context, wishState) {
                        final isSaved = wishState.isSaved(product.id);
                        final isToggling =
                            wishState.togglingProductId == product.id;
                        return Positioned(
                          top: 6,
                          right: 6,
                          child: GestureDetector(
                            onTap: isToggling
                                ? null
                                : () => context.read<WishlistBloc>().add(
                                    WishlistToggleRequested(product.id),
                                  ),
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x1A000000),
                                    blurRadius: 2,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: isToggling
                                  ? const SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.5,
                                        color: Color(0xFFEF4444),
                                      ),
                                    )
                                  : Icon(
                                      isSaved
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      size: 16,
                                      color: isSaved
                                          ? const Color(0xFFEF4444)
                                          : const Color(0xFFB0BEC5),
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
                    if (product.variations.isNotEmpty)
                      Positioned(
                        bottom: 6,
                        left: product.averageRating > 0 ? 6 : null,
                        right: product.averageRating > 0 ? null : 6,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0x26000000),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            _sizeText(),
                            style: const TextStyle(
                              color: Color(0xFF37474F),
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    if (product.averageRating > 0)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF388E3C),
                            borderRadius: BorderRadius.circular(5),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 11,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                product.averageRating.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  height: 1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (!product.inStock)
                      Positioned.fill(
                        child: Container(
                          color: const Color(0xC7FFFFFF),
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
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1C1B1F),
                        height: 1.2,
                      ),
                    ),
                    if (product.hasVariants) ...[
                      const SizedBox(height: 8),
                      _buildVariantPills(),
                    ],
                    const Spacer(),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatInr(product.effectivePrice),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF1C1B1F),
                                ),
                              ),
                              if (hasDiscount)
                                Text(
                                  formatInr(originalPrice),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF90A4AE),
                                    decoration: TextDecoration.lineThrough,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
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
                              return _MiniStepper(
                                item: item,
                                themeColor: themeColor,
                              );
                            }
                            final disabled = !product.inStock || isAdding;
                            return _AddButton(
                              isLoading: isAdding,
                              disabled: disabled,
                              themeColor: themeColor,
                              isPreorder: product.isPreorder,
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
    // Put the smallest variant first so it's both the one visible within
    // the pill cap below and the one shown as selected — e.g. 500g ahead of
    // 1kg, regardless of the order the backend returned them in.
    final labels = sortedBySmallestFirst(product.variations)
        .map((v) => (v.value.isNotEmpty ? v.value : v.label).toUpperCase())
        .where((label) => label.isNotEmpty)
        .toList();
    if (labels.isEmpty) return const SizedBox.shrink();

    const maxVisible = 2;
    final visible = labels.take(maxVisible).toList();
    final extraCount = labels.length - visible.length;

    return Row(
      children: [
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Flexible(
            child: _VariantPill(
              label: visible[i],
              selected: i == 0,
              themeColor: themeColor,
            ),
          ),
        ],
        if (extraCount > 0) ...[
          const SizedBox(width: 6),
          _VariantPill(
            label: '+$extraCount',
            selected: false,
            themeColor: themeColor,
          ),
        ],
      ],
    );
  }
}

class ProductRow extends StatelessWidget {
  final ProductModel left;
  final ProductModel? right;
  final double gap;
  final Color themeColor;
  final Color accentColor;
  final VoidCallback? onReturnFromDetails;

  const ProductRow({
    Key? key,
    required this.left,
    required this.right,
    this.themeColor = kEmerald,
    this.accentColor = const Color(0xFFE8F5E9),
    this.gap = 14,
    this.onReturnFromDetails,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ProductCard(
              product: left,
              themeColor: themeColor,
              accentColor: accentColor,
              onReturnFromDetails: onReturnFromDetails,
            ),
          ),
          SizedBox(width: gap),
          Expanded(
            child: right != null
                ? ProductCard(
                    product: right!,
                    themeColor: themeColor,
                    accentColor: accentColor,
                    onReturnFromDetails: onReturnFromDetails,
                  )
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
  final Color themeColor;
  const _VariantPill({
    required this.label,
    required this.selected,
    required this.themeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: selected ? themeColor : kPillBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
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
  final Color themeColor;

  /// When true, this product has a matching preorder rule — render a solid
  /// "PREORDER" pill (same kEmerald-fill/white-text language as the cart's
  /// existing preorder badge) instead of the outlined "ADD +". The tap
  /// action is unchanged; only the label/styling differs, since delivery-slot
  /// selection happens later, in the cart.
  final bool isPreorder;

  const _AddButton({
    required this.isLoading,
    required this.disabled,
    required this.onTap,
    required this.themeColor,
    this.isPreorder = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isPreorder) {
      // Deliberately NOT an ElevatedButton: ButtonStyleButton's internal
      // _RenderInputPadding does a real layout() pass (not just a dry-layout
      // measurement) when an ancestor IntrinsicHeight queries this widget's
      // intrinsic size — which happens here, since ProductRow wraps each
      // card pair in IntrinsicHeight — and that pass hands it an infinite
      // width, tripping Flutter's own "BoxConstraints forces an infinite
      // width" assertion. A hand-built Material+InkWell pill renders
      // identically but has no such internal layout step, so it's safe
      // under IntrinsicHeight. See OutlinedButton below, which isn't wrapped
      // in this codebase's affected way and is left as-is.
      return SizedBox(
        height: 32,
        child: Material(
          color: disabled ? kEmerald.withValues(alpha: 0.5) : kEmerald,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: disabled ? null : onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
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
                    : const Text(
                        'PREORDER',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.3,
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 32,
      child: OutlinedButton(
        onPressed: disabled ? null : onTap,
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: themeColor, width: 1.5),
          backgroundColor: Colors.white,
          foregroundColor: themeColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          elevation: 0,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: themeColor,
                ),
              )
            else ...[
              Text(
                'ADD',
                style: TextStyle(
                  color: themeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                '+',
                style: TextStyle(
                  color: themeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStepper extends StatelessWidget {
  final CartItemModel item;
  final Color themeColor;
  const _MiniStepper({required this.item, required this.themeColor});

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
        color: themeColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _change(context, -1),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '-',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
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
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '+',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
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

// ════════════════════════════════════════════════════════════════
//  CATEGORIES PAGE  — clean department sections, 4-column grid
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Container(
        color: kPageBg,
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Categories',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: kInk,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _loading
                ? 'Loading departments…'
                : _categories.isEmpty
                ? 'Browse by department'
                : '${_categories.length} departments · ${_categories.fold<int>(0, (sum, c) => sum + c.children.length)} categories',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: kMuted,
              height: 1.4,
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
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => _DepartmentSection(
                category: _categories[i],
                isLast: i == _categories.length - 1,
              ),
              childCount: _categories.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _DepartmentSection extends StatelessWidget {
  final CategoryModel category;
  final bool isLast;

  const _DepartmentSection({required this.category, this.isLast = false});

  static const int _columns = 4;
  static const double _gap = 12;

  void _openDepartment(BuildContext context) {
    HapticFeedback.selectionClick();
    final theme = CategoryTheme.forSlug(category.slug);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryProductsScreen(
          categoryId: category.id,
          categoryName: category.name,
          accentColor: theme.primary,
        ),
      ),
    );
  }

  void _openSub(BuildContext context, SubCategoryModel sub, Color accent) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryProductsScreen(
          categoryId: sub.id,
          categoryName: sub.name,
          accentColor: accent,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = CategoryTheme.forSlug(category.slug);
    final emoji = CategoryTheme.emojiForSlug(category.slug);
    final subs = category.children;
    final visible = subs;
    final hiddenCount = 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: theme.primaryLight,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: Text(
                emoji,
                style: const TextStyle(fontSize: 24, height: 1),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subs.isEmpty
                          ? 'No subcategories yet'
                          : '${subs.length} ${subs.length == 1 ? 'category' : 'categories'}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: kEyebrow,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => _openDepartment(context),
              style: TextButton.styleFrom(
                foregroundColor: theme.primary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'View all',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: theme.primary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 12,
                    color: theme.primary,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (subs.isNotEmpty) ...[
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth =
                  (constraints.maxWidth - _gap * (_columns - 1)) / _columns;
              return Wrap(
                spacing: _gap,
                runSpacing: 22,
                children: [
                  for (final sub in visible)
                    SizedBox(
                      width: tileWidth,
                      child: _CategoryGridTile(
                        name: sub.name,
                        imageUrl: sub.logoPath,
                        accent: theme.primary,
                        onTap: () => _openSub(context, sub, theme.primary),
                      ),
                    ),
                  if (hiddenCount > 0)
                    SizedBox(
                      width: tileWidth,
                      child: _ViewAllCategoryTile(
                        count: hiddenCount,
                        accent: theme.primary,
                        onTap: () => _openDepartment(context),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        if (!isLast) ...[
          const SizedBox(height: 28),
          const Divider(height: 1, thickness: 1, color: kCardBorder),
          const SizedBox(height: 28),
        ],
      ],
    );
  }
}

class _CategoryGridTile extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final Color accent;
  final VoidCallback onTap;

  const _CategoryGridTile({
    required this.name,
    this.imageUrl,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    final tileColor = const Color(0xFFEDF1F5);
    // Kept near-white so it only blends away white photo backgrounds
    // without tinting/dulling the product photo's own colors.
    const imageBlendColor = Color(0xFFFAFBFC);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tileColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFD7DEE5), width: 1.25),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withOpacity(0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: hasImage
                  ? CachedNetworkImage(
                      imageUrl: imageUrl!,
                      fit: BoxFit.contain,
                      color: imageBlendColor,
                      colorBlendMode: BlendMode
                          .multiply, // Magic trick to make white backgrounds transparent!
                      placeholder: (_, __) => Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accent.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      errorWidget: (_, __, ___) => Center(
                        child: FlipkartCategoryIcon(
                          categoryName: name,
                          isSelected: false,
                          outlineColor: accent,
                        ),
                      ),
                    )
                  : Center(
                      child: FlipkartCategoryIcon(
                        categoryName: name,
                        isSelected: false,
                        outlineColor: accent,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 40,
            child: Align(
              alignment: Alignment.topCenter,
              child: Text(
                _formatCategoryName(name),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1C1C1C), // Darker text for Swiggy look
                  height: 1.15,
                  letterSpacing: -0.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewAllCategoryTile extends StatelessWidget {
  final int count;
  final Color accent;
  final VoidCallback onTap;

  const _ViewAllCategoryTile({
    required this.count,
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
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: accent.withValues(alpha: 0.25),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.grid_view_rounded, color: accent, size: 26),
                  const SizedBox(height: 6),
                  Text(
                    '+$count',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: Align(
              alignment: Alignment.topCenter,
              child: Text(
                'View all',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: accent,
                  height: 1.35,
                ),
              ),
            ),
          ),
        ],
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
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 3,
        separatorBuilder: (_, __) => const SizedBox(height: 36),
        itemBuilder: (_, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const ShimmerBox(width: 52, height: 52, radius: 16),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: 140, height: 18, radius: 8),
                      const SizedBox(height: 8),
                      ShimmerBox(width: 90, height: 13, radius: 6),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 14),
                  const Expanded(child: ShimmerBox(height: 110, radius: 18)),
                ],
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 14),
                  const Expanded(child: ShimmerBox(height: 110, radius: 18)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
