import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/models/saved_address_model.dart';
import '../../../utils/theme/app_colors.dart';

/// Reusable address form used both inside the checkout flow and the
/// standalone "My Addresses" screen. The widget is presentational — it
/// validates input and emits a [SavedAddressInput] through [onSubmit]; the
/// caller decides what to do with the payload (POST to checkout vs save to
/// the address book).
class AddressFormWidget extends StatefulWidget {
  /// Pre-fill values when editing an existing entry. Pass `null` for "add new".
  final SavedAddress? initial;

  /// Submit-button label.
  final String submitLabel;

  /// Show the "Save this address for next time" checkbox. Hidden in the
  /// standalone address book (saving is implicit there) and shown in
  /// checkout's inline add-new flow.
  final bool showSaveCheckbox;

  /// Initial state of the save checkbox. Ignored when [showSaveCheckbox]
  /// is false.
  final bool initialSaveForNextTime;

  /// Initial state of the "Set as default" toggle.
  final bool initialDefault;

  /// External "in flight" flag so the caller can disable the button while
  /// the network request is running.
  final bool isLoading;

  /// Called when the form passes validation. The boolean is the user's
  /// "save for next time" choice (always true when [showSaveCheckbox] is
  /// false). The second flag mirrors the "Set as default" toggle.
  final void Function(
    SavedAddressInput input, {
    required bool saveForNextTime,
    required bool setAsDefault,
  }) onSubmit;

  const AddressFormWidget({
    super.key,
    this.initial,
    this.submitLabel = 'Save Address',
    this.showSaveCheckbox = false,
    this.initialSaveForNextTime = true,
    this.initialDefault = false,
    this.isLoading = false,
    required this.onSubmit,
  });

  @override
  State<AddressFormWidget> createState() => _AddressFormWidgetState();
}

class _AddressFormWidgetState extends State<AddressFormWidget> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _city;
  late final TextEditingController _state;
  late final TextEditingController _country;
  late final TextEditingController _postcode;

  late bool _saveForNextTime;
  late bool _setAsDefault;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _firstName = TextEditingController(text: i?.firstName ?? '');
    _lastName = TextEditingController(text: i?.lastName ?? '');
    _email = TextEditingController(text: i?.email ?? '');
    _phone = TextEditingController(text: i?.phone ?? '');
    _address = TextEditingController(text: i?.address ?? '');
    _city = TextEditingController(text: i?.city ?? '');
    _state = TextEditingController(text: i?.state ?? '');
    _country = TextEditingController(text: i?.country.isNotEmpty == true
        ? i!.country
        : 'IN');
    _postcode = TextEditingController(text: i?.postcode ?? '');
    _saveForNextTime = widget.initialSaveForNextTime;
    _setAsDefault = i?.isDefault ?? widget.initialDefault;
  }

  @override
  void dispose() {
    for (final c in [
      _firstName,
      _lastName,
      _email,
      _phone,
      _address,
      _city,
      _state,
      _country,
      _postcode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final input = SavedAddressInput(
      firstName: _firstName.text.trim(),
      lastName: _lastName.text.trim(),
      email: _email.text.trim(),
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      city: _city.text.trim(),
      state: _state.text.trim(),
      country: _country.text.trim(),
      postcode: _postcode.text.trim(),
      defaultAddress: _setAsDefault,
    );
    widget.onSubmit(
      input,
      saveForNextTime: widget.showSaveCheckbox ? _saveForNextTime : true,
      setAsDefault: _setAsDefault,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _field(
                  _firstName,
                  'First name',
                  required: true,
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(RegExp(r'[0-9]')),
                  ],
                  extraValidator: (v) => RegExp(r"^[a-zA-Z\s'-]+$").hasMatch(v!)
                      ? null
                      : 'Name cannot contain numbers',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  _lastName,
                  'Last name',
                  required: true,
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(RegExp(r'[0-9]')),
                  ],
                  extraValidator: (v) => RegExp(r"^[a-zA-Z\s'-]+$").hasMatch(v!)
                      ? null
                      : 'Name cannot contain numbers',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _field(
            _email,
            'Email (optional)',
            keyboardType: TextInputType.emailAddress,
            required: false,
            extraValidator: (v) {
              final emailRegex = RegExp(
                  r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$');
              return emailRegex.hasMatch(v!) ? null : 'Enter a valid email';
            },
          ),
          const SizedBox(height: 12),
          _field(
            _phone,
            'Phone Number',
            keyboardType: TextInputType.number,
            maxLength: 10,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            required: true,
            extraValidator: (v) =>
                v!.length == 10 ? null : 'Mobile number must be 10 digits',
          ),
          const SizedBox(height: 12),
          _field(_address, 'Address', required: true, maxLines: 2),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _field(_city, 'City', required: true)),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  _postcode,
                  'Pincode',
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  required: true,
                  extraValidator: (v) =>
                      v!.length == 6 ? null : 'Pincode must be 6 digits',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Country isn't shown — the app only serves Indian pincodes today
          // (see ServiceAreaService on the API side), so it's just defaulted
          // to 'IN' in initState() and submitted silently with the rest of
          // the form.
          _field(_state, 'State', required: true),
          const SizedBox(height: 12),
          if (widget.showSaveCheckbox)
            _CheckboxRow(
              value: _saveForNextTime,
              label: 'Save this address for next time',
              onChanged: (v) => setState(() => _saveForNextTime = v),
            ),
          _CheckboxRow(
            value: _setAsDefault,
            label: 'Set as default address',
            onChanged: (v) => setState(() => _setAsDefault = v),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: widget.isLoading ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    AppColors.primaryColor.withValues(alpha: 0.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: widget.isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      widget.submitLabel,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    int maxLines = 1,
    int? maxLength,
    bool required = false,
    String? helper,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? extraValidator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      style: const TextStyle(color: AppColors.textColor, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        labelStyle: const TextStyle(color: AppColors.secondaryTextColor),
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
              const BorderSide(color: AppColors.primaryColor, width: 1.5),
        ),
        // hide the built-in counter shown when maxLength is set
        counterText: '',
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
}

class _CheckboxRow extends StatelessWidget {
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;

  const _CheckboxRow({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: value,
                activeColor: AppColors.primaryColor,
                onChanged: (v) => onChanged(v ?? false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
