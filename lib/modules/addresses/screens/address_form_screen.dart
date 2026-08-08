import 'package:flutter/material.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/saved_address_model.dart';
import '../../../utils/core/core.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;
import '../widgets/address_form.dart';

/// Add/edit screen for an address book entry. Pops with the saved
/// [SavedAddress] on success so the calling list can refresh itself
/// (and so the checkout flow can immediately use the newly-saved row).
class AddressFormScreen extends StatefulWidget {
  /// Pass `null` to add a new address; pass an existing entry to edit it.
  final SavedAddress? initial;

  const AddressFormScreen({super.key, this.initial});

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  final ApiService _api = ApiService();
  bool _loading = false;

  bool get _isEdit => widget.initial != null;

  Future<void> _onSubmit(
    SavedAddressInput input, {
    required bool saveForNextTime,
    required bool setAsDefault,
  }) async {
    setState(() => _loading = true);
    try {
      final SavedAddress saved;
      if (_isEdit) {
        saved = await _api.updateSavedAddress(widget.initial!.id, input);
      } else {
        saved = await _api.createSavedAddress(input);
      }
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      final msg = _clean(e);
      if (CoreUtils.isServiceAreaError(msg)) {
        await CoreUtils.showServiceAreaDialog(context, msg);
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(msg),
            backgroundColor: AppColors.errorColor,
          ));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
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
      backgroundColor: kPageBg,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: Text(
          _isEdit ? 'Edit Address' : 'Add Address',
          style: const TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset),
          child: AddressFormWidget(
            initial: widget.initial,
            submitLabel: _isEdit ? 'Save Changes' : 'Save Address',
            isLoading: _loading,
            onSubmit: _onSubmit,
          ),
        ),
      ),
    );
  }
}
