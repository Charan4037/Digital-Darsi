import 'package:flutter/material.dart';

import '../../../data/api/api_service.dart';
import '../../../data/models/saved_address_model.dart';
import '../../../utils/core/core.dart';
import '../../../utils/core/state_views.dart';
import '../../../utils/theme/app_colors.dart';
import '../../home/screens/home_screen.dart' show kPageBg;
import 'address_form_screen.dart';

/// Standalone "My Addresses" list — accessible from the Profile menu.
/// Lets the user manage their saved addresses outside of the checkout flow:
/// add, edit, delete, and pick a default.
class AddressBookScreen extends StatefulWidget {
  const AddressBookScreen({super.key});

  @override
  State<AddressBookScreen> createState() => _AddressBookScreenState();
}

class _AddressBookScreenState extends State<AddressBookScreen> {
  final ApiService _api = ApiService();
  bool _loading = true;
  String? _error;
  List<SavedAddress> _addresses = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.getSavedAddresses();
      if (!mounted) return;
      setState(() {
        _addresses = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _clean(e);
        _loading = false;
      });
    }
  }

  Future<void> _openAdd() async {
    final result = await Navigator.of(context).push<SavedAddress>(
      MaterialPageRoute(builder: (_) => const AddressFormScreen()),
    );
    if (result != null) {
      _load();
    }
  }

  Future<void> _openEdit(SavedAddress addr) async {
    final result = await Navigator.of(context).push<SavedAddress>(
      MaterialPageRoute(
        builder: (_) => AddressFormScreen(initial: addr),
      ),
    );
    if (result != null) {
      _load();
    }
  }

  Future<void> _setDefault(SavedAddress addr) async {
    if (addr.isDefault) return;
    try {
      await _api.setDefaultAddress(addr.id);
      if (!mounted) return;
      CoreUtils.showSnackBar(context, 'Default address updated');
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_clean(e)),
        backgroundColor: AppColors.errorColor,
      ));
    }
  }

  Future<void> _delete(SavedAddress addr) async {
    final confirmed = await CoreUtils.showConfirmationDialog(
      context,
      'Delete address',
      'Are you sure you want to delete this address?',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed) return;
    try {
      await _api.deleteSavedAddress(addr.id);
      if (!mounted) return;
      CoreUtils.showSnackBar(context, 'Address deleted');
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_clean(e)),
        backgroundColor: AppColors.errorColor,
      ));
    }
  }

  String _clean(Object e) {
    final s = e.toString();
    const prefix = 'Exception: ';
    return s.startsWith(prefix) ? s.substring(prefix.length) : s;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textColor),
        title: const Text(
          'My Addresses',
          style: TextStyle(
            color: AppColors.textColor,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        backgroundColor: AppColors.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primaryColor),
      );
    }
    if (_error != null) {
      return ErrorStateView(message: _error!, onRetry: _load);
    }
    if (_addresses.isEmpty) {
      return EmptyStateView(
        icon: Icons.location_on_outlined,
        title: 'No saved addresses yet',
        message:
            'Add an address to skip the form on every checkout.',
        actionLabel: 'Add address',
        onAction: _openAdd,
      );
    }
    return RefreshIndicator(
      color: AppColors.primaryColor,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: _addresses.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => _AddressCard(
          address: _addresses[i],
          onEdit: () => _openEdit(_addresses[i]),
          onDelete: () => _delete(_addresses[i]),
          onSetDefault: () => _setDefault(_addresses[i]),
        ),
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  final SavedAddress address;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onSetDefault;

  const _AddressCard({
    required this.address,
    required this.onEdit,
    required this.onDelete,
    required this.onSetDefault,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: address.isDefault
              ? AppColors.primaryColor
              : AppColors.borderColor,
          width: address.isDefault ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  address.fullName.isEmpty ? 'Saved address' : address.fullName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textColor,
                  ),
                ),
              ),
              if (address.isDefault)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primaryColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Default',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            address.address,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.secondaryTextColor,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            address.singleLine,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.secondaryTextColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            address.phone,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.secondaryTextColor,
            ),
          ),
          const Divider(height: 20, color: AppColors.dividerColor),
          Row(
            children: [
              if (!address.isDefault)
                _ActionButton(
                  icon: Icons.check_circle_outline,
                  label: 'Set default',
                  onTap: onSetDefault,
                ),
              if (!address.isDefault) const SizedBox(width: 8),
              _ActionButton(
                icon: Icons.edit_outlined,
                label: 'Edit',
                onTap: onEdit,
              ),
              const Spacer(),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Delete address',
                icon: const Icon(
                  Icons.delete_outline,
                  color: AppColors.errorColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.textColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
