import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk;
import '../models/admin_models.dart' show kAdminPrimary;
import '../widgets/admin_ui.dart';

/// Lets an admin set the minimum cart total required before a customer can
/// checkout. Stored as a `core_config` row (see AdminSettingsController on
/// the API side); 0 means no minimum is enforced.
class AdminMinOrderScreen extends StatefulWidget {
  const AdminMinOrderScreen({super.key});

  @override
  State<AdminMinOrderScreen> createState() => _AdminMinOrderScreenState();
}

class _AdminMinOrderScreenState extends State<AdminMinOrderScreen> {
  final _api = AdminApiService();
  final _controller = TextEditingController();

  double? _currentValue;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: the Save button stays hidden until the server confirms
  // write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['min_order']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final value = await _api.getMinimumOrderValue();
      if (!mounted) return;
      setState(() {
        _currentValue = value;
        _controller.text = _formatValue(value);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accessDenied = e is AdminAccessDeniedException;
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _formatValue(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();

  Future<void> _save() async {
    final value = double.tryParse(_controller.text.trim());
    if (value == null || value < 0) {
      _showSnack('Enter an amount of 0 or more.', danger: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final message = await _api.setMinimumOrderValue(value);
      if (!mounted) return;
      setState(() {
        _currentValue = value;
        _saving = false;
      });
      _showSnack(message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), danger: true);
    }
  }

  void _showSnack(String message, {bool danger = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: danger ? kDanger : kAdminPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final dirty = _currentValue != null && _controller.text.trim() != _formatValue(_currentValue!);

    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Minimum Order'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _accessDenied
              ? AdminAccessDeniedState(onRefresh: _load)
              : _error != null
                  ? AdminErrorState(message: _error!, onRetry: _load)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(AdminSpace.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AdminCard(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: kAdminPrimary.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.shopping_cart_checkout_rounded, color: kAdminPrimary, size: 20),
                                    ),
                                    const SizedBox(width: 12),
                                    const Expanded(
                                      child: Text(
                                        'Minimum cart order value',
                                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'A customer\'s cart must total at least this amount before they can '
                                  'place an order. Set to 0 to allow checkout at any cart value.',
                                  style: AdminText.body.copyWith(color: kEyebrow),
                                ),
                                const SizedBox(height: 16),
                                TextField(
                                  controller: _controller,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                                  enabled: _canWrite,
                                  style: AdminText.body,
                                  decoration: adminInputDecoration('Amount').copyWith(prefixText: '₹ '),
                                  onChanged: (_) => setState(() {}),
                                ),
                                if (_currentValue != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    _currentValue == 0
                                        ? 'Currently: no minimum enforced'
                                        : 'Currently: ₹${_formatValue(_currentValue!)}',
                                    style: AdminText.caption,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (_canWrite) ...[
                            const SizedBox(height: AdminSpace.lg),
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: ElevatedButton(
                                onPressed: (_saving || !dirty) ? null : _save,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: kAdminPrimary,
                                  foregroundColor: Colors.white,
                                  disabledBackgroundColor: kAdminPrimary.withValues(alpha: 0.4),
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: _saving
                                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                                    : const Text('Save', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
    );
  }
}
