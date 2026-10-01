import 'package:flutter/material.dart';
import '../../../data/api/api_service.dart';
import '../../../data/api/auth_storage.dart';
import '../../../data/models/area_model.dart';
import '../../../utils/theme/app_colors.dart';

/// Mandatory "which area do you want delivery to?" step — the backend hides
/// all catalog data (products/categories/vendors/banners) until an Area is
/// selected, so this screen gates entry to the rest of the app (see its
/// Splash-level usage) and is also reused for "change my area" from Profile.
///
/// [onDone] runs after the area is persisted locally (and, if the customer
/// is logged in, synced to their account) — it receives this screen's own
/// [BuildContext] so each call site can navigate however makes sense for it
/// (Splash replaces with Home/Login; "change area" just pops back).
///
/// [canCancel] shows a back button for the "change area" case; the
/// mandatory first-run gate (default) has nowhere to go back to.
class AreaSelectionScreen extends StatefulWidget {
  final void Function(BuildContext context) onDone;
  final bool canCancel;
  // The customer's currently-saved area, when the caller already knows it
  // (Profile's "change area" passes its already-fetched profile.areaId) —
  // pre-selects the matching radio instead of this screen always opening
  // with nothing picked, even when the customer already has an area saved.
  final int? initialAreaId;

  const AreaSelectionScreen({
    Key? key,
    required this.onDone,
    this.canCancel = false,
    this.initialAreaId,
  }) : super(key: key);

  @override
  State<AreaSelectionScreen> createState() => _AreaSelectionScreenState();
}

class _AreaSelectionScreenState extends State<AreaSelectionScreen> {
  List<AreaModel> _areas = [];
  int? _selectedAreaId;
  bool _loading = true;
  bool _submitting = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _initSelection();
    _loadAreas();
  }

  // Falls back to the locally-cached area (set by a previous run of this
  // same screen — see setSelectedAreaId) when the caller didn't already
  // know one, so a returning customer never sees a blank picker for an area
  // they've already chosen.
  Future<void> _initSelection() async {
    if (widget.initialAreaId != null) {
      setState(() => _selectedAreaId = widget.initialAreaId);
      return;
    }
    final cached = await ApiService().getSelectedAreaId();
    if (!mounted || cached == null) return;
    setState(() => _selectedAreaId = cached);
  }

  Future<void> _loadAreas() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final areas = await ApiService().getAreas();
      if (!mounted) return;
      setState(() {
        _areas = areas;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Could not load areas. Please check your connection and try again.';
      });
    }
  }

  Future<void> _confirm() async {
    final areaId = _selectedAreaId;
    if (areaId == null) return;
    setState(() => _submitting = true);

    await ApiService().setSelectedAreaId(areaId);

    // The account-level sync doesn't block navigation on failure — local
    // storage already has the pick, which is what every catalog call on
    // THIS device reads — but a failure here must not be silent: the admin
    // dashboard, order routing and every other server-side area decision
    // read the account's own AreaId, not this device's cache, so a swallowed
    // failure here used to mean the customer saw "Podili" everywhere in the
    // app while their actual account silently stayed on whatever area it
    // had before, with no indication anything went wrong. One quick retry
    // absorbs a transient blip; only a second failure surfaces a warning.
    final customerId = await AuthStorage.instance.getCustomerId();
    var synced = customerId == null; // nothing to sync for a guest
    if (customerId != null) {
      synced = await _trySyncArea(customerId, areaId);
      if (!synced) {
        await Future.delayed(const Duration(milliseconds: 600));
        synced = await _trySyncArea(customerId, areaId);
      }
    }

    if (!mounted) return;
    setState(() => _submitting = false);
    if (!synced) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
          "Area saved on this device, but we couldn't update your account — "
          'check your connection. You can change it again from Profile.',
        ),
        backgroundColor: AppColors.errorColor,
        duration: Duration(seconds: 5),
      ));
    }
    widget.onDone(context);
  }

  Future<bool> _trySyncArea(int customerId, int areaId) async {
    try {
      await ApiService().updateCustomerArea(customerId, areaId);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      appBar: widget.canCancel
          ? AppBar(
              backgroundColor: AppColors.backgroundColor,
              elevation: 0,
              foregroundColor: AppColors.textColor,
              title: const Text('Change area'),
            )
          : null,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.canCancel) ...[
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
                      Icons.location_on_outlined,
                      size: 38,
                      color: AppColors.accentColor,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                const Text(
                  'Where should we deliver?',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textColor,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'We currently deliver only to a few areas — pick yours to see what\'s available.',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.secondaryTextColor,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 28),
              ],
              Expanded(child: _buildBody()),
              const SizedBox(height: 16),
              _PrimaryButton(
                label: 'Continue',
                loading: _submitting,
                onTap: _selectedAreaId == null ? null : _confirm,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, size: 40, color: AppColors.tertiaryTextColor),
            const SizedBox(height: 12),
            Text(
              _loadError!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: AppColors.secondaryTextColor),
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _loadAreas, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_areas.isEmpty) {
      return const Center(
        child: Text(
          'No delivery areas are available right now. Please check back later.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: AppColors.secondaryTextColor),
        ),
      );
    }
    return ListView.separated(
      itemCount: _areas.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final area = _areas[index];
        final selected = area.id == _selectedAreaId;
        return GestureDetector(
          onTap: () => setState(() => _selectedAreaId = area.id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.accentColor.withValues(alpha: 0.10)
                  : AppColors.surfaceColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppColors.accentColor : AppColors.borderColor,
                width: selected ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: selected ? AppColors.accentColor : AppColors.tertiaryTextColor,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    area.name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: selected ? AppColors.accentColor : AppColors.textColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onTap;

  const _PrimaryButton({
    Key? key,
    required this.label,
    required this.loading,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Opacity(
      opacity: loading || disabled ? 0.55 : 1.0,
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
