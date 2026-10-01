import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/cart_model.dart';
import '../../../data/models/checkout_models.dart';
import '../../../utils/core/currency_formatter.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../auth/screens/profile_completion_screen.dart';
import '../../auth/widgets/login_bottom_sheet.dart';
import '../../checkout/screens/checkout_screen.dart';
import '../../home/screens/home_screen.dart'
    show
        kEmerald,
        kEmeraldDark,
        kPageBg,
        kInk,
        kCardBorder,
        kEyebrow,
        kMuted,
        kPillBg,
        kBlueAccent;
import '../../home/screens/product_details_screen.dart';
import '../bloc/cart_bloc.dart';
import '../bloc/cart_event.dart';
import '../bloc/cart_state.dart';
import '../widgets/preorder_slot_sheet.dart';

/// Fallback shown above items the backend doesn't tag with a vendor — keeps
/// the grouped layout visually consistent regardless of payload completeness.
const String _kUnknownStoreLabel = 'DarsiOnlineStore';

const _kWeekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _kMonthShort = [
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

/// "Tomorrow · Morning" + "9 AM - 12 PM"-style summary of one group's
/// chosen preorder slot, as two separate pieces — shown inline under each
/// item in that group on their own lines (date + period, then the actual
/// time range) rather than one crammed "Tomorrow · Morning · 9 AM - 12 PM"
/// line competing with the CHANGE button for width. A bare "26/8" for the
/// date was ambiguous (day/month order isn't universal) and gave no
/// weekday context; this spells it out ("Wed, 26 Aug") the same way the
/// checkout Review step does, with "Today"/"Tomorrow" shortcuts for the two
/// dates a customer picks most often. Null if nothing's chosen yet (callers
/// only use this when [PreorderGroup.hasSelection] is true).
({String dayAndPeriod, String timeRange})? _formatPreorderSummary(
  PreorderGroup group,
) {
  final date = group.selectedDate;
  final slot = group.selectedSlot;
  if (date == null || slot == null) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  final String dayLabel;
  if (date.year == today.year &&
      date.month == today.month &&
      date.day == today.day) {
    dayLabel = 'Today';
  } else if (date.year == tomorrow.year &&
      date.month == tomorrow.month &&
      date.day == tomorrow.day) {
    dayLabel = 'Tomorrow';
  } else {
    dayLabel =
        '${_kWeekdayShort[date.weekday - 1]}, ${date.day} ${_kMonthShort[date.month - 1]}';
  }
  final timeRange = PreorderSlotSheet.timeRangeLabel(slot);
  final period = slot.label.trim();
  // Skip a redundant period when the slot's own label already IS the time
  // range (e.g. an admin-labeled "6 AM - 8 AM" slot with no separate name).
  final dayAndPeriod =
      period.isEmpty || period.toLowerCase() == timeRange.toLowerCase()
      ? dayLabel
      : '$dayLabel · $period';
  return (dayAndPeriod: dayAndPeriod, timeRange: timeRange);
}

/// Finds the [PreorderGroup] a preorder cart item belongs to, matched by
/// [CartItemModel.preorderRuleId]. Null for a regular item.
PreorderGroup? _preorderGroupForItem(CartModel cart, CartItemModel item) {
  if (item.preorderRuleId == null) return null;
  for (final g in cart.preorderGroups) {
    if (g.ruleId == item.preorderRuleId) return g;
  }
  return null;
}

/// The group's chosen delivery slot as one sortable [DateTime] (its date +
/// the slot's start time) — used to order preorder groups earliest-first in
/// the cart. Null if the group hasn't got a selection yet.
DateTime? _groupSlotDateTime(PreorderGroup? group) {
  final date = group?.selectedDate;
  final slot = group?.selectedSlot;
  if (date == null || slot == null) return null;
  final parts = slot.startTime.split(':');
  final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 0;
  final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
  return DateTime(date.year, date.month, date.day, hour, minute);
}

class CartScreen extends StatefulWidget {
  const CartScreen({Key? key}) : super(key: key);

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  // Independent minimums per bucket — a "regular" checkout and a
  // "preorder" checkout in the same mixed cart can have different minimum
  // order values (see ShopCheckoutSettingsController.Get's scopeType).
  // Sharing one value between both buckets was the bug: the preorder
  // bucket's banner/gate used to show the regular minimum instead of its
  // own.
  CheckoutSettings _settings = CheckoutSettings.zero;
  CheckoutSettings _preorderSettings = CheckoutSettings.zero;

  // The bottom-bar banner is easy to miss (small text, below the fold on a
  // long cart) — a cart that needs preorder shows this dialog once when the
  // screen opens so the customer can't miss it. Guarded so it only ever
  // fires once per visit to this screen, not on every cart-state update
  // (e.g. quantity changes) while already here.
  bool _preorderDialogShown = false;

  // Whether each bucket's OWN items actually trigger an admin-configured
  // extra charge — only fetched/used for a mixed cart, where the combined
  // Bill Summary card is hidden (it can't accurately represent 2 separate
  // orders at once, see _buildBody), so this lightweight per-bucket hint on
  // each "Proceed to Buy" panel is the only extra-charges signal shown. A
  // non-mixed cart still shows the itemized Bill Summary instead, which
  // already covers this — no hint needed there. Null while not yet
  // fetched/loading — the note stays hidden rather than risk showing it
  // when it doesn't actually apply. Fetched from the same authoritative
  // endpoints the checkout Review step already uses (see
  // ApiService.getPreorderTotal/getRegularItemsTotal), not recomputed
  // client-side.
  bool? _preorderHasExtraCharges;
  bool? _regularHasExtraCharges;
  String? _extraChargesFetchSignature;

  @override
  void initState() {
    super.initState();
    _fetchSettings();
    // BlocListener only reacts to state CHANGES emitted after it's built —
    // if the cart was already loaded (e.g. from adding items on an earlier
    // screen, via a CartBloc that outlives this screen) before this screen
    // even mounted, no new emission ever happens and the listener below
    // never fires, so the dialog silently never shows. Checking the
    // bloc's CURRENT state once, right after the first frame, covers that
    // case; the listener still covers a cart that loads/changes later.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = context.read<CartBloc>().state;
      _maybeShowPreorderDialog(state);
      _maybeRefreshExtraCharges(state);
    });
  }

  /// A cheap signature of the cart's actual contents (id + quantity per
  /// item) — used to decide whether the bucket extra-charge flags need
  /// re-fetching, so a cart-state emission that doesn't change what's in
  /// the cart (e.g. a preorder slot pick) doesn't trigger a redundant
  /// network round trip.
  String _cartSignature(CartModel cart) =>
      (cart.items.map((i) => '${i.id}:${i.quantity}').toList()..sort()).join(
        ',',
      );

  Future<void> _maybeRefreshExtraCharges(CartState state) async {
    final cart = state.cart;
    // Only relevant for a mixed cart — see the field doc above.
    if (cart == null || !_isMixedPreorderCart(cart)) return;
    final signature = _cartSignature(cart);
    if (signature == _extraChargesFetchSignature) return;
    _extraChargesFetchSignature = signature;

    final api = ApiService();
    final Future<PreorderTotal?> preorderFuture = api.getPreorderTotal();
    final Future<RegularItemsTotal?> regularFuture = api.getRegularItemsTotal();
    final preorderTotal = await preorderFuture;
    final regularTotal = await regularFuture;

    // A newer cart edit may have started (and finished) its own fetch
    // while this one was in flight — don't let a stale response overwrite
    // a more current result.
    if (!mounted || _extraChargesFetchSignature != signature) return;
    setState(() {
      _preorderHasExtraCharges =
          preorderTotal?.extraCharges.isNotEmpty ?? false;
      _regularHasExtraCharges = regularTotal?.extraCharges.isNotEmpty ?? false;
    });
  }

  void _maybeShowPreorderDialog(CartState state) {
    if (_preorderDialogShown) return;
    final cart = state.cart;
    if (cart == null || !cart.requiresPreorder) return;
    // Still show when a slot hasn't been picked yet (the customer needs to
    // act), or when the cart mixes preorder + regular items (the "these
    // become 2 separate orders" heads-up matters even once slots are
    // already chosen — it used to live only in easy-to-miss bottom-bar
    // text, now it's this dialog instead).
    final needsAction =
        !cart.hasAllPreorderSelections || _isMixedPreorderCart(cart);
    if (!needsAction) return;
    _preorderDialogShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showPreorderInfoDialog(context, cart);
    });
  }

  Future<void> _fetchSettings() async {
    try {
      final api = ApiService();
      final results = await Future.wait([
        api.getCheckoutSettings(),
        api.getCheckoutSettings(scopeType: 'preorder'),
      ]);
      if (mounted) {
        setState(() {
          _settings = results[0];
          _preorderSettings = results[1];
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      body: MultiBlocListener(
        listeners: [
          BlocListener<CartBloc, CartState>(
            listenWhen: (prev, curr) =>
                prev.errorMessage != curr.errorMessage &&
                curr.errorMessage != null,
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
          ),
          BlocListener<CartBloc, CartState>(
            listenWhen: (prev, curr) =>
                !_preorderDialogShown && curr.cart != null,
            listener: (context, state) => _maybeShowPreorderDialog(state),
          ),
          BlocListener<CartBloc, CartState>(
            listenWhen: (prev, curr) => curr.cart != null,
            listener: (context, state) => _maybeRefreshExtraCharges(state),
          ),
        ],
        child: BlocBuilder<CartBloc, CartState>(
          builder: (context, state) {
            // The header manages its own top safe area (bleeds its green
            // background behind the status bar, then insets its own
            // content — see _buildHeader). The bottom safe area used to be
            // covered incidentally by _buildBottomBar's own SafeArea, but a
            // mixed cart no longer renders that bar (its actions live
            // inline in the scroll body instead), so the scrollable
            // content needs its own guarantee against the system nav
            // bar/gesture area rather than relying on whichever branch
            // happens to render last.
            return SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(context, state),
                  Expanded(child: _buildBody(context, state)),
                  if (!state.isEmpty && !_isMixedPreorderCart(state.cart!))
                    _buildBottomBar(context, state.cart!),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, CartState state) {
    final canPop = Navigator.of(context).canPop();
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [kEmerald, kEmeraldDark],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Row(
            children: [
              if (canPop)
                _HeaderIconButton(
                  icon: Icons.arrow_back_rounded,
                  onTap: () => Navigator.of(context).maybePop(),
                )
              else
                const SizedBox(width: 42, height: 42),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'My Cart',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              if (!state.isEmpty)
                _HeaderIconButton(
                  icon: Icons.delete_sweep_outlined,
                  onTap: state.isMutating ? null : () => _confirmClear(context),
                )
              else
                const SizedBox(width: 42, height: 42),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, CartState state) {
    if (state.status == CartStatus.loading && state.cart == null) {
      return const ListTileShimmer(
        itemCount: 4,
        padding: EdgeInsets.fromLTRB(16, 18, 16, 16),
        tileHeight: 120,
      );
    }
    if (state.status == CartStatus.failure && state.cart == null) {
      return ErrorStateView(
        message: state.errorMessage ?? 'Something went wrong',
        onRetry: () => context.read<CartBloc>().add(const CartLoadRequested()),
      );
    }
    if (state.isEmpty) {
      return _EmptyCartView(
        onShop: Navigator.of(context).canPop()
            ? () => Navigator.of(context).maybePop()
            : null,
      );
    }

    final cart = state.cart!;
    final groups = _groupByStore(cart.items);
    final isMixed = _isMixedPreorderCart(cart);

    return RefreshIndicator(
      color: kEmerald,
      onRefresh: () async {
        context.read<CartBloc>().add(const CartLoadRequested());
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
        children: [
          if (!isMixed)
            for (var i = 0; i < groups.length; i++) ...[
              if (groups.length > 1 ||
                  groups[i].storeName != _kUnknownStoreLabel) ...[
                if (i > 0) const SizedBox(height: 6),
                _StoreHeading(
                  name: groups[i].storeName,
                  count: groups[i].items.length,
                ),
                const SizedBox(height: 12),
              ],
              ..._buildStoreItemCards(context, state, groups[i].items),
            ]
          else ...[
            // Mixed cart: one cohesive card per bucket — every pending
            // preorder group plus its own combined "Proceed to Buy", all
            // inside ONE bordered container (not several separate boxes
            // floating near each other), then the same for regular items.
            _buildPreorderBucketCard(context, state, cart),
            const SizedBox(height: 16),
            _buildRegularBucketCard(context, state, cart),
          ],
          const SizedBox(height: 4),
          _SavingsStrip(cart: cart),
          // A combined Bill Summary can't accurately represent a mixed
          // cart — checkout splits into 2 separate orders with their own
          // totals, so one "Cart Total" figure spanning both would be
          // misleading. Each bucket's own panel shows its own amount (and
          // an Additional Charges hint, see _buildCheckoutPanel) instead.
          if (!isMixed) ...[
            const SizedBox(height: 16),
            _BillSummaryCard(cart: cart),
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  /// Renders one store's items as one card per delivery group — preorder
  /// groups FIRST, sorted earliest-slot-first (so "PREORDER DELIVERY 1" is
  /// whichever group actually delivers soonest, not just whichever rule id
  /// happens to sort first), then a "STANDARD DELIVERY" card for regular
  /// items last. Several items can legitimately share ONE preorder rule
  /// (e.g. a category-wide admin rule) and a single delivery slot rather
  /// than each getting its own, and a cart's natural (add-to-cart) item
  /// order doesn't reflect that grouping or which slot comes first — so
  /// items are re-bucketed by rule here rather than rendered in-place.
  List<Widget> _buildStoreItemCards(
    BuildContext context,
    CartState state,
    List<CartItemModel> storeItems,
  ) {
    final cart = state.cart!;
    final showHeaders = cart.requiresPreorder;
    final cards = _buildPreorderRuleCards(context, state, storeItems);
    final regularCard = _buildRegularDeliveryCard(
      context,
      state,
      storeItems,
      showHeader: showHeaders,
    );
    if (regularCard != null) {
      if (cards.isNotEmpty) cards.add(const SizedBox(height: 12));
      cards.add(regularCard);
    }
    return cards;
  }

  /// Just the "PREORDER DELIVERY N" cards for one store's items — split out
  /// from [_buildStoreItemCards] so a mixed cart can render every store's
  /// preorder cards together, followed by one "Proceed to Buy" action for
  /// the whole preorder bucket, instead of interleaving it per store (see
  /// the mixed-cart branch of [_buildBody]).
  List<Widget> _buildPreorderRuleCards(
    BuildContext context,
    CartState state,
    List<CartItemModel> storeItems,
  ) {
    final cart = state.cart!;
    final byRule = <int, List<CartItemModel>>{};
    for (final item in storeItems) {
      final ruleId = item.preorderRuleId;
      if (ruleId != null) (byRule[ruleId] ??= []).add(item);
    }

    final ruleIds = byRule.keys.toList()
      ..sort((a, b) {
        final dateA = _groupSlotDateTime(
          _preorderGroupForItem(cart, byRule[a]!.first),
        );
        final dateB = _groupSlotDateTime(
          _preorderGroupForItem(cart, byRule[b]!.first),
        );
        if (dateA == null && dateB == null) return a.compareTo(b);
        if (dateA == null) return 1;
        if (dateB == null) return -1;
        return dateA.compareTo(dateB);
      });

    final cards = <Widget>[];
    for (var idx = 0; idx < ruleIds.length; idx++) {
      final ruleId = ruleIds[idx];
      final runItems = byRule[ruleId]!;
      final group = _preorderGroupForItem(cart, runItems.first);
      if (cards.isNotEmpty) cards.add(const SizedBox(height: 12));
      cards.add(
        _DeliveryGroupCard(
          // Deliberately NOT tinted green — a whole-card wash left too
          // little contrast for the slot indicator's own light-green
          // background to stand out against, making it read as invisible.
          // The numbered header + left border are enough to mark the card
          // as a preorder group; white keeps the indicator legible.
          borderColor: kEmerald.withValues(alpha: 0.35),
          header: _DeliveryGroupHeader.preorder(idx + 1),
          child: Column(
            children: [
              for (var k = 0; k < runItems.length; k++) ...[
                if (k > 0)
                  Divider(
                    height: 1,
                    color: kEmerald.withValues(alpha: 0.12),
                    indent: 14,
                    endIndent: 14,
                  ),
                _BagItemRow(
                  item: runItems[k],
                  isBusy: state.mutatingItemId == runItems[k].id,
                  preorderGroup: k == runItems.length - 1 ? group : null,
                  preorderGroupItemCount: cart.items
                      .where((it) => it.preorderRuleId == ruleId)
                      .length,
                  onTapPreorderSlot: (g) => _openPreorderSheet(context, g),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return cards;
  }

  /// The single "STANDARD DELIVERY" card for one store's regular items, or
  /// null if this store has none — split out from [_buildStoreItemCards]
  /// for the same reason as [_buildPreorderRuleCards].
  Widget? _buildRegularDeliveryCard(
    BuildContext context,
    CartState state,
    List<CartItemModel> storeItems, {
    required bool showHeader,
  }) {
    final regularItems = storeItems
        .where((i) => i.preorderRuleId == null)
        .toList();
    if (regularItems.isEmpty) return null;
    return _DeliveryGroupCard(
      borderColor: kBlueAccent.withValues(alpha: 0.35),
      header: showHeader ? _DeliveryGroupHeader.standard() : null,
      child: Column(
        children: [
          for (var k = 0; k < regularItems.length; k++) ...[
            if (k > 0)
              const Divider(
                height: 1,
                color: Color(0xFFF1F5F9),
                indent: 14,
                endIndent: 14,
              ),
            _BagItemRow(
              item: regularItems[k],
              isBusy: state.mutatingItemId == regularItems[k].id,
            ),
          ],
        ],
      ),
    );
  }

  List<_CartGroup> _groupByStore(List<CartItemModel> items) {
    final byStore = <String, List<CartItemModel>>{};
    final order = <String>[];
    for (final item in items) {
      final key = (item.storeName == null || item.storeName!.isEmpty)
          ? _kUnknownStoreLabel
          : item.storeName!;
      if (!byStore.containsKey(key)) {
        byStore[key] = [];
        order.add(key);
      }
      byStore[key]!.add(item);
    }
    return [
      for (final k in order) _CartGroup(storeName: k, items: byStore[k]!),
    ];
  }

  /// The cart's persistent bottom action bar — only ever built for a
  /// pure-regular or pure-preorder cart. A mixed cart has no single
  /// "checkout everything" action to put here; its two independent
  /// "Proceed to Buy" actions live inline, right below the section each
  /// applies to (see [_buildInlineProceedCard] and the mixed branch of
  /// [_buildBody]), not pinned in a bar the user has to mentally match
  /// back to the right items above.
  Widget _buildBottomBar(BuildContext context, CartModel cart) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: _buildCheckoutPanel(
          context,
          amountLabel: 'Cart Total',
          amount: cart.formattedGrandTotal ?? formatInr(cart.grandTotal),
          subtotal: cart.subTotal,
          settings: cart.requiresPreorder ? _preorderSettings : _settings,
          showTaxNote: true,
          buttonLabel: 'CHECKOUT',
          onCheckout: () =>
              _openCheckoutFor(context, preorder: cart.requiresPreorder),
        ),
      ),
    );
  }

  /// The whole preorder bucket of a mixed cart as ONE cohesive card — every
  /// pending preorder group (its own numbered header + items, same as the
  /// non-mixed layout) stacked inside a single bordered/shadowed container,
  /// with the combined "Proceed to Buy" action as that same card's bottom
  /// row. Deliberately not built from several stacked `_DeliveryGroupCard`s
  /// with gaps between them (an earlier version of this did that, and it
  /// read as 3 unrelated floating boxes rather than one connected group —
  /// exactly what a real Amazon-style "seller block" avoids: one card, one
  /// action, no ambiguity about what the button applies to). Ignores the
  /// store grouping non-mixed carts use — which store an item is from is
  /// secondary to which bucket it's in once the cart is actually mixed.
  Widget _buildPreorderBucketCard(
    BuildContext context,
    CartState state,
    CartModel cart,
  ) {
    final byRule = <int, List<CartItemModel>>{};
    for (final item in cart.items) {
      final ruleId = item.preorderRuleId;
      if (ruleId != null) (byRule[ruleId] ??= []).add(item);
    }
    if (byRule.isEmpty) return const SizedBox.shrink();

    final ruleIds = byRule.keys.toList()
      ..sort((a, b) {
        final dateA = _groupSlotDateTime(
          _preorderGroupForItem(cart, byRule[a]!.first),
        );
        final dateB = _groupSlotDateTime(
          _preorderGroupForItem(cart, byRule[b]!.first),
        );
        if (dateA == null && dateB == null) return a.compareTo(b);
        if (dateA == null) return 1;
        if (dateB == null) return -1;
        return dateA.compareTo(dateB);
      });

    final allItems = <CartItemModel>[];
    final sections = <Widget>[];
    for (var idx = 0; idx < ruleIds.length; idx++) {
      final ruleId = ruleIds[idx];
      final runItems = byRule[ruleId]!;
      allItems.addAll(runItems);
      final group = _preorderGroupForItem(cart, runItems.first);
      if (sections.isNotEmpty) {
        sections.add(const Divider(height: 8, thickness: 8, color: kPageBg));
      }
      sections.add(_DeliveryGroupHeader.preorder(idx + 1));
      for (var k = 0; k < runItems.length; k++) {
        if (k > 0) {
          sections.add(
            Divider(
              height: 1,
              color: kEmerald.withValues(alpha: 0.12),
              indent: 14,
              endIndent: 14,
            ),
          );
        }
        sections.add(
          _BagItemRow(
            item: runItems[k],
            isBusy: state.mutatingItemId == runItems[k].id,
            preorderGroup: k == runItems.length - 1 ? group : null,
            preorderGroupItemCount: cart.items
                .where((it) => it.preorderRuleId == ruleId)
                .length,
            onTapPreorderSlot: (g) => _openPreorderSheet(context, g),
          ),
        );
      }
    }

    final subtotal = allItems.fold(0.0, (s, i) => s + i.total);
    return _BucketCard(
      borderColor: kEmerald.withValues(alpha: 0.35),
      sections: sections,
      action: _buildCheckoutPanel(
        context,
        amountLabel: 'Preorder Items (${allItems.length})',
        amount: formatInr(subtotal),
        subtotal: subtotal,
        settings: _preorderSettings,
        hasExtraCharges: _preorderHasExtraCharges ?? false,
        onCheckout: () => _openCheckoutFor(context, preorder: true),
      ),
    );
  }

  /// The whole regular-items bucket of a mixed cart as ONE cohesive card —
  /// same reasoning as [_buildPreorderBucketCard].
  Widget _buildRegularBucketCard(
    BuildContext context,
    CartState state,
    CartModel cart,
  ) {
    final regularItems = cart.items
        .where((i) => i.preorderRuleId == null)
        .toList();
    if (regularItems.isEmpty) return const SizedBox.shrink();

    final sections = <Widget>[
      _DeliveryGroupHeader.standard(),
      for (var k = 0; k < regularItems.length; k++) ...[
        if (k > 0)
          const Divider(
            height: 1,
            color: Color(0xFFF1F5F9),
            indent: 14,
            endIndent: 14,
          ),
        _BagItemRow(
          item: regularItems[k],
          isBusy: state.mutatingItemId == regularItems[k].id,
        ),
      ],
    ];

    final subtotal = regularItems.fold(0.0, (s, i) => s + i.total);
    return _BucketCard(
      borderColor: kBlueAccent.withValues(alpha: 0.35),
      sections: sections,
      action: _buildCheckoutPanel(
        context,
        amountLabel: 'Regular Items (${regularItems.length})',
        amount: formatInr(subtotal),
        subtotal: subtotal,
        settings: _settings,
        hasExtraCharges: _regularHasExtraCharges ?? false,
        onCheckout: () => _openCheckoutFor(context, preorder: false),
      ),
    );
  }

  /// One "amount + Proceed to Buy" action block — used as the cart's only
  /// panel for a non-mixed cart, and twice (once per bucket) for a mixed
  /// one. [subtotal] drives the minimum-order check/progress bar and must
  /// already be scoped to whatever [onCheckout] will actually place an
  /// order for — the backend checks the same bucket-scoped subtotal, so a
  /// panel that clears the bar here can't turn around and get rejected
  /// there (see CheckoutService.CreateOrderFromCartAsync/
  /// BuildPreorderOrdersFromCartAsync).
  Widget _buildCheckoutPanel(
    BuildContext context, {
    required String amountLabel,
    required String amount,
    required double subtotal,
    required VoidCallback onCheckout,
    required CheckoutSettings settings,
    bool showTaxNote = false,
    bool hasExtraCharges = false,
    String buttonLabel = 'PROCEED TO BUY',
  }) {
    final belowMin = settings.isBelowMinimum(subtotal);
    final shortfall = settings.shortfall(subtotal);
    final progress =
        (settings.hasMinimum ? subtotal / settings.minimumOrderValue : 1.0)
            .clamp(0.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (belowMin) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.shopping_bag_outlined,
                      size: 13,
                      color: Color(0xFFE65100),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'Add ${formatInr(shortfall)} more · Min. order ${formatInr(settings.minimumOrderValue)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE65100),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: const Color(0xFFEEEEEE),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFFE65100),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Divider(height: 1, color: Color(0xFFF0F0F0)),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 14),
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      amountLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: kEyebrow,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        amount,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                          letterSpacing: -0.5,
                          height: 1.05,
                        ),
                      ),
                    ),
                    if (showTaxNote)
                      const Text(
                        'Inclusive of all taxes',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: kEyebrow,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    // Right under the price it qualifies — the only
                    // extra-charges signal shown for a mixed cart, since
                    // its Bill Summary is hidden there (see _buildBody).
                    if (hasExtraCharges) ...[
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '+',
                            style: TextStyle(
                              fontSize: 11,
                              color: kInk,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              'Additional Charges',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                color: kInk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 6,
                child: Container(
                  height: 54,
                  decoration: BoxDecoration(
                    gradient: belowMin
                        ? const LinearGradient(
                            colors: [Color(0xFFBDBDBD), Color(0xFF9E9E9E)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : const LinearGradient(
                            colors: [kEmerald, kEmeraldDark],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: (belowMin ? Colors.grey : kEmerald).withValues(
                          alpha: 0.20,
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: onCheckout,
                      child: Center(
                        child: belowMin
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.add_shopping_cart_rounded,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'ADD ${formatInr(shortfall)} MORE',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.1,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    buttonLabel,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 17,
                                    color: Colors.white,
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
        ),
      ],
    );
  }

  /// Whether this cart mixes regular and preorder items — checkout will
  /// place these as 2 separate orders since they can't share one delivery
  /// date, which is worth surfacing to the customer as early as the cart
  /// screen, not just buried at the final Review step.
  bool _isMixedPreorderCart(CartModel cart) =>
      cart.items.any((i) => i.isPreorder) &&
      cart.items.any((i) => !i.isPreorder);

  /// Explains preorder up front, as soon as the cart opens with a
  /// preorder-requiring, no-slot-yet cart — the bottom-bar banner alone is
  /// small text easy to miss below a long item list, and by the time the
  /// customer notices it (usually at checkout) it reads as a surprise
  /// rather than something they were told about. Shown at most once per
  /// visit to this screen (see [_preorderDialogShown]).
  Future<void> _showPreorderInfoDialog(
    BuildContext context,
    CartModel cart,
  ) async {
    final mixed = _isMixedPreorderCart(cart);
    final allSelected = cart.hasAllPreorderSelections;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: kEmerald.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  mixed && allSelected
                      ? Icons.call_split_rounded
                      : Icons.event_available_rounded,
                  color: kEmeraldDark,
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                mixed && allSelected
                    ? 'Your order will be split'
                    : 'Preorder item in your cart',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                !allSelected
                    ? (mixed
                          ? 'Some items in your cart are available on preorder, with delivery on a date you choose. Since your cart also has regular items that ship right away, they can\'t share one delivery — this will be placed as 2 separate orders.\n\nSelect a delivery slot for the preorder item to continue.'
                          : 'The item(s) in your cart are available on preorder — delivery happens on a date and time slot you choose, not right away.\n\nSelect a delivery slot to continue.')
                    : 'Some items in your cart are on preorder with delivery on your chosen date, while the rest are regular items that ship right away. Since they can\'t share one delivery, you\'ll place these as 2 separate orders — check out either one first, whenever you\'re ready.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: kInk.withValues(alpha: 0.72),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    // Already fully selected (mixed-cart heads-up only) —
                    // nothing left to pick, just dismiss.
                    if (allSelected || cart.preorderGroups.isEmpty) return;
                    final unselected = cart.preorderGroups.where(
                      (g) => !g.hasSelection,
                    );
                    final target = unselected.isNotEmpty
                        ? unselected.first
                        : cart.preorderGroups.first;
                    if (context.mounted) _openPreorderSheet(context, target);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kEmerald,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    allSelected ? 'Got it' : 'Select Delivery Slot',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              if (!allSelected) ...[
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text(
                    'Maybe later',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: kEyebrow,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the delivery-slot picker for one preorder group and, if the user
  /// confirms a choice, dispatches it to the bloc. Returns true once a
  /// selection was made (so the checkout gate below knows it can proceed),
  /// false if the user dismissed the sheet without picking anything.
  Future<bool> _openPreorderSheet(
    BuildContext context,
    PreorderGroup group,
  ) async {
    // With 2+ preorder groups in the cart, this same sheet opens repeatedly
    // for different groups — with no item context shown, there was no way
    // to tell which one a slot pick actually applied to.
    final cartItems = context.read<CartBloc>().state.cart?.items ?? const [];
    final groupItemNames = cartItems
        .where((it) => group.productIds.contains(it.productId))
        .map((it) => it.name)
        .toList();
    final itemsLabel = groupItemNames.isEmpty
        ? null
        : groupItemNames.length == 1
        ? groupItemNames.first
        : '${groupItemNames.first} +${groupItemNames.length - 1} more';

    final result = await PreorderSlotSheet.show(
      context,
      windowDays: group.windowDays,
      minLeadHours: group.minLeadHours,
      slots: group.slots,
      initialDate: group.selectedDate,
      initialSlotId: group.selectedSlotId,
      itemsLabel: itemsLabel,
    );
    if (result == null || !context.mounted) return false;
    context.read<CartBloc>().add(
      CartPreorderSlotSelected(
        ruleId: group.ruleId,
        deliveryDate: result.date,
        slotId: result.slotId,
      ),
    );
    return true;
  }

  /// Opens checkout for one bucket of the cart — [preorder] selects which:
  /// true for the (possibly several-group, combined) preorder items, false
  /// for the regular items. Either can now be checked out first regardless
  /// of what's left in the other bucket — see CheckoutService.
  /// CreateOrderFromCartAsync/BuildPreorderOrdersFromCartAsync on the API
  /// side, which independently price and remove only their own bucket.
  Future<void> _openCheckoutFor(
    BuildContext context, {
    required bool preorder,
  }) async {
    // Check minimum order value before proceeding — scoped to just this
    // bucket's own items, matching the backend's own per-bucket guard.
    if (!context.mounted) return;
    final cartItems = context.read<CartBloc>().state.cart?.items ?? const [];
    final bucketItems = cartItems
        .where((i) => i.isPreorder == preorder)
        .toList();
    final cartTotal = bucketItems.fold(0.0, (s, i) => s + i.total);
    final settings = preorder ? _preorderSettings : _settings;
    if (settings.isBelowMinimum(cartTotal)) {
      final shortfall = settings.shortfall(cartTotal);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.shopping_cart_outlined,
                color: Color(0xFFE65100),
                size: 22,
              ),
              SizedBox(width: 10),
              Text(
                'Minimum Order Required',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          content: Text(
            'The minimum order value is '
            '${formatInr(settings.minimumOrderValue)}.\n\n'
            'Please add ${formatInr(shortfall)} more to proceed.',
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(
                'GOT IT',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final isGuest = prefs.getBool('is_guest') ?? true;

    if (!context.mounted) return;

    if (isGuest) {
      // Capture guest cart ID before login so we can merge it after auth.
      final guestCartId = context.read<CartBloc>().state.cart?.id;

      final result = await showModalBottomSheet<LoginBottomSheetResult>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => const LoginBottomSheet(),
      );

      if (result == null) return; // user dismissed without logging in
      if (!context.mounted) return;

      // Merge the guest cart into the authenticated customer's cart so items
      // added before login are not lost.
      if (guestCartId != null) {
        try {
          await ApiService().mergeCart(guestCartId);
        } catch (e) {
          debugPrint('[Cart] guest cart merge failed: $e');
        }
        if (context.mounted) {
          context.read<CartBloc>().add(const CartLoadRequested());
        }
      }

      if (!context.mounted) return;

      if (result.needsProfileCompletion) {
        // New user — collect profile details first, then go to checkout.
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const ProfileCompletionScreen(fromCart: true),
          ),
        );
        return;
      }
      // Existing user — fall through to checkout.
    }

    if (!context.mounted) return;

    // Preorder gate — mirrors the minimum-order check above: block entry to
    // checkout until EVERY preorder group has a chosen delivery slot, same
    // shape as the authoritative re-check PlacePreorderOrdersAsync does on
    // the API side. Multiple groups are prompted one after another. Only
    // applies when checking out the preorder bucket — the regular bucket
    // needs no slot selection at all.
    if (preorder) {
      final cartForGate = context.read<CartBloc>().state.cart;
      if (cartForGate != null && cartForGate.requiresPreorder) {
        for (final group in cartForGate.preorderGroups) {
          if (group.hasSelection) continue;
          if (!context.mounted) return;
          final picked = await _openPreorderSheet(context, group);
          if (!picked || !context.mounted) return;
        }
      }
    }

    if (!context.mounted) return;
    final cartBloc = context.read<CartBloc>();
    Navigator.of(context).push(
      MaterialPageRoute(
        // Either bucket can be checked out first — CheckoutScreen itself
        // re-checks the cart afterward and, if the other bucket still has
        // items, shows an interstitial and returns here instead of
        // treating this as the final step (see checkout_screen.dart's
        // placed-state handling).
        builder: (_) => BlocProvider.value(
          value: cartBloc,
          child: CheckoutScreen(preorderMode: preorder),
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final bloc = context.read<CartBloc>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Clear bag?'),
        content: const Text('All items will be removed from your bag.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorColor),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      bloc.add(const CartCleared());
    }
  }
}

class _CartGroup {
  final String storeName;
  final List<CartItemModel> items;
  const _CartGroup({required this.storeName, required this.items});
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _HeaderIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: onTap == null ? 0.10 : 0.18),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(
            icon,
            size: 19,
            color: Colors.white.withValues(alpha: onTap == null ? 0.55 : 1.0),
          ),
        ),
      ),
    );
  }
}

class _StoreHeading extends StatelessWidget {
  final String name;
  final int count;
  const _StoreHeading({required this.name, required this.count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [kEmerald, kEmeraldDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.storefront_rounded,
              size: 15,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: kInk,
                letterSpacing: 1.4,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: kPillBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$count ${count == 1 ? 'item' : 'items'}',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: kEyebrow,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One standalone card for a delivery group — its own white background,
/// border, rounded corners and shadow, fully separate from any other
/// group's card, with an optional [header] and spacing before [child]. A
/// colored [borderColor] (rather than a background tint) marks a preorder
/// group without diluting the contrast its own slot indicator needs to
/// stand out against the card. See [_CartScreenState._buildStoreItemCards].
class _DeliveryGroupCard extends StatelessWidget {
  final Widget? header;
  final Widget child;
  final Color? borderColor;

  const _DeliveryGroupCard({
    this.header,
    required this.child,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor ?? kCardBorder, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(children: [?header, child]),
      ),
    );
  }
}

/// One bucket ("all pending preorder items" or "all regular items") of a
/// mixed cart as a single card — [sections] (headers + item rows, possibly
/// spanning several preorder groups) followed by a divider and [action]
/// (the bucket's own "Proceed to Buy" row), all inside one border/shadow so
/// it reads as one connected unit rather than separate boxes stacked with
/// gaps between them. See [_CartScreenState._buildPreorderBucketCard]/
/// [_buildRegularBucketCard].
class _BucketCard extends StatelessWidget {
  final List<Widget> sections;
  final Widget action;
  final Color? borderColor;

  const _BucketCard({
    required this.sections,
    required this.action,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor ?? kCardBorder, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(
          children: [
            ...sections,
            const Divider(height: 1, color: Color(0xFFF0F0F0)),
            action,
          ],
        ),
      ),
    );
  }
}

/// Section heading at the top of each delivery-group card — "PREORDER
/// DELIVERY {n}" for a preorder group (named that way, not just "DELIVERY
/// {n}", so it's clear WHY this group is separate — it isn't an ordinary
/// shipment, it's a preorder with its own chosen slot), or "STANDARD
/// DELIVERY" for the regular-item card. Shown only once the cart has at
/// least one preorder group (see [_CartScreenState._buildStoreItemCards]),
/// so it's unmistakable which items ship together on which schedule, and
/// that a second (or third) preorder group with a different slot is
/// genuinely a separate delivery, not a variant of the first. A filled
/// background band (not just bold small text) makes it read as an actual
/// section heading rather than a caption easy to skim past.
class _DeliveryGroupHeader extends StatelessWidget {
  final String label;
  final Widget leading;
  final Color color;
  final Color background;

  const _DeliveryGroupHeader._({
    required this.label,
    required this.leading,
    required this.color,
    required this.background,
  });

  factory _DeliveryGroupHeader.preorder(int number) => _DeliveryGroupHeader._(
    label: 'PREORDER DELIVERY $number',
    color: kEmeraldDark,
    background: kEmerald.withValues(alpha: 0.10),
    leading: Container(
      width: 20,
      height: 20,
      decoration: const BoxDecoration(color: kEmerald, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        '$number',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    ),
  );

  factory _DeliveryGroupHeader.standard() => _DeliveryGroupHeader._(
    label: 'STANDARD DELIVERY',
    // kEyebrow text on kPillBg was two washed-out greys stacked on top of
    // each other — effectively invisible. Mirrors the preorder header's
    // structure (solid colored badge + colored bold text + tinted
    // background) with kBlueAccent instead of emerald, so both group
    // cards read with equal visual weight.
    color: kBlueAccent,
    background: kBlueAccent.withValues(alpha: 0.10),
    leading: Container(
      width: 20,
      height: 20,
      decoration: const BoxDecoration(
        color: kBlueAccent,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.local_shipping_outlined,
        size: 12,
        color: Colors.white,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(color: background),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.4,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _BagItemRow extends StatelessWidget {
  final CartItemModel item;
  final bool isBusy;

  /// The preorder group this item belongs to, when [CartItemModel.isPreorder]
  /// — null for a regular item. Shown as a delivery-slot indicator right
  /// below this item, rather than aggregated elsewhere, so it's obvious
  /// which items the slot applies to.
  final PreorderGroup? preorderGroup;

  /// How many cart items share [preorderGroup]'s rule — shown on the
  /// indicator so it's clear a shared slot applies to more than just this
  /// one item. 0/1 when not applicable or the group has only this item.
  final int preorderGroupItemCount;
  final void Function(PreorderGroup group)? onTapPreorderSlot;

  const _BagItemRow({
    required this.item,
    required this.isBusy,
    this.preorderGroup,
    this.preorderGroupItemCount = 0,
    this.onTapPreorderSlot,
  });

  @override
  Widget build(BuildContext context) {
    final priceText = item.formattedPrice ?? formatInr(item.price);
    final lineTotalText = item.formattedTotal ?? formatInr(item.total);
    final mrpText = item.formattedOriginalPrice;
    final hasMrp = mrpText != null && (item.originalPrice ?? 0) > item.price;
    final double savings = hasMrp
        ? (item.originalPrice! - item.price) * item.quantity
        : 0;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openProductDetails(context),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildThumb(),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: kInk,
                                letterSpacing: -0.2,
                                height: 1.3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isBusy)
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: kMuted,
                              ),
                            )
                          else
                            GestureDetector(
                              onTap: () async {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    title: const Text('Remove item?'),
                                    content: Text(
                                      'Remove "${item.name}" from your bag?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppColors.errorColor,
                                        ),
                                        child: const Text('Remove'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed == true && context.mounted) {
                                  context.read<CartBloc>().add(
                                    CartItemRemoved(item.id),
                                  );
                                }
                              },
                              child: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: Colors.redAccent,
                              ),
                            ),
                        ],
                      ),
                      if (item.isPreorder) ...[
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: kEmerald,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'PREORDER',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                      if (item.sku != null && item.sku!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'SKU: ${item.sku}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: kEyebrow,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (item.selectedOptions.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: item.selectedOptions
                              .map((opt) => _VariantChip(option: opt))
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            priceText,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: kInk,
                              letterSpacing: -0.5,
                            ),
                          ),
                          if (hasMrp)
                            Text(
                              mrpText,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: kEyebrow,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.lineThrough,
                                decorationColor: kEyebrow,
                              ),
                            ),
                          if (savings > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: kEmerald.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '−${formatInr(savings)}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: kEmeraldDark,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (item.quantity > 1)
                            Text(
                              'Total  $lineTotalText',
                              style: const TextStyle(
                                fontSize: 11,
                                color: kEyebrow,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          _QuantityStepper(item: item, disabled: isBusy),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (item.isPreorder && preorderGroup != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: _InlinePreorderSlotIndicator(
                group: preorderGroup!,
                itemCount: preorderGroupItemCount,
                onTap: () => onTapPreorderSlot?.call(preorderGroup!),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Same urlKey-else-sku fallback ProductCard._openDetails uses on the
  /// home/category grids, so a cart row opens the same product page a
  /// storefront tap would — cart items don't always carry a urlKey
  /// depending on how they were added, so sku is the fallback identifier.
  void _openProductDetails(BuildContext context) {
    final key = (item.productUrlKey != null && item.productUrlKey!.isNotEmpty)
        ? item.productUrlKey!
        : (item.sku ?? '');
    if (key.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ProductDetailsScreen(urlKey: key)),
    );
  }

  Widget _buildThumb() {
    final url = item.baseImageUrl;
    return Container(
      width: 90,
      height: 90,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: kPageBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: kCardBorder, width: 0.8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: url != null
            ? CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.contain,
                placeholder: (_, __) => Container(color: kPillBg),
                errorWidget: (_, __, ___) => Container(
                  color: kPillBg,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.image_not_supported_outlined,
                    color: Color(0xFFCBD5E1),
                    size: 24,
                  ),
                ),
              )
            : Container(
                color: kPillBg,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.shopping_bag_outlined,
                  color: Color(0xFFCBD5E1),
                  size: 24,
                ),
              ),
      ),
    );
  }
}

/// Delivery-slot indicator shown directly under a preorder item, so it's
/// obvious at a glance which items a chosen slot applies to — rather than
/// one aggregated block elsewhere in the cart that doesn't visually connect
/// back to any particular item.
class _InlinePreorderSlotIndicator extends StatelessWidget {
  final PreorderGroup group;

  /// How many cart items share this group's rule — when > 1, the eyebrow
  /// label says so, since this one slot selection applies to all of them
  /// together, not just the item it's rendered under.
  final int itemCount;
  final VoidCallback onTap;

  const _InlinePreorderSlotIndicator({
    required this.group,
    required this.itemCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasSelection = group.hasSelection;
    final summary = hasSelection ? _formatPreorderSummary(group) : null;
    // The date and its time slot render on their own separate lines (see
    // below) instead of one combined "Tomorrow · Morning · 9 AM - 12 PM"
    // string — that read as cramped, squeezed up against the CHANGE
    // button on one line. Deliberately no maxLines/ellipsis on either line
    // — a truncated delivery date/time is actively misleading, so long
    // values wrap instead.
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: kEmerald.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kEmerald.withValues(alpha: 0.45)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: kEmerald.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                hasSelection
                    ? Icons.event_available_rounded
                    : Icons.event_busy_rounded,
                size: 15,
                color: kEmeraldDark,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    itemCount > 1
                        ? 'PREORDER DELIVERY · $itemCount ITEMS'
                        : 'DELIVERY SCHEDULE',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                      color: kEmeraldDark,
                    ),
                  ),
                  const SizedBox(height: 3),
                  if (summary != null) ...[
                    // The date/period is context; the time range is the
                    // actual actionable detail (it's what the customer
                    // needs to be home/available for), so it gets the
                    // bigger, bolder, brand-colored treatment — same
                    // "small label, prominent value" pattern the price
                    // uses elsewhere in this card.
                    Text(
                      summary.dayAndPeriod,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: kInk.withValues(alpha: 0.7),
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      summary.timeRange,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: kEmeraldDark,
                        height: 1.15,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ] else
                    const Text(
                      'Choose a delivery date & time',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: kInk,
                        height: 1.3,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: hasSelection ? Colors.white : kEmerald,
                borderRadius: BorderRadius.circular(8),
                border: hasSelection
                    ? Border.all(color: kEmerald.withValues(alpha: 0.4))
                    : null,
              ),
              child: Text(
                hasSelection ? 'CHANGE' : 'SELECT',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                  color: hasSelection ? kEmeraldDark : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VariantChip extends StatelessWidget {
  final CartItemOption option;
  const _VariantChip({required this.option});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: kPillBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: kMuted,
            letterSpacing: 0.4,
          ),
          children: [
            TextSpan(text: '${option.label.toUpperCase()} · '),
            TextSpan(
              text: option.value.toUpperCase(),
              style: const TextStyle(color: kInk, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  final CartItemModel item;
  final bool disabled;

  const _QuantityStepper({required this.item, required this.disabled});

  void _change(BuildContext context, int delta) {
    final next = item.quantity + delta;

    // Tapping "+" while already at the cap (or "-" while already at the
    // floor) still calls through here rather than being disabled outright —
    // a silently-disabled button gives the user no explanation for why
    // nothing happened, so we show a toast instead.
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

  /// Whether the + button is at the cap (dims it, but it stays tappable).
  bool get _isAtMaxQty => item.maxQty != null && item.quantity >= item.maxQty!;

  /// Whether the - button is at the floor (dims it, but it stays tappable).
  bool get _isAtMinQty => item.quantity <= item.minQty || item.quantity <= 1;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: disabled ? kEmerald.withValues(alpha: 0.3) : kEmerald,
          width: 1.2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            // Stays tappable even at the floor (only truly disabled while a
            // mutation is in flight) so tapping it still surfaces the "why"
            // toast instead of doing nothing.
            onTap: disabled ? null : () => _change(context, -1),
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Icon(
                Icons.remove_rounded,
                size: 16,
                color: (disabled || _isAtMinQty)
                    ? kEmerald.withValues(alpha: 0.3)
                    : kEmerald,
              ),
            ),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 28),
            alignment: Alignment.center,
            child: Text(
              '${item.quantity}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: (disabled || _isAtMaxQty)
                    ? kEmerald.withValues(alpha: 0.4)
                    : kEmeraldDark,
              ),
            ),
          ),
          InkWell(
            // Stays tappable even at the cap (only truly disabled while a
            // mutation is in flight) so tapping it still surfaces the "why"
            // toast instead of doing nothing.
            onTap: disabled ? null : () => _change(context, 1),
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Icon(
                Icons.add_rounded,
                size: 16,
                color: (disabled || _isAtMaxQty)
                    ? kEmerald.withValues(alpha: 0.3)
                    : kEmerald,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SavingsStrip extends StatelessWidget {
  final CartModel cart;
  const _SavingsStrip({required this.cart});

  @override
  Widget build(BuildContext context) {
    double mrpSavings = 0;
    for (final i in cart.items) {
      final mrp = i.originalPrice;
      if (mrp != null && mrp > i.price) {
        mrpSavings += (mrp - i.price) * i.quantity;
      }
    }
    final totalSavings = mrpSavings + cart.discountAmount;
    if (totalSavings <= 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFD1FAE5), Color(0xFFECFDF5)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kEmerald.withValues(alpha: 0.30), width: 0.8),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [kEmerald, kEmeraldDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.local_offer_rounded,
              color: Colors.white,
              size: 17,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'YAYY! YOU\'RE SAVING',
                  style: TextStyle(
                    fontSize: 10,
                    color: kEmeraldDark,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '${formatInr(totalSavings)} on this order',
                  style: const TextStyle(
                    fontSize: 14,
                    color: kEmeraldDark,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.celebration_rounded, color: kEmerald, size: 22),
        ],
      ),
    );
  }
}

class _BillSummaryCard extends StatelessWidget {
  final CartModel cart;
  const _BillSummaryCard({required this.cart});

  @override
  Widget build(BuildContext context) {
    final subTotal = cart.formattedSubTotal ?? formatInr(cart.subTotal);
    final grandTotal = cart.formattedGrandTotal ?? formatInr(cart.grandTotal);
    final hasTax = cart.taxTotal > 0;
    final hasDiscount = cart.discountAmount > 0;
    // Preorder orders never carry a shipping charge at all — delivery
    // already happens at the slot the customer picked, not a speed tier
    // resolved at checkout (see CheckoutService.ComputeGroupOrderTotalsAsync,
    // which always passes includeShipping: false for a preorder group). So
    // a pure-preorder cart should never show this pending "TBD" line — it
    // will never actually be charged.
    final hasRegularItems = cart.items.any((i) => !i.isPreorder);

    double itemDiscount = 0;
    for (final i in cart.items) {
      final mrp = i.originalPrice;
      if (mrp != null && mrp > i.price) {
        itemDiscount += (mrp - i.price) * i.quantity;
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kCardBorder, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: kInk.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section header with accent bar
          Row(
            children: [
              Container(
                width: 3.5,
                height: 17,
                decoration: BoxDecoration(
                  color: kBlueAccent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'BILL SUMMARY',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: kBlueAccent,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _BillRow(
            label:
                'Item total (${cart.itemsCount} ${cart.itemsCount == 1 ? 'item' : 'items'})',
            value: subTotal,
          ),
          if (itemDiscount > 0) ...[
            const SizedBox(height: 12),
            _BillRow(
              label: 'Item discount',
              value: '− ${formatInr(itemDiscount)}',
              valueColor: kEmeraldDark,
            ),
          ],
          if (hasDiscount) ...[
            const SizedBox(height: 12),
            _BillRow(
              label: cart.couponCode != null && cart.couponCode!.isNotEmpty
                  ? 'Coupon (${cart.couponCode})'
                  : 'Coupon discount',
              value:
                  '− ${cart.formattedDiscountAmount ?? formatInr(cart.discountAmount)}',
              valueColor: kEmeraldDark,
            ),
          ],
          if (hasTax) ...[
            const SizedBox(height: 12),
            _BillRow(
              label: 'Taxes & charges',
              value: cart.formattedTaxTotal ?? formatInr(cart.taxTotal),
            ),
          ],
          for (final charge in cart.extraCharges) ...[
            const SizedBox(height: 12),
            _BillRow(label: charge.name, value: formatInr(charge.amount)),
          ],
          if (hasRegularItems) ...[
            const SizedBox(height: 12),
            const _BillRow(
              label: 'Delivery Charges',
              value: 'Calculated at checkout',
              valueColor: kEyebrow,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: DashedDivider(),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: Text(
                  'Cart Total',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: kInk,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    grandTotal,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: kInk,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (itemDiscount + cart.discountAmount > 0) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFD1FAE5), Color(0xFFECFDF5)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: kEmerald.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  'YOU SAVE ${formatInr(itemDiscount + cart.discountAmount)}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: kEmeraldDark,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BillRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _BillRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: kMuted,
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            color: valueColor ?? kInk,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.1,
          ),
        ),
      ],
    );
  }
}

/// Evenly-spaced dashes between line items and the grand total.
class DashedDivider extends StatelessWidget {
  const DashedDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const dashWidth = 4.0;
        const dashGap = 4.0;
        final count = (constraints.maxWidth / (dashWidth + dashGap)).floor();
        return Row(
          children: List.generate(count, (_) {
            return Container(
              width: dashWidth,
              height: 1.2,
              margin: const EdgeInsets.only(right: dashGap),
              color: const Color(0xFFE2E8F0),
            );
          }),
        );
      },
    );
  }
}

class _EmptyCartView extends StatelessWidget {
  final VoidCallback? onShop;

  const _EmptyCartView({this.onShop});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    kEmerald.withValues(alpha: 0.14),
                    kEmerald.withValues(alpha: 0.05),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: kEmerald.withValues(alpha: 0.15),
                  width: 1,
                ),
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 56,
                color: kEmeraldDark,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'YOUR BAG IS EMPTY',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: kInk,
                letterSpacing: 2.0,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Looks like you haven\'t added anything yet.\nExplore our stores to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: kMuted,
                fontWeight: FontWeight.w500,
                height: 1.5,
              ),
            ),
            if (onShop != null) ...[
              const SizedBox(height: 24),
              Container(
                height: 50,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [kEmerald, kEmeraldDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: kEmerald.withValues(alpha: 0.30),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onShop,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 28),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.storefront_rounded,
                            size: 17,
                            color: Colors.white,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'CONTINUE SHOPPING',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
