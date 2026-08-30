/// Tracks whether the home-screen roadblock popup has already been shown
/// this app session. A static in-memory flag is enough — it naturally
/// resets when the app process is killed and relaunched, which is exactly
/// the "once per session" boundary the popup should respect regardless of
/// home screen rebuilds or store-tab switches.
///
/// Only marked shown once a popup has actually been displayed — NOT the
/// moment a check is attempted. A transient network failure (or, on the
/// device, a dev API that's briefly unreachable) must not permanently burn
/// this for the rest of the session: the caller should be able to retry on
/// the next store-tab switch or pull-to-refresh until it actually succeeds.
class RoadblockSessionGate {
  RoadblockSessionGate._();

  static bool _shown = false;

  /// Whether it's still worth fetching/showing the popup this session.
  static bool get canCheck => !_shown;

  /// Call once a popup has actually been displayed to the user.
  static void markShown() {
    _shown = true;
  }

  /// Called when the app is opening straight into a deep link or a tapped
  /// push notification — the user already has explicit intent to go
  /// somewhere else, so the popup should never interrupt that, this launch
  /// or any later one.
  static void suppressForThisLaunch() {
    _shown = true;
  }
}
