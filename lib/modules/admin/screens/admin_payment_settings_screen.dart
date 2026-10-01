import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk;
import '../models/admin_models.dart' show kAdminPrimary;
import '../widgets/admin_ui.dart';
import 'admin_payment_method_rules_screen.dart';

/// Lets an admin control which payment methods are offered at checkout (Cash
/// on Delivery / online via Razorpay) and the Razorpay credentials used to
/// actually process online payments — see AdminPaymentSettingsController on
/// the API side. Online payment can't be turned on until working Razorpay
/// keys are saved; the server enforces this too, this screen just mirrors it
/// so the admin isn't surprised by a rejected save.
class AdminPaymentSettingsScreen extends StatefulWidget {
  const AdminPaymentSettingsScreen({super.key});

  @override
  State<AdminPaymentSettingsScreen> createState() => _AdminPaymentSettingsScreenState();
}

class _AdminPaymentSettingsScreenState extends State<AdminPaymentSettingsScreen> {
  final _api = AdminApiService();
  final _keyIdController = TextEditingController();
  final _keySecretController = TextEditingController();
  final _webhookSecretController = TextEditingController();

  bool _codEnabled = true;
  bool _onlineEnabled = false;
  bool _hasSecret = false;
  bool _hasWebhookSecret = false;

  bool _loading = true;
  bool _savingMethods = false;
  bool _savingKeys = false;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: Save affordances stay hidden until the server confirms
  // write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['payment_settings']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _keyIdController.dispose();
    _keySecretController.dispose();
    _webhookSecretController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final methods = await _api.getPaymentMethodSettings();
      final keys = await _api.getRazorpayKeyStatus();
      if (!mounted) return;
      setState(() {
        _codEnabled = methods.codEnabled;
        _onlineEnabled = methods.onlineEnabled;
        _keyIdController.text = keys.keyId;
        _hasSecret = keys.hasSecret;
        _hasWebhookSecret = keys.hasWebhookSecret;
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

  Future<void> _saveMethods() async {
    if (_onlineEnabled && !_hasSecret) {
      _showSnack('Save Razorpay Key ID and Key Secret below before enabling online payment.', danger: true);
      return;
    }
    setState(() => _savingMethods = true);
    try {
      final message = await _api.setPaymentMethodSettings(codEnabled: _codEnabled, onlineEnabled: _onlineEnabled);
      if (!mounted) return;
      setState(() => _savingMethods = false);
      _showSnack(message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingMethods = false);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), danger: true);
    }
  }

  Future<void> _saveKeys() async {
    final keyId = _keyIdController.text.trim();
    if (keyId.isEmpty) {
      _showSnack('Enter a Razorpay Key ID.', danger: true);
      return;
    }
    setState(() => _savingKeys = true);
    try {
      final message = await _api.setRazorpayKeys(
        keyId: keyId,
        keySecret: _keySecretController.text.trim(),
        webhookSecret: _webhookSecretController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _savingKeys = false;
        if (_keySecretController.text.trim().isNotEmpty) _hasSecret = true;
        if (_webhookSecretController.text.trim().isNotEmpty) _hasWebhookSecret = true;
        _keySecretController.clear();
        _webhookSecretController.clear();
      });
      _showSnack(message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingKeys = false);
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
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Payment Methods'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _accessDenied
              ? AdminAccessDeniedState(onRefresh: _load)
              : _error != null
                  ? AdminErrorState(message: _error!, onRetry: _load)
                  : SafeArea(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AdminSpace.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildMethodsCard(),
                            const SizedBox(height: AdminSpace.md),
                            _buildPerAreaRulesLink(),
                            const SizedBox(height: AdminSpace.lg),
                            _buildKeysCard(),
                          ],
                        ),
                      ),
                    ),
    );
  }

  Widget _buildMethodsCard() {
    return AdminCard(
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
                child: const Icon(Icons.payments_outlined, color: kAdminPrimary, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Payment methods', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Quick toggle for the default (Darsi) area. Online payment needs '
            'working Razorpay keys saved below before it can be turned on. To '
            'set different methods for other areas, use "Manage per-area '
            'rules" below.',
            style: AdminText.body.copyWith(color: kEyebrow),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Cash on Delivery', style: AdminText.title),
              Switch.adaptive(
                value: _codEnabled,
                activeThumbColor: kAdminPrimary,
                onChanged: !_canWrite ? null : (v) => setState(() => _codEnabled = v),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Online Payment (Razorpay)', style: AdminText.title),
              Switch.adaptive(
                value: _onlineEnabled,
                activeThumbColor: kAdminPrimary,
                onChanged: !_canWrite ? null : (v) => setState(() => _onlineEnabled = v),
              ),
            ],
          ),
          if (_canWrite) ...[
            const SizedBox(height: AdminSpace.md),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _savingMethods ? null : _saveMethods,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kAdminPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _savingMethods
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : const Text('Save', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPerAreaRulesLink() {
    return AdminCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(builder: (_) => const AdminPaymentMethodRulesScreen()),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: kAdminPrimary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.map_outlined, color: kAdminPrimary, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Manage per-area rules', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: kInk)),
                    SizedBox(height: 2),
                    Text('Set COD / online availability separately for each area', style: TextStyle(fontSize: 12, color: kEyebrow)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: kEyebrow),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeysCard() {
    return AdminCard(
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
                child: const Icon(Icons.vpn_key_outlined, color: kAdminPrimary, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Razorpay credentials', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Copy these from your Razorpay dashboard. Leave a secret field blank to '
            'keep the value already saved — once saved, a secret is never shown back here.',
            style: AdminText.body.copyWith(color: kEyebrow),
          ),
          const SizedBox(height: 16),
          AdminFieldLabel(
            label: 'Key ID *',
            child: TextField(
              controller: _keyIdController,
              enabled: _canWrite,
              style: AdminText.body,
              decoration: adminInputDecoration('e.g. rzp_test_1DP5mmOlF5G5ag'),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Dashboard → Settings → API Keys. Starts with rzp_test_ while testing, '
            'rzp_live_ once you switch to real payments.',
            style: AdminText.caption,
          ),
          const SizedBox(height: AdminSpace.md),
          AdminFieldLabel(
            label: 'Key Secret *',
            child: TextField(
              controller: _keySecretController,
              enabled: _canWrite,
              obscureText: true,
              style: AdminText.body,
              decoration: adminInputDecoration(
                _hasSecret ? '•••••••• saved — leave blank to keep it' : 'Paste the Key Secret',
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Shown by Razorpay only once, right when you generate the key — copy it '
            'then, since Razorpay itself won\'t show it again either.',
            style: AdminText.caption,
          ),
          const SizedBox(height: AdminSpace.md),
          AdminFieldLabel(
            label: 'Webhook Secret (optional)',
            child: TextField(
              controller: _webhookSecretController,
              enabled: _canWrite,
              obscureText: true,
              style: AdminText.body,
              decoration: adminInputDecoration(
                _hasWebhookSecret ? '•••••••• saved — leave blank to keep it' : 'Not set — online payment works without it',
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Dashboard → Settings → Webhooks → add an endpoint for this server\'s '
            '.../api/shop/payment/razorpay/webhook, then paste the secret it gives you. '
            'Confirms a payment even if the app closes right after paying — safe to skip for now.',
            style: AdminText.caption,
          ),
          if (_canWrite) ...[
            const SizedBox(height: AdminSpace.md),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _savingKeys ? null : _saveKeys,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kAdminPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _savingKeys
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : const Text('Save', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
