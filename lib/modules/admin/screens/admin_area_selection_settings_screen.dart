import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kPageBg, kEyebrow, kInk;
import '../models/admin_models.dart';
import '../widgets/admin_ui.dart';
import '../widgets/area_picker.dart';

/// Lets an admin control the customer-facing Area Selection screen (the
/// post-login "Darsi / Podili" picker) — whether it's shown at all, to
/// which customers, and what area is silently applied instead when it's
/// skipped. See AreaSelectionSettingsService / AreasController.Gate on the
/// API side.
class AdminAreaSelectionSettingsScreen extends StatefulWidget {
  const AdminAreaSelectionSettingsScreen({super.key});

  @override
  State<AdminAreaSelectionSettingsScreen> createState() =>
      _AdminAreaSelectionSettingsScreenState();
}

class _AdminAreaSelectionSettingsScreenState
    extends State<AdminAreaSelectionSettingsScreen> {
  final _api = AdminApiService();

  AdminAreaSelectionSettings? _settings;
  bool _enabled = true;
  int? _defaultAreaId;
  String? _defaultAreaName;
  bool _showToNewUsers = true;
  bool _showToExistingUsers = false;

  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _accessDenied = false;

  // Fail-closed: every write control stays disabled until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  @override
  void initState() {
    super.initState();
    _load();
    // Always the full list — this configures the platform-wide fallback
    // area applied to every customer who skips area selection, unrelated to
    // "which area does this record apply to", so it shouldn't be narrowed
    // by whatever the current admin happens to have selected right now.
    _api.getAreaOptions(respectAdminScope: false).then((areas) {
      if (mounted) setState(() { _areas = areas; _loadingAreas = false; });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
    _api.getMyPermissions().then((v) {
      if (mounted) setState(() => _canWrite = v['area_selection_settings']?.canWrite ?? false);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final s = await _api.getAreaSelectionSettings();
      if (!mounted) return;
      setState(() {
        _settings = s;
        _enabled = s.enabled;
        _defaultAreaId = s.defaultAreaId;
        _defaultAreaName = s.defaultAreaName;
        _showToNewUsers = s.showToNewUsers;
        _showToExistingUsers = s.showToExistingUsers;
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

  bool get _dirty {
    final s = _settings;
    if (s == null) return false;
    return s.enabled != _enabled ||
        s.defaultAreaId != _defaultAreaId ||
        s.showToNewUsers != _showToNewUsers ||
        s.showToExistingUsers != _showToExistingUsers;
  }

  Future<void> _save() async {
    if (_enabled && !_showToNewUsers && !_showToExistingUsers) {
      _showSnack(
        'Turn on "Show to new users" or "Show to existing users" — or turn Enabled off instead.',
        danger: true,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final updated = await _api.updateAreaSelectionSettings(
        enabled: _enabled,
        defaultAreaId: _defaultAreaId,
        showToNewUsers: _showToNewUsers,
        showToExistingUsers: _showToExistingUsers,
      );
      if (!mounted) return;
      setState(() {
        _settings = updated;
        _defaultAreaName = updated.defaultAreaName;
        _saving = false;
      });
      _showSnack('Area selection settings updated');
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

  Widget _switchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
              const SizedBox(height: 2),
              Text(subtitle, style: AdminText.body.copyWith(color: kEyebrow)),
            ],
          ),
        ),
        Switch.adaptive(
          value: value,
          activeThumbColor: kAdminPrimary,
          onChanged: _canWrite ? onChanged : null,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBg,
      appBar: adminAppBar('Area Selection Screen'),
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
                                      child: const Icon(Icons.map_rounded, color: kAdminPrimary, size: 20),
                                    ),
                                    const SizedBox(width: 12),
                                    const Expanded(
                                      child: Text(
                                        'Post-login area picker',
                                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Controls the "choose your area" screen customers see after signing in. '
                                  'When it\'s skipped for someone, whatever area they already have on their '
                                  'account is kept — the default below only applies to someone with no area '
                                  'of their own yet (a new signup or a guest).',
                                  style: AdminText.body.copyWith(color: kEyebrow),
                                ),
                                const SizedBox(height: 16),
                                _switchRow(
                                  title: 'Enabled',
                                  subtitle: 'Master switch. Off = never shown to anyone; everyone silently gets the default area (or their own, if they already have one).',
                                  value: _enabled,
                                  onChanged: (v) => setState(() => _enabled = v),
                                ),
                                const SizedBox(height: 14),
                                AdminFieldLabel(
                                  label: 'Default area',
                                  child: AdminAreaField(
                                    areas: _areas,
                                    loadingAreas: _loadingAreas,
                                    selectedId: _defaultAreaId,
                                    selectedName: _defaultAreaName,
                                    enabled: _canWrite,
                                    emptyLabel: 'None set',
                                    pickerTitle: 'Select Default Area',
                                    onChanged: (area) => setState(() {
                                      _defaultAreaId = area?.id;
                                      _defaultAreaName = area?.name;
                                    }),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Applied to a new signup or guest whenever the screen is skipped for them.',
                                  style: AdminText.body.copyWith(color: kEyebrow, fontSize: 11.5),
                                ),
                                if (_enabled) ...[
                                  const SizedBox(height: 18),
                                  const Divider(height: 1),
                                  const SizedBox(height: 18),
                                  _switchRow(
                                    title: 'Show to new users',
                                    subtitle: 'A customer or guest with no area of their own yet.',
                                    value: _showToNewUsers,
                                    onChanged: (v) => setState(() => _showToNewUsers = v),
                                  ),
                                  const SizedBox(height: 14),
                                  _switchRow(
                                    title: 'Show to existing users',
                                    subtitle: 'A customer who already picked an area before (e.g. reinstalling on a new device). Their own area is always kept either way — this only controls whether they\'re shown the picker again or it\'s applied silently.',
                                    value: _showToExistingUsers,
                                    onChanged: (v) => setState(() => _showToExistingUsers = v),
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
                                onPressed: (_saving || !_dirty) ? null : _save,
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
