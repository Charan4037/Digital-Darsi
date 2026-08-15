import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/product_model.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import 'home_screen.dart' show ProductRow, kInk, kMuted, kPageBg, kEmeraldDark;

// Hides the cursor drag handle that otherwise renders as a black bubble
// below the search bar (Impeller fails to render the handle asset on some
// Android devices). The cursor itself still blinks normally. The magnifier
// loupe shown on tap-and-hold has the same rendering bug and is disabled
// separately via `magnifierConfiguration` on the TextField below.
class _NoHandle extends MaterialTextSelectionControls {
  _NoHandle();

  @override
  Widget buildHandle(
    BuildContext context,
    TextSelectionHandleType type,
    double textLineHeight, [
    VoidCallback? onTap,
  ]) =>
      const SizedBox.shrink();

  @override
  Size getHandleSize(double textLineHeight) => Size.zero;

  @override
  Offset getHandleAnchor(
    TextSelectionHandleType type,
    double textLineHeight,
  ) =>
      Offset.zero;
}

/// Full-screen product search.
///
/// Pushed when the user taps the fake search bar in the home header. Mirrors
/// the home page's pagination pattern: first page on submit/debounce, then
/// load-more as the user scrolls near the bottom.
class SearchScreen extends StatefulWidget {
  const SearchScreen({Key? key}) : super(key: key);

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const Duration _debounce = Duration(milliseconds: 350);
  static const int _minQueryLength = 2;
  static const int _pageSize = 20;

  final ApiService _api = ApiService();
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  Timer? _debounceTimer;

  String _activeQuery = '';
  List<ProductModel> _results = const [];
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  int _page = 1;
  int _lastPage = 1;

  // Monotonically increasing request id so a slow first-page response from
  // an earlier query can't overwrite results from a newer one.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels < pos.maxScrollExtent - 400) return;
    if (_loading || _loadingMore) return;
    if (_page >= _lastPage) return;
    _loadMore();
  }

  void _onQueryChanged(String value) {
    _debounceTimer?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _activeQuery = '';
        _results = const [];
        _loading = false;
        _error = null;
        _page = 1;
        _lastPage = 1;
      });
      return;
    }
    // Rebuild UI instantly so that clear/close button updates as the user types
    setState(() {});

    if (trimmed.length < _minQueryLength) return;
    _debounceTimer = Timer(_debounce, () => _runSearch(trimmed));
  }

  Future<void> _runSearch(String query) async {
    final id = ++_requestId;
    setState(() {
      _activeQuery = query;
      _loading = true;
      _error = null;
      _page = 1;
      _lastPage = 1;
      _results = const [];
    });
    try {
      final result = await _api.searchProducts(query, page: 1, limit: _pageSize);
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = result.products;
        _page = result.currentPage;
        _lastPage = result.lastPage;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    final id = _requestId;
    final query = _activeQuery;
    if (query.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final result = await _api.searchProducts(
        query,
        page: _page + 1,
        limit: _pageSize,
      );
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = [..._results, ...result.products];
        _page = result.currentPage;
        _lastPage = result.lastPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() => _loadingMore = false);
    }
  }

  void _clearQuery() {
    _controller.clear();
    _onQueryChanged('');
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final clampedScaler = media.textScaler.clamp(minScaleFactor: 0.8, maxScaleFactor: 1.15);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
      child: MediaQuery(
        data: media.copyWith(
          textScaler: clampedScaler,
        ),
        child: Scaffold(
          backgroundColor: kPageBg,
          resizeToAvoidBottomInset: false,
          appBar: _buildAppBar(context),
          body: _buildBody(),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: kEmeraldDark,
      foregroundColor: Colors.white,
      elevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: Container(
        height: 44,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 0.8),
        ),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, color: Colors.grey, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: true,
                cursorColor: kEmeraldDark,
                selectionControls: _NoHandle(),
                magnifierConfiguration: TextMagnifierConfiguration.disabled,
                textInputAction: TextInputAction.search,
                style: const TextStyle(
                  color: kInk,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                decoration: const InputDecoration(
                  hintText: 'Search stores, items...',
                  hintStyle: TextStyle(
                    color: Colors.grey,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                  border: InputBorder.none,
                ),
                onChanged: _onQueryChanged,
                onSubmitted: (value) {
                  _debounceTimer?.cancel();
                  final trimmed = value.trim();
                  if (trimmed.length >= _minQueryLength) {
                    _runSearch(trimmed);
                  }
                },
              ),
            ),
            if (_controller.text.isNotEmpty)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _clearQuery,
                child: const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.close_rounded, color: Colors.grey, size: 20),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_activeQuery.isEmpty && _controller.text.trim().length < _minQueryLength) {
      return _buildIdleState();
    }
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: ProductGridShimmer(itemCount: 6),
      );
    }
    if (_error != null) {
      return ErrorStateView(
        message: 'We couldn\'t run that search right now.',
        onRetry: () => _runSearch(_activeQuery),
      );
    }
    if (_results.isEmpty) {
      return EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'No results for "$_activeQuery"',
        message: 'Try a different keyword or check the spelling.',
      );
    }
    // Two-up rows wrapped in IntrinsicHeight so each row's height tracks
    // its taller card's natural content — no fixed aspect ratio that
    // would truncate long product names on narrow phones.
    final rowCount = (_results.length + 1) ~/ 2;
    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      itemCount: rowCount + (_loadingMore ? 1 : 0),
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (_, i) {
        if (i >= rowCount) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.2, color: AppColors.accentColor),
              ),
            ),
          );
        }
        final leftIdx = i * 2;
        final rightIdx = leftIdx + 1;
        return ProductRow(
          left: _results[leftIdx],
          right: rightIdx < _results.length ? _results[rightIdx] : null,
        );
      },
    );
  }

  Widget _buildIdleState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: kEmeraldDark.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.search_rounded,
                  size: 44, color: kEmeraldDark),
            ),
            const SizedBox(height: 16),
            const Text(
              'Search for anything',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: kInk,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Type at least 2 characters to find items across all stores.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: kMuted,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

