import 'package:flutter/material.dart';
import '../../../data/api/api_service.dart';
import '../../../data/models/customer_profile_model.dart';
import '../../../utils/theme/app_colors.dart';

class EditProfileScreen extends StatefulWidget {
  final CustomerProfile profile;

  const EditProfileScreen({super.key, required this.profile});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final ApiService _api = ApiService();

  final TextEditingController _firstNameCtrl = TextEditingController();
  final TextEditingController _lastNameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _dobCtrl = TextEditingController();

  String? _gender;
  DateTime? _dateOfBirth;
  bool _saving = false;

  static const _genders = ['Male', 'Female', 'Other'];

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _firstNameCtrl.text = p.firstName;
    _lastNameCtrl.text = p.lastName;
    _emailCtrl.text = _isPhoneEmail(p.email) ? '' : (p.email ?? '');
    _phoneCtrl.text = p.phone ?? '';
    _gender = _genders.contains(p.gender) ? p.gender : null;
    if (p.dateOfBirth != null && p.dateOfBirth!.isNotEmpty) {
      _dateOfBirth = DateTime.tryParse(p.dateOfBirth!);
    }
    _dobCtrl.text = _dateOfBirth != null ? _formatDob(_dateOfBirth!) : '';
  }

  bool _isPhoneEmail(String? email) =>
      email != null && email.startsWith('phone_') && email.contains('@');

  String _formatDob(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(2000),
      firstDate: DateTime(1920),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.primaryColor,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _dateOfBirth = picked;
        _dobCtrl.text = _formatDob(picked);
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final email = _emailCtrl.text.trim();
      final updated = await _api.updateCustomerProfile(
        customerId: widget.profile.id,
        firstName: _firstNameCtrl.text.trim(),
        lastName: _lastNameCtrl.text.trim(),
        email: email.isNotEmpty ? email : null,
        phone: _phoneCtrl.text.trim().isNotEmpty ? _phoneCtrl.text.trim() : null,
        gender: _gender,
        dateOfBirth: _dateOfBirth != null
            ? '${_dateOfBirth!.year.toString().padLeft(4, '0')}-'
                '${_dateOfBirth!.month.toString().padLeft(2, '0')}-'
                '${_dateOfBirth!.day.toString().padLeft(2, '0')}'
            : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(_clean(e)),
          backgroundColor: AppColors.errorColor,
          behavior: SnackBarBehavior.floating,
        ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _clean(Object e) {
    final s = e.toString();
    const prefix = 'Exception: ';
    return s.startsWith(prefix) ? s.substring(prefix.length) : s;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: Colors.white,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'Edit Profile',
          style: TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + bottomInset),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _field(
                      _firstNameCtrl,
                      'First Name',
                      required: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field(
                      _lastNameCtrl,
                      'Last Name',
                      required: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _field(
                _emailCtrl,
                'Email Address',
                keyboardType: TextInputType.emailAddress,
                hint: 'Enter your email',
                extraValidator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final ok = RegExp(
                    r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$',
                  ).hasMatch(v.trim());
                  return ok ? null : 'Enter a valid email address';
                },
              ),
              const SizedBox(height: 12),
              _field(
                _phoneCtrl,
                'Phone Number',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              _genderDropdown(),
              const SizedBox(height: 12),
              _dobField(),
              const SizedBox(height: 28),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryColor,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        AppColors.primaryColor.withValues(alpha: 0.4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Save Changes',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    bool required = false,
    String? hint,
    String? Function(String?)? extraValidator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(
        color: AppColors.textColor,
        fontSize: 15,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: AppColors.secondaryTextColor),
        hintStyle: const TextStyle(color: AppColors.tertiaryTextColor),
        filled: true,
        fillColor: AppColors.surfaceColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
          borderSide: const BorderSide(color: AppColors.primaryColor, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.errorColor),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.errorColor, width: 1.5),
        ),
      ),
      validator: (v) {
        final trimmed = v?.trim() ?? '';
        if (required && trimmed.isEmpty) return '$label is required';
        if (trimmed.isNotEmpty && extraValidator != null) {
          return extraValidator(trimmed);
        }
        return null;
      },
    );
  }

  Widget _genderDropdown() {
    return DropdownButtonFormField<String>(
      value: _gender,
      hint: const Text(
        'Select gender',
        style: TextStyle(color: AppColors.tertiaryTextColor, fontSize: 15),
      ),
      icon: const Icon(Icons.keyboard_arrow_down_rounded,
          color: AppColors.secondaryTextColor),
      style: const TextStyle(color: AppColors.textColor, fontSize: 15),
      dropdownColor: Colors.white,
      decoration: InputDecoration(
        labelText: 'Gender',
        labelStyle: const TextStyle(color: AppColors.secondaryTextColor),
        filled: true,
        fillColor: AppColors.surfaceColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
          borderSide: const BorderSide(color: AppColors.primaryColor, width: 1.5),
        ),
      ),
      items: _genders
          .map((g) => DropdownMenuItem(
                value: g,
                child: Text(g,
                    style: const TextStyle(
                        color: AppColors.textColor, fontSize: 15)),
              ))
          .toList(),
      onChanged: (v) => setState(() => _gender = v),
    );
  }

  Widget _dobField() {
    return TextFormField(
      controller: _dobCtrl,
      readOnly: true,
      onTap: _pickDate,
      style: const TextStyle(color: AppColors.textColor, fontSize: 15),
      decoration: InputDecoration(
        labelText: 'Date of Birth',
        hintText: 'DD/MM/YYYY',
        labelStyle: const TextStyle(color: AppColors.secondaryTextColor),
        hintStyle: const TextStyle(color: AppColors.tertiaryTextColor),
        suffixIcon: const Icon(Icons.calendar_today_outlined,
            size: 18, color: AppColors.secondaryTextColor),
        filled: true,
        fillColor: AppColors.surfaceColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
          borderSide: const BorderSide(color: AppColors.primaryColor, width: 1.5),
        ),
      ),
    );
  }
}
