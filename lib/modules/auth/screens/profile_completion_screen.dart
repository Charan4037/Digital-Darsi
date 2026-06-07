import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../utils/core/core.dart';
import '../../../utils/theme/app_colors.dart';
import '../../checkout/screens/checkout_screen.dart';
import '../../home/screens/home_screen.dart';

const _genderOptions = [
  ('Male', 'male'),
  ('Female', 'female'),
  ('Prefer not to say', 'other'),
];

/// Shown after a new user verifies their phone via OTP.
/// Collects first name (required), last name (optional), gender, and email
/// (optional), then navigates to checkout (if [fromCart]) or home.
class ProfileCompletionScreen extends StatefulWidget {
  final bool fromCart;

  const ProfileCompletionScreen({Key? key, this.fromCart = false})
      : super(key: key);

  @override
  State<ProfileCompletionScreen> createState() =>
      _ProfileCompletionScreenState();
}

class _ProfileCompletionScreenState extends State<ProfileCompletionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  String? _selectedGender;
  bool _isLoading = false;
  bool _genderError = false;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final formValid = _formKey.currentState!.validate();
    if (_selectedGender == null) {
      setState(() => _genderError = true);
    }
    if (!formValid || _selectedGender == null) return;
    setState(() => _isLoading = true);

    try {
      final customerId = await AuthStorage.instance.getCustomerId();
      if (customerId == null) throw Exception('Session expired. Please log in again.');

      await ApiService().updateCustomerProfile(
        customerId: customerId,
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim().isEmpty
            ? null
            : _lastNameController.text.trim(),
        gender: _selectedGender,
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
      );

      final prefs = await SharedPreferences.getInstance();
      final fullName =
          '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'.trim();
      await prefs.setString('user_name', fullName);

      if (!mounted) return;
      CoreUtils.showSnackBar(context, 'Welcome, ${_firstNameController.text.trim()}!', backgroundColor: AppColors.successColor);

      if (widget.fromCart) {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const CheckoutScreen()),
          (route) => false,
        );
      } else {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      CoreUtils.showSnackBar(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        backgroundColor: AppColors.errorColor,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              28,
              32,
              28,
              24 + MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      height: 72,
                      width: 72,
                      decoration: BoxDecoration(
                        color: AppColors.accentColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person_outline_rounded,
                        size: 38,
                        color: AppColors.accentColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'Complete your profile',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textColor,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tell us a bit about yourself to personalise your experience.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.secondaryTextColor,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 32),

                  // ── First name (required) ────────────────────────────
                  _buildFieldLabel('First name', required: true),
                  const SizedBox(height: 8),
                  _buildTextField(
                    controller: _firstNameController,
                    hint: 'Enter your first name',
                    enabled: !_isLoading,
                    textCapitalization: TextCapitalization.words,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'First name is required' : null,
                  ),
                  const SizedBox(height: 20),

                  // ── Last name (optional) ─────────────────────────────
                  _buildFieldLabel('Last name', required: false),
                  const SizedBox(height: 8),
                  _buildTextField(
                    controller: _lastNameController,
                    hint: 'Enter your last name (optional)',
                    enabled: !_isLoading,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 20),

                  // ── Gender ───────────────────────────────────────────
                  _buildFieldLabel('Gender', required: true),
                  const SizedBox(height: 8),
                  _buildGenderSelector(),
                  if (_genderError) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Please select your gender',
                      style: TextStyle(fontSize: 12, color: AppColors.errorColor),
                    ),
                  ],
                  const SizedBox(height: 20),

                  // ── Email (optional) ─────────────────────────────────
                  _buildFieldLabel('Email address', required: false),
                  const SizedBox(height: 8),
                  _buildTextField(
                    controller: _emailController,
                    hint: 'Enter your email (optional)',
                    enabled: !_isLoading,
                    keyboardType: TextInputType.emailAddress,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                      return emailRegex.hasMatch(v.trim()) ? null : 'Enter a valid email';
                    },
                  ),
                  const SizedBox(height: 40),

                  _PrimaryButton(
                    label: widget.fromCart ? 'Save & Continue to Checkout' : 'Save & Continue',
                    loading: _isLoading,
                    onTap: _saveProfile,
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label, {required bool required}) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.secondaryTextColor,
            letterSpacing: 0.2,
          ),
        ),
        if (required) ...[
          const SizedBox(width: 4),
          const Text(
            '*',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.errorColor,
            ),
          ),
        ] else ...[
          const SizedBox(width: 6),
          Text(
            'Optional',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.secondaryTextColor.withValues(alpha: 0.6),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required bool enabled,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      textCapitalization: textCapitalization,
      keyboardType: keyboardType,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: AppColors.textColor,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          color: AppColors.tertiaryTextColor,
          fontWeight: FontWeight.w400,
        ),
        filled: true,
        fillColor: AppColors.surfaceColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
          borderSide: const BorderSide(color: AppColors.accentColor, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.errorColor),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.errorColor, width: 1.5),
        ),
      ),
      validator: validator,
    );
  }

  Widget _buildGenderSelector() {
    return Row(
      children: [
        for (int i = 0; i < _genderOptions.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < _genderOptions.length - 1 ? 8 : 0),
              child: GestureDetector(
                onTap: _isLoading
                    ? null
                    : () {
                        setState(() {
                          _selectedGender = _genderOptions[i].$2;
                          _genderError = false;
                        });
                      },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 44,
                  decoration: BoxDecoration(
                    color: _selectedGender == _genderOptions[i].$2
                        ? AppColors.accentColor.withValues(alpha: 0.10)
                        : AppColors.surfaceColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _selectedGender == _genderOptions[i].$2
                          ? AppColors.accentColor
                          : _genderError
                              ? AppColors.errorColor
                              : AppColors.borderColor,
                      width: _selectedGender == _genderOptions[i].$2 ? 1.5 : 1.0,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _genderOptions[i].$1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _selectedGender == _genderOptions[i].$2
                          ? AppColors.accentColor
                          : AppColors.secondaryTextColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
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
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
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
