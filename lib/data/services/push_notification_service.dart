import 'dart:io' show Platform;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../api/api_service.dart';
import '../api/auth_storage.dart';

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

  static const String _defaultChannelId = 'default';
  static const String _defaultChannelName = 'General';
  static const String _defaultChannelDescription =
      'Order updates, promotions and account notifications.';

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
    await _requestPermission();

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

    // Recreate the channel idempotently so a config change (sound,
    // importance) ships in the next release without manual user action.
    const channel = AndroidNotificationChannel(
      _defaultChannelId,
      _defaultChannelName,
      description: _defaultChannelDescription,
      importance: Importance.high,
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  Future<void> _requestPermission() async {
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint('[Push] Notification permission: ${settings.authorizationStatus}');
    } catch (e) {
      debugPrint('[Push] requestPermission failed: $e');
    }
  }

  /// Register the current FCM token with the backend so this device can
  /// receive targeted notifications. No-op if the user isn't authenticated
  /// yet — the server endpoint requires `[Authorize]`. Safe to call any
  /// number of times; the server upserts.
  Future<void> registerWithBackend() async {
    final hasAuth = await AuthStorage.instance.hasValidAccessToken() ||
        await AuthStorage.instance.hasRefreshToken();
    if (!hasAuth) {
      debugPrint('[Push] Skipping register — no auth tokens yet.');
      return;
    }

    final token = await FirebaseMessaging.instance.getToken();
    if (token == null || token.isEmpty) {
      debugPrint('[Push] No FCM token available.');
      return;
    }
    if (_registeredToken == token) return;

    final platform = _platformLabel();
    try {
      final ok = await ApiService().registerDeviceToken(
        token: token,
        platform: platform,
      );
      if (ok) {
        _registeredToken = token;
        debugPrint('[Push] Registered FCM token with backend.');
        // Default-subscribe to broadcasts so promotional pushes land
        // without the user having to opt in. They can mute the channel
        // from system settings if they don't want it.
        await subscribeToTopic('promotions');
      }
    } catch (e) {
      debugPrint('[Push] registerWithBackend failed: $e');
    }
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

  String _platformLabel() {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    return 'unknown';
  }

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
