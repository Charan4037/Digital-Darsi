import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/api/api_service.dart';
import '../../../data/services/push_notification_service.dart';
import '../../../utils/constants/string_constants.dart';
import '../../../utils/core/core.dart';
import '../../../utils/theme/app_colors.dart';

/// Result returned when the bottom sheet finishes authentication.
/// [needsProfileCompletion] is true for brand-new accounts or accounts
/// that have no name stored yet.
class LoginBottomSheetResult {
  final bool needsProfileCompletion;
  const LoginBottomSheetResult({required this.needsProfileCompletion});
}

enum _Step { phone, otp }

/// Modal bottom sheet that covers the phone-number entry + OTP verification
/// flow inline — the user never leaves the cart screen. On success it pops
/// itself and returns a [LoginBottomSheetResult] so the caller can decide
/// what to do next (proceed to checkout or go to profile completion).
class LoginBottomSheet extends StatefulWidget {
  const LoginBottomSheet({Key? key}) : super(key: key);

  @override
  State<LoginBottomSheet> createState() => _LoginBottomSheetState();
}

class _LoginBottomSheetState extends State<LoginBottomSheet> {
  _Step _step = _Step.phone;

  final _phoneFormKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _phoneFocusNode = FocusNode();
  final _pinFocusNode = FocusNode();

  bool _isLoading = false;
  String _verificationId = '';
  int? _resendToken;
  int _secondsRemaining = 59;
  bool _canResend = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phoneController.dispose();
    _pinController.dispose();
    _phoneFocusNode.dispose();
    _pinFocusNode.dispose();
    super.dispose();
  }

  // ── Timer ────────────────────────────────────────────────────────────

  void _startTimer() {
    _timer?.cancel();
    setState(() {
      _secondsRemaining = 59;
      _canResend = false;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      setState(() {
        if (_secondsRemaining > 0) {
          _secondsRemaining--;
        } else {
          _canResend = true;
          t.cancel();
        }
      });
    });
  }

  String _fmtTime(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  // ── Firebase flow ────────────────────────────────────────────────────

  Future<void> _sendOTP() async {
    if (!_phoneFormKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    final number = _phoneController.text.trim();

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: '+91$number',
        forceResendingToken: _resendToken,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async {
          // Android instant verification — sign in without showing OTP step.
          await _signInWithCredential(credential);
        },
        verificationFailed: (e) {
          if (!mounted) return;
          setState(() => _isLoading = false);
          CoreUtils.showSnackBar(context, 'Failed to send OTP. Please try again.', backgroundColor: AppColors.errorColor);
        },
        codeSent: (verificationId, resendToken) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _verificationId = verificationId;
            _resendToken = resendToken;
            _step = _Step.otp;
          });
          _startTimer();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _pinFocusNode.requestFocus();
          });
          CoreUtils.showSnackBar(context, StringConstants.otpSent, backgroundColor: AppColors.successColor);
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      CoreUtils.showErrorToast();
    }
  }

  Future<void> _resendOTP() async {
    if (!_canResend) return;
    setState(() => _isLoading = true);
    final number = _phoneController.text.trim();

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: '+91$number',
        forceResendingToken: _resendToken,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (c) async => _signInWithCredential(c),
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
          });
          _pinController.clear();
          _startTimer();
          CoreUtils.showSnackBar(context, StringConstants.otpSent, backgroundColor: AppColors.successColor);
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      CoreUtils.showErrorToast();
    }
  }

  Future<void> _verifyOTP() async {
    final code = _pinController.text.trim();
    if (code.length != 6) {
      CoreUtils.showSnackBar(context, 'Please enter the 6-digit OTP.', backgroundColor: AppColors.errorColor);
      return;
    }
    if (_verificationId.isEmpty) {
      CoreUtils.showSnackBar(context, 'Session expired. Please request a new OTP.', backgroundColor: AppColors.errorColor);
      return;
    }
    final credential = PhoneAuthProvider.credential(
      verificationId: _verificationId,
      smsCode: code,
    );
    await _signInWithCredential(credential);
  }

  Future<void> _signInWithCredential(PhoneAuthCredential credential) async {
    setState(() => _isLoading = true);
    try {
      final userCred =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await userCred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        throw FirebaseAuthException(
          code: 'no-id-token',
          message: 'Firebase did not return an ID token.',
        );
      }

      final result = await ApiService().auth.firebaseLogin(idToken: idToken);
      if (!result.success) throw Exception(result.message);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('is_logged_in', true);
      await prefs.setBool('is_guest', false);
      await prefs.setString('mobile_number', _phoneController.text.trim());
      if (result.name != null && result.name!.isNotEmpty) {
        await prefs.setString('user_name', result.name!);
      }

      final pushOk =
          await PushNotificationService.instance.registerWithBackend(force: true);
      debugPrint('[LoginBottomSheet] FCM register: $pushOk');

      if (!mounted) return;

      final needsProfile = result.isNewUser;

      Navigator.of(context)
          .pop(LoginBottomSheetResult(needsProfileCompletion: needsProfile));
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (e.code == 'invalid-verification-code') {
        CoreUtils.showSnackBar(context, StringConstants.invalidOTP, backgroundColor: AppColors.errorColor);
      } else {
        CoreUtils.showErrorToast();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      CoreUtils.showErrorToast();
    }
  }

  // ── Build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.backgroundColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 12, 24, 24 + bottomInset + bottomPadding),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0.05, 0), end: Offset.zero)
                .animate(animation),
            child: child,
          ),
        ),
        child: _step == _Step.phone ? _buildPhoneStep() : _buildOtpStep(),
      ),
    );
  }

  Widget _buildPhoneStep() {
    return SingleChildScrollView(
      key: const ValueKey('phone'),
      child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Handle(),
        const SizedBox(height: 20),
        const Text(
          'Sign in to continue',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.textColor,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          "We'll send a one-time code to verify your number.",
          style: TextStyle(fontSize: 13.5, color: AppColors.secondaryTextColor, height: 1.4),
        ),
        const SizedBox(height: 24),
        Form(
          key: _phoneFormKey,
          child: TextFormField(
            controller: _phoneController,
            focusNode: _phoneFocusNode,
            autofocus: true,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            enabled: !_isLoading,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppColors.textColor,
              letterSpacing: 0.5,
            ),
            decoration: InputDecoration(
              hintText: 'Mobile number',
              counterText: '',
              hintStyle: const TextStyle(
                color: AppColors.tertiaryTextColor,
                fontWeight: FontWeight.w500,
              ),
              prefixIcon: const Padding(
                padding: EdgeInsets.only(left: 16, right: 10),
                child: Text(
                  '+91',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textColor,
                  ),
                ),
              ),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 0, minHeight: 0),
              filled: true,
              fillColor: AppColors.surfaceColor,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.borderColor),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    const BorderSide(color: AppColors.accentColor, width: 1.5),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.errorColor),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    const BorderSide(color: AppColors.errorColor, width: 1.5),
              ),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Enter your mobile number';
              if (v.length != 10) return 'Enter a valid 10-digit number';
              return null;
            },
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onFieldSubmitted: (_) {
              if (!_isLoading) _sendOTP();
            },
          ),
        ),
        const SizedBox(height: 20),
        _PrimaryButton(
          label: StringConstants.sendOTP,
          loading: _isLoading,
          onTap: _sendOTP,
        ),
        const SizedBox(height: 4),
      ],
      ),
    );
  }

  Widget _buildOtpStep() {
    final defaultPin = PinTheme(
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

    return SingleChildScrollView(
      key: const ValueKey('otp'),
      child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Handle(),
        const SizedBox(height: 20),
        Row(
          children: [
            GestureDetector(
              onTap: _isLoading
                  ? null
                  : () => setState(() {
                        _step = _Step.phone;
                        _pinController.clear();
                        _timer?.cancel();
                      }),
              child: const Icon(Icons.arrow_back_rounded,
                  color: AppColors.textColor, size: 22),
            ),
            const SizedBox(width: 12),
            const Text(
              'Enter OTP',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.textColor,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Code sent to +91 ${_phoneController.text.trim()}',
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.secondaryTextColor,
          ),
        ),
        const SizedBox(height: 28),
        Center(
          child: FittedBox(
            child: Pinput(
              controller: _pinController,
              focusNode: _pinFocusNode,
              length: 6,
              autofocus: true,
              defaultPinTheme: defaultPin,
              focusedPinTheme: defaultPin.copyDecorationWith(
                border: Border.all(color: AppColors.primaryColor),
                borderRadius: BorderRadius.circular(12),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onCompleted: (_) => _verifyOTP(),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: _canResend
              ? TextButton(
                  onPressed: _isLoading ? null : _resendOTP,
                  child: const Text(
                    StringConstants.resendOTP,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryColor,
                    ),
                  ),
                )
              : Text(
                  'Resend code in ${_fmtTime(_secondsRemaining)}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.secondaryTextColor,
                  ),
                ),
        ),
        const SizedBox(height: 20),
        _PrimaryButton(
          label: StringConstants.verifyOTP,
          loading: _isLoading,
          onTap: _verifyOTP,
        ),
        const SizedBox(height: 4),
      ],
      ),
    );
  }
}

// ── Shared widgets ───────────────────────────────────────────────────────────

class _Handle extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.borderColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      );
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback onTap;

  const _PrimaryButton({
    Key? key,
    required this.label,
    required this.loading,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: loading ? 0.55 : 1.0,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [AppColors.gradientMiddle, AppColors.gradientEnd],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.accentColor.withValues(alpha: 0.32),
              blurRadius: 18,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: loading ? null : onTap,
            borderRadius: BorderRadius.circular(14),
            child: Center(
              child: loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
