/// Set by admin screens after they mutate data the Dashboard tab's summary
/// stats reflect (vendor count/active-status, so far) so the Dashboard tab
/// knows to refresh the next time the admin switches back to it — instead of
/// silently continuing to show whatever it fetched on first load.
///
/// The Dashboard tab lives inside AdminMainScreen's IndexedStack, so it's
/// never disposed/re-initState'd on tab switch — there's nothing to
/// otherwise notice a mutation made on a different tab. AdminMainScreen
/// consumes this flag itself whenever the admin switches to the Dashboard
/// tab (see its _switchTab) and calls AdminDashboardScreenState.reload() if
/// it's set. Same plain-static-flag shape as HomeRefreshSignal, for the
/// same reason: tying this to every tab switch unconditionally would
/// refetch and flicker the Dashboard on every ordinary "just looking"
/// switch, not just the ones after an actual mutation.
class AdminStatsRefreshSignal {
  AdminStatsRefreshSignal._();

  static bool _dirty = false;

  static void markDirty() => _dirty = true;

  /// Returns true (and clears the flag) if a refresh is pending.
  static bool consumeDirty() {
    if (!_dirty) return false;
    _dirty = false;
    return true;
  }
}
