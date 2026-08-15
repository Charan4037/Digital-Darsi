import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk;
import '../models/admin_models.dart' show kAdminPrimary;
import '../widgets/admin_ui.dart';

/// Lets an admin change the refund window — how many days after an order is
/// delivered the customer's "Request Refund" and the admin's "Issue Refund"
/// buttons stay available. Stored as a `core_config` row (see
/// AdminSettingsController on the API side); defaults to 7 when unset.
class AdminRefundSettingsScreen extends StatefulWidget {
  const AdminRefundSettingsScreen({super.key});

  @override
  State<AdminRefundSettingsScreen> createState() => _AdminRefundSettingsScreenState();
}

class _AdminRefundSettingsScreenState extends State<AdminRefundSettingsScreen> {
  final _api = AdminApiService();
  final _controller = TextEditingController();

  int? _currentDays;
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
      if (mounted) setState(() => _canWrite = v['refund_window']?.canWrite ?? false);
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
      final days = await _api.getRefundWindowDays();
      if (!mounted) return;
      setState(() {
        _currentDays = days;
        _controller.text = days.toString();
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

  Future<void> _save() async {
    final days = int.tryParse(_controller.text.trim());
    if (days == null || days < 1) {
      _showSnack('Enter a whole number of days, 1 or more.', danger: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final message = await _api.setRefundWindowDays(days);
      if (!mounted) return;
      setState(() {
        _currentDays = days;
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
    final dirty = _currentDays != null && _controller.text.trim() != _currentDays.toString();

    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Refund Window'),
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
                                      child: const Icon(Icons.event_busy_rounded, color: kAdminPrimary, size: 20),
                                    ),
                                    const SizedBox(width: 12),
                                    const Expanded(
                                      child: Text(
                                        'Refund window (days)',
                                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Once an order is delivered, "Request Refund" (customer app) and '
                                  '"Issue Refund" (this app) only stay available for this many days. '
                                  'Before delivery, the usual cancel/refund rules apply — this window '
                                  'only starts counting once an order is actually delivered.',
                                  style: AdminText.body.copyWith(color: kEyebrow),
                                ),
                                const SizedBox(height: 16),
                                TextField(
                                  controller: _controller,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  enabled: _canWrite,
                                  style: AdminText.body,
                                  decoration: adminInputDecoration('Days').copyWith(suffixText: 'days'),
                                  onChanged: (_) => setState(() {}),
                                ),
                                if (_currentDays != null) ...[
                                  const SizedBox(height: 8),
                                  Text('Currently: $_currentDays day(s)', style: AdminText.caption),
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
