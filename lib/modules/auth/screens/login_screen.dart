import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/api/api_service.dart';
import '../../../data/services/policy_config_service.dart';
import '../../../utils/constants/string_constants.dart';
import '../../../utils/core/core.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart';
import '../../legal/screens/policy_webview_screen.dart';
import 'area_selection_screen.dart';
import 'otp_screen.dart';

class LoginScreen extends StatefulWidget {
  final bool fromCart;

  const LoginScreen({Key? key, this.fromCart = false}) : super(key: key);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _mobileController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TapGestureRecognizer _termsRecognizer = TapGestureRecognizer();
  final TapGestureRecognizer _privacyRecognizer = TapGestureRecognizer();
  bool _isLoading = false;
  bool _isGuestLoading = false;

  @override
  void initState() {
    super.initState();
    _termsRecognizer.onTap = () {
      final link = PolicyConfigService.instance.terms;
      _openPolicy(title: link.title, url: link.url);
    };
    _privacyRecognizer.onTap = () {
      final link = PolicyConfigService.instance.privacy;
      _openPolicy(title: link.title, url: link.url);
    };
  }

  @override
  void dispose() {
    _mobileController.dispose();
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  void _openPolicy({required String title, required String url}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PolicyWebViewScreen(title: title, url: url),
      ),
    );
  }

  String? _validateMobile(String? value) {
    if (value == null || value.isEmpty) return 'Enter your mobile number';
    if (value.length != 10) return 'Enter a valid 10-digit number';
    return null;
  }

  Future<void> _sendOTP() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final number = _mobileController.text.trim();
    final fullPhone = '+91$number';

    try {
      // Phone Auth on Android can resolve in three ways:
      //   1. instant — Play Services auto-retrieves the SMS, fires
      //      verificationCompleted before the user even sees the OTP screen.
      //   2. manual — user types the code on the next screen.
      //   3. failure — Firebase returns a FirebaseAuthException.
      //
      // We only push the OTP screen from `codeSent`, so the manual path is
      // the one the user actually sees. The instant path is handled inline:
      // we exchange the credential for an ID token immediately and finish
      // login here without showing the OTP screen at all.
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: fullPhone,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          // Auto-retrieval succeeded. Sign in directly, then run the same
          // backend handoff the OTP screen would.
          if (!mounted) return;
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => OTPScreen(
                mobileNumber: number,
                verificationId: '',
                autoCredential: credential,
                fromCart: widget.fromCart,
              ),
            ),
          );
        },
        verificationFailed: (FirebaseAuthException e) {
          if (!mounted) return;
          setState(() => _isLoading = false);
          debugPrint('[Login] FirebaseAuthException: code=${e.code} message=${e.message}');
          CoreUtils.showSnackBar(context, e.message ?? 'Firebase error: ${e.code}', backgroundColor: AppColors.errorColor);
        },
        codeSent: (String verificationId, int? resendToken) {
          if (!mounted) return;
          setState(() => _isLoading = false);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OTPScreen(
                mobileNumber: number,
                verificationId: verificationId,
                resendToken: resendToken,
                fromCart: widget.fromCart,
              ),
            ),
          );
          CoreUtils.showSnackBar(context, StringConstants.otpSent);
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      debugPrint('[Login] verifyPhoneNumber error: $e');
      CoreUtils.showErrorToast();
    }
  }

  Future<void> _continueAsGuest() async {
    setState(() => _isGuestLoading = true);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_logged_in', true);
    await prefs.setBool('is_guest', true);
    await prefs.setString('user_name', 'Guest User');

    // Delivery-area picker shows right after this guest action — see the
    // matching OtpScreen._signInWithCredential gate for the phone-login
    // path. Local cache is checked first as a fast path (no network round
    // trip when a device already has an area); only when it's empty does
    // the admin's configured policy (ApiService.getAreaGate) decide whether
    // to actually show the picker or silently apply a default instead.
    final api = ApiService();
    var hasArea = await api.getSelectedAreaId() != null;
    int? skipToAreaId;
    if (!hasArea) {
      final gate = await api.getAreaGate();
      if (!gate.shouldShow) {
        hasArea = true;
        skipToAreaId = gate.areaId;
      }
    }

    if (!mounted) return;
    setState(() => _isGuestLoading = false);

    if (!hasArea) {
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => AreaSelectionScreen(
            onDone: (ctx) => Navigator.of(ctx, rootNavigator: true)
                .pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const HomeScreen()),
              (route) => false,
            ),
          ),
        ),
        (route) => false,
      );
      return;
    }

    if (skipToAreaId != null) await api.setSelectedAreaId(skipToAreaId);

    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isLoading || _isGuestLoading;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            keyboardDismissBehavior:
                ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(28, 32, 28, 24 + bottomInset),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      height: 88,
                      width: 88,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.accentColor.withValues(alpha: 0.15),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Image.asset(
                          'assets/images/app_logo.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        colors: [
                          AppColors.gradientMiddle,
                          AppColors.gradientEnd,
                        ],
                      ).createShader(bounds),
                      child: const Text(
                        StringConstants.appName,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.8,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 36),
                  const Text(
                    'Sign in',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textColor,
                      letterSpacing: -1.0,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'We\'ll send a one-time code to your mobile.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.secondaryTextColor,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 32),
                  _PhoneField(
                    controller: _mobileController,
                    validator: _validateMobile,
                    enabled: !busy,
                  ),
                  const SizedBox(height: 20),
                  _PrimaryButton(
                    label: StringConstants.sendOTP,
                    loading: _isLoading,
                    disabled: busy,
                    onTap: _sendOTP,
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton(
                      onPressed: busy ? null : _continueAsGuest,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 12),
                        foregroundColor: AppColors.accentColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isGuestLoading
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColors.accentColor),
                              ),
                            )
                          : const Text(
                              'Continue as guest',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.accentColor,
                                letterSpacing: 0.2,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Center(
                    child: Text.rich(
                      TextSpan(
                        text: 'By continuing, you agree to our ',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.tertiaryTextColor,
                          height: 1.4,
                        ),
                        children: [
                          TextSpan(
                            text: 'Terms',
                            style: const TextStyle(
                              color: AppColors.accentColor,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                            ),
                            recognizer: _termsRecognizer,
                          ),
                          const TextSpan(text: ' & '),
                          TextSpan(
                            text: 'Privacy Policy',
                            style: const TextStyle(
                              color: AppColors.accentColor,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                            ),
                            recognizer: _privacyRecognizer,
                          ),
                          const TextSpan(text: '.'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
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

class _PhoneField extends StatelessWidget {
  final TextEditingController controller;
  final String? Function(String?) validator;
  final bool enabled;

  const _PhoneField({
    Key? key,
    required this.controller,
    required this.validator,
    required this.enabled,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.phone,
      maxLength: 10,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: AppColors.textColor,
        letterSpacing: 0.5,
      ),
      decoration: InputDecoration(
        hintText: 'Mobile number',
        hintStyle: const TextStyle(
          color: AppColors.tertiaryTextColor,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.2,
        ),
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 18, right: 10),
          child: Text(
            '+91',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textColor,
            ),
          ),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        counterText: '',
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
          borderSide: const BorderSide(
            color: AppColors.accentColor,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.errorColor),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: AppColors.errorColor,
            width: 1.5,
          ),
        ),
      ),
      validator: validator,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final bool loading;
  final bool disabled;
  final VoidCallback onTap;

  const _PrimaryButton({
    Key? key,
    required this.label,
    required this.loading,
    required this.disabled,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.55 : 1.0,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              AppColors.gradientMiddle,
              AppColors.gradientEnd,
            ],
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
            onTap: disabled ? null : onTap,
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
