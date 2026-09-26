import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'data/api/api_service.dart';
import 'data/home_refresh_signal.dart';
import 'data/services/deep_link_service.dart';
import 'data/services/policy_config_service.dart';
import 'data/services/push_notification_service.dart';
import 'modules/auth/screens/splash_screen.dart';
import 'modules/cart/bloc/cart_bloc.dart';
import 'modules/cart/bloc/cart_event.dart';
import 'modules/wishlist/bloc/wishlist_bloc.dart';
import 'modules/wishlist/bloc/wishlist_event.dart';
import 'utils/constants/api_config.dart';
import 'utils/core/connectivity_gate.dart';
import 'utils/locale/locale_service.dart';
import 'utils/navigation/app_navigator_key.dart';
import 'utils/theme/app_colors.dart';

/// Observed by HomeScreen to detect when a root-navigator route (cart /
/// checkout) is dismissed so the home tab can scroll back to the top.
final RouteObserver<ModalRoute<void>> appRouteObserver =
    RouteObserver<ModalRoute<void>>();

// Auto-injected by the Flutter tool whenever a build passes --flavor (e.g.
// `flutter build apk --flavor prod`) — no dart-define needed for this one.
const String _flutterFlavor =
    String.fromEnvironment('FLUTTER_APP_FLAVOR', defaultValue: '');

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Guards the exact footgun already hit once in this project: --flavor
  // (which picks the Firebase project) and --dart-define=APP_ENV (which
  // picks the API base URL, see ApiConfig) are two independent switches.
  // Forgetting the second one ships a prod-branded, prod-Firebase build
  // that silently talks to a private LAN dev server — every user sees a
  // broken/empty app with no error anywhere. This can't be an assert()
  // (stripped from release builds, exactly where this bug bites) — it's a
  // real check that replaces the whole app with a visible error instead of
  // shipping broken.
  if (_flutterFlavor.isNotEmpty &&
      _flutterFlavor.toLowerCase() != ApiConfig.environmentName) {
    runApp(_BuildConfigMismatchApp(
      flavor: _flutterFlavor,
      appEnv: ApiConfig.environmentName,
    ));
    return;
  }
  // Load the saved language BEFORE any API calls can fire so the first
  // request already carries the correct Accept-Language header.
  await LocaleService.init();
  await DeepLinkService.instance.init();
  // Hydrate cached policy URLs synchronously, then fire-and-forget a refresh
  // so a backend change propagates without blocking startup.
  PolicyConfigService.instance.load().then(
        (_) => PolicyConfigService.instance.refresh(),
      );
  // Firebase init. On Android, calling initializeApp() with no arguments
  // makes Firebase auto-resolve config from the google-services.json
  // bundled by the active build flavor (src/dev/ vs src/prod/) — no need
  // for per-flavor DefaultFirebaseOptions classes. iOS/web/desktop will
  // need flutterfire-generated options when those platforms come online;
  // the catch keeps startup graceful until then.
  try {
    await Firebase.initializeApp();
    // Wire FCM right after Firebase init. Safe to call before the user logs in
    // — if no auth tokens exist it falls through to the guest path, which
    // re-registers using the cached cart/session token (if any).
    // Timeout guards against getInitialMessage()/getToken() hanging forever
    // on iOS (particularly simulators, which never complete APNs
    // registration) — a hang here is not an exception, so without this the
    // surrounding try/catch never fires and runApp() below never runs,
    // leaving the whole app stuck on a blank launch screen.
    await PushNotificationService.instance.initialize().timeout(
      const Duration(seconds: 5),
      onTimeout: () =>
          debugPrint('[Firebase] Push notification init timed out, continuing without it.'),
    );
    // Best-effort: if tokens are already cached from a previous session,
    // re-register so today's FCM token reaches the server even when the user
    // never re-logs in. For guests, the cart token drives this.
    PushNotificationService.instance.registerWithBackend();
  } catch (e) {
    debugPrint('[Firebase] Initialization skipped: $e');
  }
  runApp(const DigitalDarsiApp());
}

/// Shown instead of the real app when `--flavor` and `--dart-define=APP_ENV`
/// disagree (see the guard in `main()`) — a loud, unmissable build error
/// rather than a build that installs fine and then silently can't reach any
/// API. Deliberately not using the app's own theme/strings, since those
/// aren't guaranteed to make sense in a misconfigured build.
class _BuildConfigMismatchApp extends StatelessWidget {
  final String flavor;
  final String appEnv;
  const _BuildConfigMismatchApp({required this.flavor, required this.appEnv});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                'Build configuration error\n\n'
                'Gradle flavor: "$flavor"\n'
                'APP_ENV dart-define: "$appEnv"\n\n'
                'These must match. Rebuild with, e.g.:\n'
                'flutter build apk --release --flavor prod --dart-define=APP_ENV=prod',
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontSize: 15,
                  fontFamily: 'monospace',
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DigitalDarsiApp extends StatefulWidget {
  const DigitalDarsiApp({Key? key}) : super(key: key);

  @override
  State<DigitalDarsiApp> createState() => _DigitalDarsiAppState();
}

class _DigitalDarsiAppState extends State<DigitalDarsiApp>
    with WidgetsBindingObserver {
  // Hoisted out of build()'s MultiBlocProvider so the resume handler below
  // can dispatch straight to them without a BuildContext lookup.
  late final CartBloc _cartBloc;
  late final WishlistBloc _wishlistBloc;

  // How long the app has to sit backgrounded before we treat cached data as
  // possibly stale/stuck. Below this we skip the refresh entirely — a quick
  // switch to check a notification shouldn't cause a refetch flicker.
  static const _staleBackgroundThreshold = Duration(seconds: 20);
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cartBloc = CartBloc()..add(const CartLoadRequested());
    _wishlistBloc = WishlistBloc()..add(const WishlistLoadRequested());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cartBloc.close();
    _wishlistBloc.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;

    // When the app comes back to the foreground, re-confirm the FCM token
    // is on file with the server. This is the safety net for the case
    // where FCM rotated the token in the background (or a previous boot
    // failed to register and left the user without push). force=true
    // bypasses the "already registered this token" cache so the network
    // round-trip actually happens.
    PushNotificationService.instance.registerWithBackend(force: true);

    final pausedAt = _pausedAt;
    _pausedAt = null;
    if (pausedAt == null ||
        DateTime.now().difference(pausedAt) < _staleBackgroundThreshold) {
      return;
    }

    // The app sat backgrounded long enough that the OS likely tore down
    // idle keep-alive sockets and/or reclaimed in-flight state. Reusing a
    // dead socket previously made the first post-resume request (in
    // particular the silent token-refresh call, which had no timeout at
    // all) hang indefinitely, which is what left the whole app stuck on
    // its loading state after being backgrounded for a while. Reset the
    // HTTP clients so the next request opens a fresh connection, and
    // proactively refetch the screens that only ever fetched once in
    // initState and had no reason to try again.
    ApiService().resetHttpClients();
    ApiService().invalidateMainCategories();
    HomeRefreshSignal.markDirty();
    _cartBloc.add(const CartLoadRequested());
    _wishlistBloc.add(const WishlistLoadRequested());
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _cartBloc),
        BlocProvider.value(value: _wishlistBloc),
      ],
      child: _buildApp(context),
    );
  }


  Widget _buildApp(BuildContext context) {
    return MaterialApp(
      title: 'DarsiOnlineStore',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: AppColors.primaryColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primaryColor,
          primary: AppColors.primaryColor,
          secondary: AppColors.secondaryColor,
          surface: AppColors.surfaceColor,
          surfaceContainerHighest: AppColors.surfaceMuted,
        ),
        scaffoldBackgroundColor: Colors.white,
        splashFactory: InkRipple.splashFactory,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryColor,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
            elevation: 0,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.surfaceColor,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: AppColors.primaryColor, width: 1.4),
          ),
          labelStyle: const TextStyle(color: AppColors.secondaryTextColor),
          hintStyle: const TextStyle(
            color: AppColors.tertiaryTextColor,
            fontSize: 14,
          ),
        ),
        textTheme: const TextTheme(
          headlineLarge: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: AppColors.textColor,
            letterSpacing: -0.5,
          ),
          headlineMedium: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppColors.textColor,
            letterSpacing: -0.3,
          ),
          titleLarge: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textColor,
          ),
          titleMedium: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.textColor,
          ),
          bodyLarge: TextStyle(
            fontSize: 15,
            color: AppColors.textColor,
            height: 1.4,
          ),
          bodyMedium: TextStyle(
            fontSize: 13.5,
            color: AppColors.textColor,
            height: 1.4,
          ),
          labelLarge: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textColor,
          ),
        ),
      ),
      navigatorObservers: [appRouteObserver],
      // Applies the no-internet overlay above every route in the app,
      // including whatever's pushed on top later, without any individual
      // screen needing to know about connectivity.
      builder: (context, child) => ConnectivityGate(child: child!),
      navigatorKey: appNavigatorKey,
      home: const SplashScreen(),
    );
  }
}
