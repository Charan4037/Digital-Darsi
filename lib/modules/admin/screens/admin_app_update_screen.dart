import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kInk;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';

/// Lets an admin control the app's force/optional update policy, per
/// platform (Android/iOS) — see AdminAppUpdateController on the API side.
/// `minVersion` is the hard floor: any installed version below it is
/// force-blocked with no dismiss. `latestVersion` at/above `minVersion`
/// only gets a dismissible "update available" nudge. Setting `minVersion`
/// equal to `latestVersion` forces every outdated user immediately;
/// leaving it low only forces genuinely broken old builds.
class AdminAppUpdateScreen extends StatefulWidget {
  const AdminAppUpdateScreen({super.key});

  @override
  State<AdminAppUpdateScreen> createState() => _AdminAppUpdateScreenState();
}

class _AdminAppUpdateScreenState extends State<AdminAppUpdateScreen> {
  final _api = AdminApiService();

  final _androidLatest = TextEditingController();
  final _androidMin = TextEditingController();
  final _androidStoreUrl = TextEditingController();
  final _androidMessage = TextEditingController();

  final _iosLatest = TextEditingController();
  final _iosMin = TextEditingController();
  final _iosStoreUrl = TextEditingController();
  final _iosMessage = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: Save stays hidden until the server confirms write access —
  // same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['app_update']?.canWrite ?? false);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _androidLatest.dispose();
    _androidMin.dispose();
    _androidStoreUrl.dispose();
    _androidMessage.dispose();
    _iosLatest.dispose();
    _iosMin.dispose();
    _iosStoreUrl.dispose();
    _iosMessage.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final settings = await _api.getAppUpdateSettings();
      if (!mounted) return;
      setState(() {
        _androidLatest.text = settings.android.latestVersion;
        _androidMin.text = settings.android.minVersion;
        _androidStoreUrl.text = settings.android.storeUrl;
        _androidMessage.text = settings.android.message;
        _iosLatest.text = settings.ios.latestVersion;
        _iosMin.text = settings.ios.minVersion;
        _iosStoreUrl.text = settings.ios.storeUrl;
        _iosMessage.text = settings.ios.message;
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
    if (_androidLatest.text.trim().isEmpty ||
        _androidMin.text.trim().isEmpty ||
        _androidStoreUrl.text.trim().isEmpty) {
      _showSnack('Fill in Android\'s latest version, minimum version and store URL.', danger: true);
      return;
    }
    if (_iosLatest.text.trim().isEmpty ||
        _iosMin.text.trim().isEmpty ||
        _iosStoreUrl.text.trim().isEmpty) {
      _showSnack('Fill in iOS\'s latest version, minimum version and store URL.', danger: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final message = await _api.updateAppUpdateSettings(
        android: AdminAppUpdatePlatform(
          latestVersion: _androidLatest.text.trim(),
          minVersion: _androidMin.text.trim(),
          storeUrl: _androidStoreUrl.text.trim(),
          message: _androidMessage.text.trim(),
        ),
        ios: AdminAppUpdatePlatform(
          latestVersion: _iosLatest.text.trim(),
          minVersion: _iosMin.text.trim(),
          storeUrl: _iosStoreUrl.text.trim(),
          message: _iosMessage.text.trim(),
        ),
      );
      if (!mounted) return;
      setState(() => _saving = false);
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
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('App Update'),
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
                            _buildPlatformCard(
                              icon: Icons.android_rounded,
                              title: 'Android',
                              latestCtrl: _androidLatest,
                              minCtrl: _androidMin,
                              storeUrlCtrl: _androidStoreUrl,
                              messageCtrl: _androidMessage,
                              storeUrlHint: 'https://play.google.com/store/apps/details?id=...',
                            ),
                            const SizedBox(height: AdminSpace.lg),
                            _buildPlatformCard(
                              icon: Icons.apple_rounded,
                              title: 'iOS',
                              latestCtrl: _iosLatest,
                              minCtrl: _iosMin,
                              storeUrlCtrl: _iosStoreUrl,
                              messageCtrl: _iosMessage,
                              storeUrlHint: 'https://apps.apple.com/app/id...',
                            ),
                            if (_canWrite) ...[
                              const SizedBox(height: AdminSpace.lg),
                              SizedBox(
                                width: double.infinity,
                                height: 46,
                                child: ElevatedButton(
                                  onPressed: _saving ? null : _save,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: kAdminPrimary,
                                    foregroundColor: Colors.white,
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
                    ),
    );
  }

  Widget _buildPlatformCard({
    required IconData icon,
    required String title,
    required TextEditingController latestCtrl,
    required TextEditingController minCtrl,
    required TextEditingController storeUrlCtrl,
    required TextEditingController messageCtrl,
    required String storeUrlHint,
  }) {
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
                child: Icon(icon, color: kAdminPrimary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AdminFieldLabel(
            label: 'Latest Version *',
            child: TextField(
              controller: latestCtrl,
              enabled: _canWrite,
              style: AdminText.body,
              decoration: adminInputDecoration('e.g. 1.2.0'),
            ),
          ),
          const SizedBox(height: 4),
          Text('The newest published build.', style: AdminText.caption),
          const SizedBox(height: AdminSpace.md),
          AdminFieldLabel(
            label: 'Minimum Supported Version *',
            child: TextField(
              controller: minCtrl,
              enabled: _canWrite,
              style: AdminText.body,
              decoration: adminInputDecoration('e.g. 1.0.0'),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Users below this version are forced to update and can\'t use the app '
            'until they do. Users at/above this but below Latest Version just see a '
            'dismissible reminder. Set equal to Latest Version to force everyone '
            'onto it immediately.',
            style: AdminText.caption,
          ),
          const SizedBox(height: AdminSpace.md),
          AdminFieldLabel(
            label: 'Store URL *',
            child: TextField(
              controller: storeUrlCtrl,
              enabled: _canWrite,
              style: AdminText.body,
              decoration: adminInputDecoration(storeUrlHint),
            ),
          ),
          const SizedBox(height: AdminSpace.md),
          AdminFieldLabel(
            label: 'Update Message (optional)',
            child: TextField(
              controller: messageCtrl,
              enabled: _canWrite,
              maxLines: 3,
              style: AdminText.body,
              decoration: adminInputDecoration('Shown on the update prompt. Leave blank for a default message.'),
            ),
          ),
        ],
      ),
    );
  }
}
