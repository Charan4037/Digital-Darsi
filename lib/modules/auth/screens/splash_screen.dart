import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/services/app_update_checker.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/constants/string_constants.dart';
import '../../../utils/theme/app_colors.dart';
import '../widgets/force_update_screen.dart';
import '../widgets/optional_update_dialog.dart';
import 'login_screen.dart';
import '../../home/screens/home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({Key? key}) : super(key: key);

  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    final prefs = await SharedPreferences.getInstance();
    final isLoggedIn = prefs.getBool('is_logged_in') ?? false;

    // The full 3s brand splash only makes sense on a genuine first launch
    // (no session yet). Once a session exists, landing here is most often
    // just Android having killed the process while the app sat backgrounded
    // and recreating it fresh on reopen — not something the user asked for.
    // A long forced delay there reads as "the app forgot where I was," not
    // as branding, so cut it down to a quick flash instead.
    final splashDelay = isLoggedIn
        ? const Duration(milliseconds: 600)
        : const Duration(seconds: 3);
    await Future.delayed(splashDelay);

    // Ask for notification permission right here on the splash, BEFORE
    // navigating away. Putting it here (rather than in main()) means the
    // user sees the rationale on a real screen with branding, not a
    // disembodied OS dialog. The service short-circuits on subsequent
    // launches so this only ever runs once per install.
    if (mounted) {
      await PushNotificationService.instance
          .requestPermissionWithRationale(context);
    }

    // Admin-configured force/optional update check — see AppUpdateChecker.
    // Fails soft to AppUpdateDecision.none on any error, so a broken/
    // unreachable check can never block the app; only an explicit "force"
    // decision does, and it replaces the whole screen so nothing below
    // this point runs.
    if (!mounted) return;
    final updateDecision = await AppUpdateChecker.check();
    if (!mounted) return;
    if (updateDecision.type == AppUpdateType.force) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => ForceUpdateScreen(
            storeUrl: updateDecision.storeUrl,
            message: updateDecision.message,
          ),
        ),
      );
      return;
    }
    if (updateDecision.type == AppUpdateType.optional) {
      await showOptionalUpdateDialog(
        context,
        storeUrl: updateDecision.storeUrl,
        message: updateDecision.message,
      );
    }

    if (!mounted) return;
    if (isLoggedIn) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const HomeScreen()),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.gradientStart,
              AppColors.gradientMiddle,
              AppColors.gradientEnd,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Image.asset(
                        'assets/images/splash_logo.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    StringConstants.appName,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'YOUR ONE-STOP SHOP',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 40),
                  const CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
