import 'package:flutter/material.dart';
import '../../../data/api/admin_api_service.dart';
import '../../home/screens/home_screen.dart' show kMuted;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/admin_ui.dart';
import 'admin_main_screen.dart';

/// Required gate between Profile's "Admin Dashboard" row and [AdminMainScreen]
/// — the team lead wants area selection to happen once, globally, here,
/// instead of every admin form having its own separate area picker. Always
/// starts fully-checked and is never persisted (see [AdminAreaScope]): this
/// screen re-prompts every single time an admin enters via Profile, on
/// purpose.
class AdminAreaGateScreen extends StatefulWidget {
  const AdminAreaGateScreen({super.key});

  @override
  State<AdminAreaGateScreen> createState() => _AdminAreaGateScreenState();
}

class _AdminAreaGateScreenState extends State<AdminAreaGateScreen> {
  final _api = AdminApiService();

  List<AdminAreaOption> _areas = [];
  final Set<int> _selected = {};
  bool _loading = true;
  String? _error;
  // Non-null when the caller's own role is tenant-locked to one Area (see
  // AdminRolesController.IsAreaAllowedAsync on the backend) — the picker
  // becomes read-only and shows only this one Area, since there is nothing
  // else for them to choose.
  int? _lockedAreaId;
  String? _lockedAreaName;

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
      final role = await _api.getMyRole();
      if (role?.areaId != null) {
        if (!mounted) return;
        setState(() {
          _lockedAreaId = role!.areaId;
          _lockedAreaName = role.areaName ?? 'your area';
          _selected
            ..clear()
            ..add(_lockedAreaId!);
          _loading = false;
        });
        return;
      }

      // Always the full list — this screen is what SETS AdminAreaScope, so
      // narrowing it by that same scope would make it impossible to ever
      // broaden the selection back out again after the first pick.
      final areas = await _api.getAreaOptions(respectAdminScope: false);
      if (!mounted) return;
      setState(() {
        _areas = areas;
        // Default: every area selected.
        _selected
          ..clear()
          ..addAll(areas.map((a) => a.id));
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  bool get _allSelected => _areas.isNotEmpty && _selected.length == _areas.length;

  void _toggleAll(bool value) {
    setState(() {
      if (value) {
        _selected
          ..clear()
          ..addAll(_areas.map((a) => a.id));
      } else {
        _selected.clear();
      }
    });
  }

  void _toggleOne(int areaId) {
    setState(() {
      if (_selected.contains(areaId)) {
        _selected.remove(areaId);
      } else {
        _selected.add(areaId);
      }
    });
  }

  bool get _locked => _lockedAreaId != null;

  void _continue() {
    AdminAreaScope.selectedAreaIds = _locked
        ? [_lockedAreaId!]
        : (_allSelected ? null : _selected.toList());
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const AdminMainScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = !_loading && _error == null;
    return Scaffold(
      backgroundColor: kAdminPageBg,
      appBar: adminAppBar('Select Areas'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kAdminPrimary))
          : _error != null
              ? AdminErrorState(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.lg, AdminSpace.lg, AdminSpace.xxl),
                  children: [
                    Text(
                      _locked ? 'Your area' : 'Dashboard scope',
                      style: AdminText.sectionLabel,
                    ),
                    const SizedBox(height: AdminSpace.xs),
                    Text(
                      _locked
                          ? 'Your role is restricted to this area — orders, transactions, products, '
                              'categories, vendors, banners, charges, roadblocks and customers will all '
                              'only show $_lockedAreaName. Contact a Super Admin to change this.'
                          : 'Choose which area(s) to show data for — orders, transactions, products, '
                              'categories, vendors, banners, charges, roadblocks and customers will all '
                              'be scoped to your pick.',
                      style: AdminText.subtitle,
                    ),
                    const SizedBox(height: AdminSpace.lg),
                    AdminGroupedList(
                      children: _locked
                          ? [
                              _AreaRow(
                                icon: Icons.lock_outline_rounded,
                                title: _lockedAreaName!,
                                subtitle: 'Locked to your role',
                                selected: true,
                                onTap: () {},
                              ),
                            ]
                          : [
                              _AreaRow(
                                icon: Icons.select_all_rounded,
                                title: 'All areas',
                                subtitle: '${_areas.length} area${_areas.length == 1 ? '' : 's'} total',
                                selected: _allSelected,
                                onTap: () => _toggleAll(!_allSelected),
                              ),
                              for (final area in _areas)
                                _AreaRow(
                                  icon: Icons.location_on_rounded,
                                  title: area.name,
                                  subtitle: (area.nameTe != null &&
                                          area.nameTe!.trim().isNotEmpty &&
                                          area.nameTe!.trim().toLowerCase() != area.name.trim().toLowerCase())
                                      ? area.nameTe
                                      : null,
                                  selected: _selected.contains(area.id),
                                  onTap: () => _toggleOne(area.id),
                                ),
                              if (_areas.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: AdminSpace.xxl),
                                  child: AdminEmptyState(icon: Icons.map_outlined, title: 'No areas configured'),
                                ),
                            ],
                    ),
                  ],
                ),
      bottomNavigationBar: ready
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AdminSpace.lg, AdminSpace.sm, AdminSpace.lg, AdminSpace.sm),
                child: AdminFilledButton(
                  label: _locked
                      ? 'Continue — $_lockedAreaName'
                      : (_allSelected
                          ? 'Continue — All areas'
                          : 'Continue — ${_selected.length} area${_selected.length == 1 ? '' : 's'}'),
                  onPressed: _selected.isEmpty ? null : _continue,
                ),
              ),
            )
          : null,
    );
  }
}

/// One selectable row inside the gate's [AdminGroupedList] — an
/// [AdminThumb]-style leading icon, title/subtitle, and a trailing check
/// circle that fills solid when selected. The whole row is the tap target,
/// matching this module's "one primary action per row" convention.
class _AreaRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _AreaRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? kAdminPrimarySoft.withValues(alpha: 0.5) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AdminSpace.lg, vertical: AdminSpace.md),
          child: Row(
            children: [
              AdminThumb(url: null, size: 42, fallbackIcon: icon),
              const SizedBox(width: AdminSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AdminText.title),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: AdminText.caption.copyWith(color: kMuted)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AdminSpace.sm),
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? kAdminPrimary : Colors.transparent,
                  border: Border.all(color: selected ? kAdminPrimary : kMuted.withValues(alpha: 0.4), width: 1.6),
                ),
                child: selected ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
