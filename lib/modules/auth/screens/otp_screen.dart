import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/constants/string_constants.dart';
import '../../../utils/core/core.dart';
import '../../../utils/theme/app_colors.dart';
import '../../checkout/screens/checkout_screen.dart';
import '../../home/screens/home_screen.dart';
import 'area_selection_screen.dart';
import 'profile_completion_screen.dart';

/// OTP verification screen.
///
/// Two entry modes:
///  1. **Manual**: [verificationId] is non-empty. The user types the code,
///     we build a [PhoneAuthCredential] and sign in.
///  2. **Auto-retrieve**: [autoCredential] is non-null. Android Play
///     Services already grabbed the SMS — we sign in immediately on
///     `initState` and skip the manual UI.
///
/// In both modes, after a successful Firebase sign-in we forward the
/// resulting Firebase ID token to our backend, which verifies it and
/// returns our JWT access+refresh pair. The backend JWT is what every
/// other API call uses — Firebase is purely the OTP delivery channel.
class OTPScreen extends StatefulWidget {
  final String mobileNumber;
  final String verificationId;
  final int? resendToken;
  final PhoneAuthCredential? autoCredential;
  final bool fromCart;

  const OTPScreen({
    Key? key,
    required this.mobileNumber,
    required this.verificationId,
    this.resendToken,
    this.autoCredential,
    this.fromCart = false,
  }) : super(key: key);

  @override
  _OTPScreenState createState() => _OTPScreenState();
}

class _OTPScreenState extends State<OTPScreen> {
  final TextEditingController _pinController = TextEditingController();
  final FocusNode _pinFocusNode = FocusNode();
  Timer? _timer;
  int _secondsRemaining = 59;
  bool _canResend = false;
  bool _isLoading = false;

  // Mutable copies — they get replaced when the user taps Resend so the
  // newly issued verificationId/resendToken is what we use on submit.
  late String _verificationId;
  int? _resendToken;

  @override
  void initState() {
    super.initState();
    _verificationId = widget.verificationId;
    _resendToken = widget.resendToken;
    _startTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // If Android Play Services auto-resolved the SMS, we already have
      // a credential — skip the keyboard dance and finish login.
      if (widget.autoCredential != null) {
        _signInWithCredential(widget.autoCredential!);
      } else {
        _pinFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pinController.dispose();
    _pinFocusNode.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() {
      _secondsRemaining = 59;
      _canResend = false;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_secondsRemaining > 0) {
          _secondsRemaining--;
        } else {
          _canResend = true;
          timer.cancel();
        }
      });
    });
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final remaining = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remaining.toString().padLeft(2, '0')}';
  }

  Future<void> _verifyOTP() async {
    final code = _pinController.text.trim();
    if (code.length != 6) {
      // Firebase issues 6-digit OTPs. The previous mocked screen used 5,
      // which would always fail against a real verification.
      CoreUtils.showSnackBar(context, 'Please enter the 6-digit OTP.', backgroundColor: AppColors.errorColor);
      return;
    }
    if (_verificationId.isEmpty) {
      CoreUtils.showSnackBar(
        context,
        'Verification session expired. Please request a new OTP.',
        backgroundColor: AppColors.errorColor,
      );
      return;
    }

    final credential = PhoneAuthProvider.credential(
      verificationId: _verificationId,
      smsCode: code,
    );
    await _signInWithCredential(credential);
  }

  /// Common tail of both manual + auto-retrieved paths: sign in with
  /// Firebase, fetch the ID token, hand it to our backend, store the
  /// returned JWT pair, then go to Home.
  Future<void> _signInWithCredential(PhoneAuthCredential credential) async {
    setState(() => _isLoading = true);
    try {
      final firebaseAuth = FirebaseAuth.instance;
      final userCred = await firebaseAuth.signInWithCredential(credential);
      final idToken = await userCred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        throw FirebaseAuthException(
          code: 'no-id-token',
          message: 'Firebase did not return an ID token.',
        );
      }

      final auth = ApiService().auth;
      final result = await auth.firebaseLogin(idToken: idToken);
      if (!result.success) {
        throw Exception(result.message);
      }

      // Mark the legacy "is logged in" flag the rest of the app reads,
      // and stash the phone number so the profile screen can show it.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('is_logged_in', true);
      await prefs.setBool('is_guest', false);
      await prefs.setString('mobile_number', widget.mobileNumber);

      // Now that the JWT is stored, register the FCM token so order-placed
      // and promotional pushes can target this device.
      final pushOk = await PushNotificationService.instance.registerWithBackend(force: true);
      debugPrint('[OTP] FCM register result: $pushOk');

      if (!mounted) return;
      CoreUtils.showSnackBar(context, StringConstants.otpVerified, backgroundColor: AppColors.successColor);

      // New user (or existing user with no name on file) → profile completion.
      final needsProfile = result.isNewUser ||
          (result.name == null || result.name!.trim().isEmpty);

      void proceed(BuildContext ctx) {
        if (needsProfile) {
          Navigator.of(ctx, rootNavigator: true).pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => ProfileCompletionScreen(fromCart: widget.fromCart),
            ),
            (route) => false,
          );
          return;
        }

        // Existing user with a complete profile.
        if (widget.fromCart) {
          Navigator.of(ctx, rootNavigator: true).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const CheckoutScreen()),
            (route) => false,
          );
        } else {
          Navigator.of(ctx, rootNavigator: true).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const HomeScreen()),
            (route) => false,
          );
        }
      }

      // Delivery-area picker now shows here, right after a successful sign-
      // in, rather than before Login on Splash — a brand-new user sees the
      // familiar phone-number screen immediately. AreaSelectionScreen syncs
      // the picked area onto this now-known customer account itself.
      //
      // Always resolves fresh against the backend gate here — NOT the
      // device's locally cached area. The device cache can hold an area
      // left over from a previous customer/guest session on the same
      // device (very much the normal case when testing multiple phone
      // numbers on one install), which says nothing about whether THIS
      // just-authenticated customer has their own area on file. Only the
      // gate, now that firebaseLogin's token is stored and the backend can
      // resolve the real customer_id, can tell apart a known existing
      // customer (own area wins, "show to existing users") from a
      // brand-new signup ("show to new users", admin's default).
      final gate = await ApiService().getAreaGate();
      final hasArea = !gate.shouldShow;
      if (hasArea && gate.areaId != null) {
        await ApiService().setSelectedAreaId(gate.areaId!);
      }
      if (!hasArea) {
        if (!mounted) return;
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => AreaSelectionScreen(onDone: proceed)),
          (route) => false,
        );
        return;
      }

      // The gate resolved an area (the customer's own, or silently applied
      // the admin's default) without showing the picker — just make sure
      // the backend record for this now-known customer matches it.
      // Best-effort: local storage already drives every catalog call, so a
      // sync failure here shouldn't block login.
      try {
        final areaId = await ApiService().getSelectedAreaId();
        final customerId = await AuthStorage.instance.getCustomerId();
        if (areaId != null && customerId != null) {
          try {
            await ApiService().updateCustomerArea(customerId, areaId);
          } catch (_) {
            // One retry absorbs a transient blip (e.g. dev server restart)
            // before giving up — same reasoning as AreaSelectionScreen's
            // own sync, just without a user-facing warning here since this
            // is a background reconciliation, not something the user just
            // explicitly picked.
            await Future.delayed(const Duration(milliseconds: 600));
            await ApiService().updateCustomerArea(customerId, areaId);
          }
        }
      } catch (e) {
        debugPrint('[OTP] Area sync failed (non-fatal): $e');
      }

      if (!mounted) return;
      proceed(context);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      debugPrint('[OTP] FirebaseAuthException: code=${e.code} message=${e.message}');
      if (e.code == 'invalid-verification-code') {
        CoreUtils.showSnackBar(context, StringConstants.invalidOTP, backgroundColor: AppColors.errorColor);
      } else {
        CoreUtils.showSnackBar(context, e.message ?? 'Firebase error: ${e.code}', backgroundColor: AppColors.errorColor);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      debugPrint('[OTP] Login error: $e');
      CoreUtils.showSnackBar(context, e.toString(), backgroundColor: AppColors.errorColor);
    }
  }

  Future<void> _resendOTP() async {
    if (!_canResend) return;
    setState(() => _isLoading = true);

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: '+91${widget.mobileNumber}',
        forceResendingToken: _resendToken,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async {
          await _signInWithCredential(credential);
        },
        verificationFailed: (e) {
          if (!mounted) return;
          setState(() => _isLoading = false);
          CoreUtils.showErrorToast();
        },
        codeSent: (verificationId, resendToken) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _verificationId = verificationId;
            _resendToken = resendToken;
            _pinController.clear();
          });
          _startTimer();
          CoreUtils.showSnackBar(context, StringConstants.otpSent, backgroundColor: AppColors.successColor);
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      CoreUtils.showErrorToast();
    }
  }

  @override
  Widget build(BuildContext context) {
    final defaultPinTheme = PinTheme(
      width: 48,
      height: 56,
      textStyle: const TextStyle(
        fontSize: 22,
        color: AppColors.textColor,
        fontWeight: FontWeight.w600,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        border: Border.all(color: AppColors.borderColor),
        borderRadius: BorderRadius.circular(12),
      ),
    );

    final focusedPinTheme = defaultPinTheme.copyDecorationWith(
      border: Border.all(color: AppColors.primaryColor),
      borderRadius: BorderRadius.circular(12),
    );

    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bottomInset = MediaQuery.of(context).viewInsets.bottom +
                MediaQuery.of(context).padding.bottom;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  // Must also subtract bottomInset (mirrored in the
                  // SingleChildScrollView's own bottom padding above) — the
                  // Spacer() below fills exactly this minHeight, so leaving
                  // it out forces the button flush against the physical
                  // screen edge, ignoring the safe-area/keyboard gap that
                  // padding reserves after it (it just scrolls off-screen
                  // at the default scroll offset instead of being visible).
                  minHeight: constraints.maxHeight - 48 - bottomInset,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      const Text(
                        StringConstants.enterOTP,
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'We have sent a verification code to\n+91 ${widget.mobileNumber}',
                        style: const TextStyle(
                          fontSize: 16,
                          color: AppColors.secondaryTextColor,
                        ),
                      ),
                      const SizedBox(height: 48),
                      Center(
                        child: FittedBox(
                          child: Pinput(
                            controller: _pinController,
                            focusNode: _pinFocusNode,
                            length: 6,
                            autofocus: true,
                            defaultPinTheme: defaultPinTheme,
                            focusedPinTheme: focusedPinTheme,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            onCompleted: (_) => _verifyOTP(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      Center(
                        child: Column(
                          children: [
                            Text(
                              _canResend
                                  ? 'Didn\'t receive the code?'
                                  : 'Resend code in',
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.secondaryTextColor,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (!_canResend)
                              Text(
                                _formatTime(_secondsRemaining),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primaryColor,
                                ),
                              )
                            else
                              TextButton(
                                onPressed: _isLoading ? null : _resendOTP,
                                child: _isLoading
                                    ? const SizedBox(
                                        height: 16,
                                        width: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                  AppColors.primaryColor),
                                        ),
                                      )
                                    : const Text(
                                        StringConstants.resendOTP,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primaryColor,
                                        ),
                                      ),
                              ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _verifyOTP,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryColor,
                            foregroundColor: AppColors.buttonTextColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 2,
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white),
                                  ),
                                )
                              : const Text(
                                  StringConstants.verifyOTP,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
