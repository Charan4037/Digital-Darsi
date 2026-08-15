/// Set by admin screens after they mutate data the customer Home screen
/// displays (category/banner sort order, so far) so Home knows to refresh
/// its cached catalog data the next time it regains focus — instead of
/// silently continuing to show whatever it fetched before the admin edit
/// until the user manually pulls to refresh.
///
/// Deliberately a plain static flag rather than tying the refresh to every
/// `didPopNext` on Home: that fires for far more common navigation (cart,
/// checkout, notifications) where refetching categories/banners would just
/// be wasted work and a visible loading flicker for no reason.
class HomeRefreshSignal {
  HomeRefreshSignal._();

  static bool _dirty = false;

  static void markDirty() => _dirty = true;

  /// Returns true (and clears the flag) if a refresh is pending.
  static bool consumeDirty() {
    if (!_dirty) return false;
    _dirty = false;
    return true;
  }
}
