import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart' show kInk, kCardBorder, kEyebrow;
import '../models/admin_models.dart';
import 'admin_ui.dart';

/// Single-select Area picker — a flat bottom-sheet list (areas aren't
/// hierarchical, unlike categories, so no drill-down tree is needed). Used
/// wherever a form takes one optional Area (extra charges, delivery type
/// tiers, preorder "location" rules, and the service-area pincode form).
/// Returns `null` if dismissed without a change, or the chosen
/// [AdminAreaOption] — pass `null` as a list item's tap target isn't
/// possible here, so callers offering "no area" clear the field with their
/// own separate control (see the InkWell/clear-button field pattern this is
/// meant to sit behind).
Future<AdminAreaOption?> showAreaPicker(
  BuildContext context, {
  required List<AdminAreaOption> areas,
  int? selectedId,
  bool activeOnly = true,
  String title = 'Select Area',
}) {
  final visible = activeOnly ? areas.where((a) => a.active).toList() : areas;
  return showModalBottomSheet<AdminAreaOption>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AreaPickerSheet(
      areas: visible,
      title: title,
      selectedId: selectedId,
    ),
  );
}

/// Multi-select sibling of [showAreaPicker] — checkbox list, commits via a
/// persistent bottom "Done" button. Returns `null` if dismissed without
/// confirming, or a (possibly empty) list of the selected areas. Used by the
/// vendor form (a vendor can serve multiple areas) and the banners/roadblock
/// forms.
Future<List<AdminAreaOption>?> showMultiAreaPicker(
  BuildContext context, {
  required List<AdminAreaOption> areas,
  List<int> initialSelectedIds = const [],
  bool activeOnly = true,
  String title = 'Select Areas',
}) {
  final visible = activeOnly ? areas.where((a) => a.active).toList() : areas;
  return showModalBottomSheet<List<AdminAreaOption>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AreaPickerSheet(
      areas: visible,
      title: title,
      multiSelect: true,
      initialSelectedIds: initialSelectedIds,
    ),
  );
}

/// Self-contained single-select Area form field — the InkWell/Container +
/// clear-button pattern (mirrors the Category field on the Extra Charges
/// form) wrapped up so it doesn't need re-implementing on every form that
/// takes one optional Area (extra charges, delivery type tiers, preorder
/// "location" rules, the service-area pincode form). Wrap in an
/// [AdminFieldLabel] the same way a plain [TextFormField] would be.
class AdminAreaField extends StatelessWidget {
  final List<AdminAreaOption> areas;
  final bool loadingAreas;
  final int? selectedId;
  final String? selectedName;
  final bool enabled;
  final String emptyLabel;
  final String pickerTitle;
  final void Function(AdminAreaOption? area) onChanged;

  const AdminAreaField({
    super.key,
    required this.areas,
    required this.loadingAreas,
    required this.selectedId,
    required this.selectedName,
    required this.enabled,
    required this.onChanged,
    this.emptyLabel = 'All areas',
    this.pickerTitle = 'Select Area',
  });

  @override
  Widget build(BuildContext context) {
    final hasSelection = selectedId != null;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: (!enabled || loadingAreas)
          ? null
          : () async {
              final result = await showAreaPicker(
                context,
                areas: areas,
                selectedId: selectedId,
                title: pickerTitle,
              );
              if (result != null) onChanged(result);
            },
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kCardBorder),
        ),
        child: Row(
          children: [
            Icon(
              hasSelection ? Icons.map_rounded : Icons.map_outlined,
              size: 18,
              color: hasSelection ? kAdminPrimary : kEyebrow,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: loadingAreas
                  ? const Text('Loading areas…', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                  : Text(
                      hasSelection ? (selectedName ?? 'Area #$selectedId') : emptyLabel,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: hasSelection ? FontWeight.w700 : FontWeight.w500,
                        color: hasSelection ? kInk : kEyebrow,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
            if (hasSelection && enabled)
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onChanged(null),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 16, color: kEyebrow),
                ),
              )
            else
              const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
          ],
        ),
      ),
    );
  }
}

class _AreaPickerSheet extends StatefulWidget {
  final List<AdminAreaOption> areas;
  final String title;
  final bool multiSelect;
  final int? selectedId;
  final List<int> initialSelectedIds;

  const _AreaPickerSheet({
    required this.areas,
    required this.title,
    this.multiSelect = false,
    this.selectedId,
    this.initialSelectedIds = const [],
  });

  @override
  State<_AreaPickerSheet> createState() => _AreaPickerSheetState();
}

class _AreaPickerSheetState extends State<_AreaPickerSheet> {
  late final Set<int> _selected = {...widget.initialSelectedIds};

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: kCardBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: kEyebrow),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: widget.areas.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No areas found. Create one from Areas in the admin menu.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kEyebrow, fontSize: 13),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: widget.areas.length,
                        itemBuilder: (ctx, i) {
                          final area = widget.areas[i];
                          final isSelected = widget.multiSelect
                              ? _selected.contains(area.id)
                              : area.id == widget.selectedId;
                          return ListTile(
                            leading: widget.multiSelect
                                ? Checkbox(
                                    value: isSelected,
                                    activeColor: kAdminPrimary,
                                    onChanged: (_) => setState(() {
                                      if (isSelected) {
                                        _selected.remove(area.id);
                                      } else {
                                        _selected.add(area.id);
                                      }
                                    }),
                                  )
                                : Icon(
                                    isSelected
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_off,
                                    color: isSelected ? kAdminPrimary : kEyebrow,
                                  ),
                            title: Text(
                              area.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: kInk,
                              ),
                            ),
                            subtitle: (area.nameTe != null && area.nameTe!.trim().isNotEmpty)
                                ? Text(area.nameTe!, style: const TextStyle(fontSize: 11, color: kEyebrow))
                                : null,
                            onTap: widget.multiSelect
                                ? () => setState(() {
                                    if (isSelected) {
                                      _selected.remove(area.id);
                                    } else {
                                      _selected.add(area.id);
                                    }
                                  })
                                : () => Navigator.pop(context, area),
                          );
                        },
                      ),
              ),
              if (widget.multiSelect) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(
                        context,
                        widget.areas.where((a) => _selected.contains(a.id)).toList(),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kAdminPrimary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        _selected.isEmpty ? 'Select areas' : 'Done (${_selected.length} selected)',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
