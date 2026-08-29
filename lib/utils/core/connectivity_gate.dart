import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/string_constants.dart';
import '../theme/app_colors.dart';

/// Wraps the whole app (via `MaterialApp.builder`) and shows a blocking
/// "No Internet Connection" screen on top of whatever route is currently
/// active whenever the device has no working internet — and swaps back
/// automatically the moment it returns. [child] (the Navigator/route tree)
/// stays mounted underneath the whole time, so in-progress screens (cart,
/// checkout form input, scroll position) are never torn down or reset by a
/// connectivity blip.
class ConnectivityGate extends StatefulWidget {
  final Widget child;
  const ConnectivityGate({super.key, required this.child});

  @override
  State<ConnectivityGate> createState() => _ConnectivityGateState();
}

class _ConnectivityGateState extends State<ConnectivityGate> {
  // While offline, re-check on a timer too — a device can stay "connected"
  // at the Wi-Fi/mobile interface level (what onConnectivityChanged reports)
  // through a router WAN outage or captive portal, so recovery wouldn't
  // otherwise fire a new event.
  static const _pollInterval = Duration(seconds: 5);
  static const _lookupTimeout = Duration(seconds: 4);

  final _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _pollTimer;
  bool _offline = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _evaluate();
    _sub = _connectivity.onConnectivityChanged.listen((_) => _evaluate());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  /// An active Wi-Fi/mobile interface doesn't guarantee a real route to the
  /// internet (dead router WAN, captive portal, ISP outage) — a DNS lookup
  /// is the cheapest way to confirm actual reachability instead of trusting
  /// interface state alone.
  Future<bool> _hasRealInternet() async {
    try {
      final result =
          await InternetAddress.lookup('google.com').timeout(_lookupTimeout);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _evaluate() async {
    final interfaces = await _connectivity.checkConnectivity();
    final hasInterface = interfaces.any((r) => r != ConnectivityResult.none);
    final online = hasInterface && await _hasRealInternet();
    if (!mounted) return;
    setState(() => _offline = !online);
    _syncPolling();
  }

  void _syncPolling() {
    if (_offline && _pollTimer == null) {
      _pollTimer = Timer.periodic(_pollInterval, (_) => _evaluate());
    } else if (!_offline && _pollTimer != null) {
      _pollTimer!.cancel();
      _pollTimer = null;
    }
  }

  Future<void> _retryNow() async {
    setState(() => _checking = true);
    await _evaluate();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_offline) _NoInternetScreen(checking: _checking, onRetry: _retryNow),
      ],
    );
  }
}

class _NoInternetScreen extends StatelessWidget {
  final bool checking;
  final VoidCallback onRetry;
  const _NoInternetScreen({required this.checking, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    // This overlay covers whatever screen was underneath, including its
    // AppBar — without its own explicit style, the status bar falls back to
    // an opaque default (usually white) instead of picking up the app's
    // normal transparent-bar-with-dark-icons look, leaving a mismatched
    // white strip above the cream background.
    return Positioned.fill(
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
        ),
        child: Material(
          color: AppColors.backgroundColor,
          child: SafeArea(
            child: Stack(
              children: [
                // App branding, pinned near the top — logo card + app name
                // side by side, same treatment as the logo on
                // login_screen.dart just scaled down, so this blocking
                // overlay still reads as part of the app rather than a
                // generic system error page. Kept separate from the centered
                // content below (only this row was asked to move to the top).
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          height: 84,
                          width: 84,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.accentColor.withValues(alpha: 0.15),
                                blurRadius: 16,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(9.0),
                            child: Image.asset(
                              'assets/images/app_logo.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Text(
                          StringConstants.appName,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textColor,
                            letterSpacing: -0.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(
                            color: AppColors.accentColor.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.wifi_off_rounded,
                            size: 52,
                            color: AppColors.accentColor,
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'No Internet Connection',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Please check your Wi-Fi or mobile data and try again.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.secondaryTextColor,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 22),
                        ElevatedButton.icon(
                          onPressed: checking ? null : onRetry,
                          icon: checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 18),
                          label: Text(checking ? 'Checking...' : 'Retry'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.textColor,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            minimumSize: const Size(140, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
