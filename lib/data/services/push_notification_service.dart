import 'dart:io' show Platform;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:open_file/open_file.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/admin_api_service.dart';
import '../api/api_service.dart';
import '../api/auth_storage.dart';
import 'device_info_service.dart';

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

  // Separate low-noise channel for local file downloads (invoices, etc.) so
  // users can mute/tune it independently of order-update pushes.
  static const String _downloadsChannelId = 'digital_darsi_downloads_v1';
  static const String _downloadsChannelName = 'Downloads';
  static const String _downloadsChannelDescription =
      'Notifies when a file (e.g. an invoice) finishes downloading.';

  // Payload marker distinguishing a "tap opens a local file" notification
  // from a normal FCM-routed notification — see onDidReceiveNotificationResponse.
  static const String _openFilePayloadType = 'open_file';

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
    const androidInit = AndroidInitializationSettings('@drawable/ic_notification');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _localNotifications.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: (response) {
        debugPrint('[Push] Local notification tapped: ${response.payload}');
        final data = _decodePayload(response.payload);
        if (data['type'] == _openFilePayloadType) {
          final path = data['path'] as String?;
          if (path != null && path.isNotEmpty) {
            _openDownloadedFile(path);
          }
          return;
        }
        // Mirror the FCM tap path so any router/navigation logic only has
        // to live in one place.
        _onMessageOpened(RemoteMessage(data: data));
      },
    );

    // Recreate the channels idempotently. Sound + vibration set EXPLICITLY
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
    const downloadsChannel = AndroidNotificationChannel(
      _downloadsChannelId,
      _downloadsChannelName,
      description: _downloadsChannelDescription,
      importance: Importance.defaultImportance,
      playSound: true,
      enableVibration: true,
    );
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(channel);
    await androidPlugin?.createNotificationChannel(downloadsChannel);
  }

  /// Show a "download complete" notification that opens [filePath] with the
  /// device's default viewer when tapped — mirrors the OS-level Download
  /// Manager notification users expect from a browser download.
  Future<void> showFileDownloadedNotification({
    required String title,
    required String body,
    required String filePath,
  }) async {
    await _localNotifications.show(
      filePath.hashCode,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _downloadsChannelId,
          _downloadsChannelName,
          channelDescription: _downloadsChannelDescription,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          icon: '@drawable/ic_notification',
          playSound: true,
          enableVibration: true,
        ),
      ),
      payload: _encodePayload({'type': _openFilePayloadType, 'path': filePath}),
    );
  }

  /// Opens a file previously saved by [showFileDownloadedNotification] when
  /// its notification is tapped. `OpenFile.open` silently does nothing
  /// useful when the device has no app registered for the file's type —
  /// a PDF invoice always has a viewer, but an exported .xlsx may not on a
  /// phone with no Sheets/Excel installed — so falls back to the share
  /// sheet (always available) instead of leaving the tap looking like it
  /// did nothing.
  Future<void> _openDownloadedFile(String path) async {
    final result = await OpenFile.open(path);
    debugPrint('[Push] OpenFile result: ${result.type} ${result.message}');
    if (result.type == ResultType.done) return;

    Fluttertoast.showToast(
      msg: 'No app found to open this file — sharing it instead.',
      toastLength: Toast.LENGTH_LONG,
    );
    try {
      await Share.shareXFiles([XFile(path)]);
    } catch (e) {
      debugPrint('[Push] Share fallback failed: $e');
    }
  }

  /// Request OS notification permission once per install.
  /// Called from the splash screen — the OS dialog is the only prompt shown.
  Future<void> requestPermissionWithRationale(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_permissionAskedKey) == true) return;
    await prefs.setBool(_permissionAskedKey, true);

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
        await _registerAsAdminIfApplicable(token, info.toJson());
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

  /// Also register this device against `admin_device_tokens` when the
  /// logged-in customer is staff, so order-placed alerts reach them too —
  /// see NotificationService.SendToAdminsAsync on the backend. Silent on
  /// failure/non-admin, same as the rest of this best-effort push pipeline.
  ///
  /// Called every time `_registerAsCustomer` succeeds, which happens often
  /// (login, app resume, token refresh, cart/checkout activity) — so even a
  /// customer promoted to admin mid-session picks this up on the next of
  /// those triggers without needing to reinstall or re-login. `profile_screen`
  /// also forces an immediate `registerWithBackend` right after it learns
  /// `isAdmin` for the first time, to close the gap before that.
  Future<void> _registerAsAdminIfApplicable(String token, Map<String, dynamic> deviceInfo) async {
    final isAdmin = await AuthStorage.instance.getIsAdmin();
    if (!isAdmin) return;
    try {
      final ok = await AdminApiService().registerDeviceToken(token: token, extra: deviceInfo);
      debugPrint(ok
          ? '[Push] register: backend accepted token (admin).'
          : '[Push] register: backend rejected token (admin, non-2xx).');
    } catch (e) {
      debugPrint('[Push] register: admin registration failed: $e');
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
      if (await AuthStorage.instance.getIsAdmin()) {
        try {
          await AdminApiService().unregisterDeviceToken(token: token);
        } catch (e) {
          debugPrint('[Push] admin unregisterDeviceToken failed (continuing): $e');
        }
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
          icon: '@drawable/ic_notification',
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
