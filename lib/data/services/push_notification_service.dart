import 'dart:io' show Platform;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_service.dart';
import '../api/auth_storage.dart';
import 'device_info_service.dart';
import '../../utils/theme/app_colors.dart';

/// Top-level handler for FCM messages received while the app is in the
/// background or terminated. **Must** be a top-level (or static) function
/// annotated with `@pragma('vm:entry-point')` — Flutter spawns a separate
/// isolate to run it, so it cannot capture state from the main isolate.
///
/// The system tray notification is rendered automatically by FCM when the
/// payload includes a `notification` block, so this handler is a no-op
/// for now. Wire data-only messages here if you need to do work without
/// showing UI (e.g. cache invalidation).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('[Push][bg] ${message.messageId} data=${message.data}');
}

/// Glue between Firebase Cloud Messaging, the platform notification
/// channels, and our backend's device-token registry.
///
/// Lifecycle:
///   - `initialize()` — wires the foreground/background/terminated handlers
///     and creates the local-notification channel. Safe to call once at
///     app boot, before the user logs in.
///   - `registerWithBackend()` — once the user is authenticated, posts the
///     FCM token to the API so the server can target this device.
///   - `unregisterFromBackend()` — on logout, removes the token from the
///     server and deletes it locally so the next user sees a fresh token.
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  // Channel id is versioned. Android 8+ locks a channel's sound/importance
  // the first time it's created and ignores subsequent reconfigures — the
  // only way to ship a new sound/importance default is a new channel id.
  // Bump the suffix when changing channel behavior. Old channels remain
  // visible in app settings but receive no traffic.
  static const String _defaultChannelId = 'digital_darsi_default_v1';
  static const String _defaultChannelName = 'General';
  static const String _defaultChannelDescription =
      'Order updates, promotions and account notifications.';

  // SharedPreferences flag — once the user has been shown the in-app
  // rationale dialog (and either accepted or declined) we don't bother
  // them again. Re-asking ignores Android's "don't ask again" anyway, so
  // there's no benefit to re-prompting from our side.
  static const String _permissionAskedKey = 'notif_permission_prompted_v1';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  String? _registeredToken;

  /// One-time setup. Call after `Firebase.initializeApp()` in `main()`.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    // Background isolate handler MUST be registered before any other call
    // into FirebaseMessaging or messages received while the app is killed
    // will be silently dropped by the platform.
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _initLocalNotifications();
    // NOTE: we intentionally do NOT request notification permission here.
    // Doing it from `main()` fires the OS dialog before any UI is on
    // screen, which is jarring and gives the user no context for what
    // they're being asked. Instead, `requestPermissionWithRationale()` is
    // called from the splash screen after a rationale dialog explains
    // why we want the permission. See that method for details.

    // iOS only: ask FCM to also surface notifications while the app is
    // in the foreground (Android shows them via our local channel below).
    await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onMessage.listen(_onForegroundMessage);
    FirebaseMessaging.onMessageOpenedApp.listen(_onMessageOpened);

    // Re-register whenever FCM rotates the token (re-install, data clear,
    // or just routine rotation). Without this the server's record goes
    // stale and the user stops getting pushes.
    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
      debugPrint('[Push] Token refreshed.');
      _registeredToken = null; // force re-post
      registerWithBackend();
    });

    // If the app was launched by tapping a notification while terminated,
    // the message is delivered here. Hold onto it so the app can navigate
    // once the home screen mounts.
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      debugPrint('[Push] App launched from notification: ${initial.messageId}');
      _pendingTapPayload = initial.data;
    }
  }

  Future<void> _initLocalNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _localNotifications.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: (response) {
        debugPrint('[Push] Local notification tapped: ${response.payload}');
        // Mirror the FCM tap path so any router/navigation logic only has
        // to live in one place.
        _onMessageOpened(RemoteMessage(data: _decodePayload(response.payload)));
      },
    );

    // Recreate the channel idempotently. Sound + vibration set EXPLICITLY
    // because some OEMs (MIUI in particular) default new app channels to
    // silent; relying on Android's implicit defaults isn't reliable.
    const channel = AndroidNotificationChannel(
      _defaultChannelId,
      _defaultChannelName,
      description: _defaultChannelDescription,
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  /// Show an in-app rationale dialog explaining why we want notification
  /// permission, then trigger the OS permission prompt if the user accepts.
  /// Called once per install from the splash screen.
  ///
  /// We deliberately show the dialog *regardless* of the current OS auth
  /// state — on Android < 13 (e.g. Redmi Note 5 Pro) the OS auto-reports
  /// `authorized` and would otherwise skip the dialog entirely, leaving
  /// the user with no idea what notifications they're about to receive.
  Future<void> requestPermissionWithRationale(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_permissionAskedKey) == true) return;
    if (!context.mounted) return;

    final allow = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 32),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.primaryColor,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Stay in the loop',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textColor,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Get notified about your orders,\ndelivery updates, and offers.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppColors.secondaryTextColor,
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Allow notifications',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.tertiaryTextColor,
                ),
                child: const Text(
                  'Not now',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Whatever the user picked, mark prompted=true so we don't re-pester.
    await prefs.setBool(_permissionAskedKey, true);

    if (allow != true) {
      debugPrint('[Push] User declined notification rationale.');
      return;
    }

    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint('[Push] OS notification permission: ${settings.authorizationStatus}');
    } catch (e) {
      debugPrint('[Push] requestPermission failed: $e');
    }
  }

  /// Register the current FCM token with the backend so this device can
  /// receive targeted notifications. Idempotent on the server; safe to
  /// call any number of times.
  ///
  /// For logged-in users it registers against the authenticated customer
  /// endpoint. For guests it falls back to the guest endpoint, keyed by the
  /// current cart/session token, so order-placed pushes still reach the
  /// device even without login.
  ///
  /// Pass [force]=true to bypass the in-memory "already registered this
  /// token" cache — useful when called from app-resume or after login,
  /// where we want to confirm the server still has us on file.
  ///
  /// Returns true if the server accepted the registration.
  Future<bool> registerWithBackend({bool force = false}) async {
    // First-install: FCM may take a few seconds to generate a token.
    // Retry up to ~10s before giving up.
    String? token;
    for (var i = 0; i < 5; i++) {
      token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) break;
      debugPrint('[Push] register: waiting for FCM token (attempt ${i + 1})...');
      await Future.delayed(const Duration(seconds: 2));
    }
    if (token == null || token.isEmpty) {
      debugPrint('[Push] register: no FCM token after retries — aborting.');
      return false;
    }

    if (!force && _registeredToken == token) {
      debugPrint('[Push] register: token unchanged from last successful register, skipping.');
      return true;
    }

    final hasAuth = await AuthStorage.instance.hasValidAccessToken() ||
        await AuthStorage.instance.hasRefreshToken();

    if (hasAuth) {
      return _registerAsCustomer(token);
    } else {
      return _registerAsGuest(token);
    }
  }

  Future<bool> _registerAsCustomer(String token) async {
    final info = await DeviceInfoService.instance.snapshot();
    debugPrint('[Push] register: POST /api/v1/customer/devices '
        'token=${_obfuscate(token)} platform=${info.platform} '
        'model=${info.deviceModel} os=${info.osVersion} '
        'appVersion=${info.appVersion}+${info.buildNumber}');
    try {
      final ok = await ApiService().registerDeviceToken(
        token: token,
        extra: info.toJson(),
      );
      if (ok) {
        _registeredToken = token;
        debugPrint('[Push] register: backend accepted token (customer).');
        await subscribeToTopic('promotions');
        return true;
      } else {
        debugPrint('[Push] register: backend rejected token (non-2xx).');
        return false;
      }
    } catch (e) {
      debugPrint('[Push] register: customer registration failed: $e');
      return false;
    }
  }

  Future<bool> _registerAsGuest(String token) async {
    final prefs = await SharedPreferences.getInstance();
    final sessionToken = prefs.getString('x_cart_token');
    if (sessionToken == null || sessionToken.isEmpty) {
      debugPrint('[Push] register: skipped — no auth tokens and no cart session yet.');
      return false;
    }

    final info = await DeviceInfoService.instance.snapshot();
    debugPrint('[Push] register: POST /api/v1/guest/devices '
        'token=${_obfuscate(token)} session=${_obfuscate(sessionToken)}');
    try {
      final ok = await ApiService().registerGuestDeviceToken(
        token: token,
        sessionToken: sessionToken,
        platform: info.platform,
        deviceId: info.deviceId,
        appVersion: info.appVersion,
        deviceModel: info.deviceModel,
      );
      if (ok) {
        _registeredToken = token;
        debugPrint('[Push] register: backend accepted guest token.');
        return true;
      } else {
        debugPrint('[Push] register: backend rejected guest token (non-2xx).');
        return false;
      }
    } catch (e) {
      debugPrint('[Push] register: guest registration failed: $e');
      return false;
    }
  }

  static String _obfuscate(String s) {
    if (s.length <= 12) return s;
    return '${s.substring(0, 8)}…${s.substring(s.length - 4)}';
  }

  /// Drop the device token from both the backend and FCM. Call from the
  /// logout flow BEFORE clearing local credentials — the API endpoint
  /// needs the access token to authorize the delete.
  Future<void> unregisterFromBackend() async {
    final token = _registeredToken ??
        await FirebaseMessaging.instance.getToken().catchError((_) => null);
    if (token != null && token.isNotEmpty) {
      try {
        await ApiService().unregisterDeviceToken(token: token);
      } catch (e) {
        debugPrint('[Push] unregisterDeviceToken failed (continuing): $e');
      }
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (e) {
        debugPrint('[Push] FCM deleteToken failed: $e');
      }
    }
    _registeredToken = null;
  }

  /// Subscribe this device to a broadcast topic. The backend has its own
  /// subscribe endpoint we mirror so admin tooling can drive opt-in too.
  Future<void> subscribeToTopic(String topic) async {
    try {
      await FirebaseMessaging.instance.subscribeToTopic(topic);
      debugPrint('[Push] Subscribed to topic: $topic');
    } catch (e) {
      debugPrint('[Push] subscribeToTopic($topic) failed: $e');
    }
  }

  Future<void> unsubscribeFromTopic(String topic) async {
    try {
      await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
      debugPrint('[Push] Unsubscribed from topic: $topic');
    } catch (e) {
      debugPrint('[Push] unsubscribeFromTopic($topic) failed: $e');
    }
  }

  // ─── Tap navigation ────────────────────────────────────────────────────

  /// Hook for the home screen to consume the message that launched the app
  /// from a tray-tap while terminated. Cleared once read so a subsequent
  /// route rebuild doesn't fire navigation a second time.
  Map<String, dynamic>? consumePendingTap() {
    final pending = _pendingTapPayload;
    _pendingTapPayload = null;
    return pending;
  }

  Map<String, dynamic>? _pendingTapPayload;
  ValueNotifier<Map<String, dynamic>?> tapStream =
      ValueNotifier<Map<String, dynamic>?>(null);

  void _onForegroundMessage(RemoteMessage message) {
    debugPrint('[Push][fg] ${message.messageId} data=${message.data}');

    // Android does NOT show heads-up notifications when the app is in
    // foreground, so we render through the local plugin ourselves. iOS
    // honours setForegroundNotificationPresentationOptions for this.
    final notification = message.notification;
    if (!Platform.isAndroid || notification == null) return;

    _localNotifications.show(
      notification.hashCode,
      notification.title,
      notification.body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _defaultChannelId,
          _defaultChannelName,
          channelDescription: _defaultChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          // playSound on Android 8+ is sourced from the channel config —
          // we set it here too for completeness on older API levels.
          playSound: true,
          enableVibration: true,
        ),
      ),
      payload: _encodePayload(message.data),
    );
  }

  void _onMessageOpened(RemoteMessage message) {
    debugPrint('[Push] Notification tapped: ${message.data}');
    tapStream.value = Map<String, dynamic>.from(message.data);
  }

  // ─── Helpers ───────────────────────────────────────────────────────────

  /// The local-notifications plugin only carries a single string payload,
  /// so we URL-encode the FCM data map to stuff it through and back.
  String _encodePayload(Map<String, dynamic> data) {
    return data.entries
        .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent('${e.value}')}')
        .join('&');
  }

  Map<String, dynamic> _decodePayload(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    return Uri.splitQueryString(raw);
  }
}
