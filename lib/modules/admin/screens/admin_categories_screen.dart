import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/api/admin_api_service.dart';
import '../../../data/home_refresh_signal.dart';
import '../../home/screens/home_screen.dart' show kInk, kCardBorder, kEyebrow;
import '../models/admin_models.dart';
import '../services/admin_area_scope.dart';
import '../widgets/area_picker.dart' show showMultiAreaPicker;
import '../widgets/html_editable_field.dart';
import '../widgets/admin_ui.dart';

/// Result of [showCategoryPicker]. `id == null` means "Top Level" (no parent)
/// — only returned when the picker was opened with `allowTopLevel: true`.
class CategoryPickResult {
  final int? id;
  final String name;
  const CategoryPickResult({this.id, required this.name});
}

Map<int?, List<AdminCategory>> groupByParent(List<AdminCategory> all) {
  final map = <int?, List<AdminCategory>>{};
  for (final c in all) {
    map.putIfAbsent(c.parentId, () => []).add(c);
  }
  return map;
}

/// Every category id in [id]'s subtree (including [id] itself) — used to stop
/// a category from being re-parented under one of its own descendants.
Set<int> _subtreeIds(int id, Map<int?, List<AdminCategory>> byParent) {
  final result = <int>{};
  final stack = [id];
  while (stack.isNotEmpty) {
    final cur = stack.removeLast();
    if (!result.add(cur)) continue;
    for (final child in byParent[cur] ?? const []) {
      stack.add(child.id);
    }
  }
  return result;
}

/// Root-first ancestor path for [id] (not including [id] itself) — used to
/// pre-drill a picker sheet down to wherever a currently-assigned category
/// actually lives, instead of opening at the root where it just looks like
/// nothing is selected.
List<AdminCategory> _ancestorPath(int id, Map<int, AdminCategory> byId) {
  final path = <AdminCategory>[];
  var current = byId[id];
  while (current?.parentId != null) {
    final parent = byId[current!.parentId!];
    if (parent == null) break;
    path.add(parent);
    current = parent;
  }
  return path.reversed.toList();
}

/// Modal drill-down category picker. Returns a [CategoryPickResult], or null
/// if dismissed without a selection. Pass `allowTopLevel: true` to also offer
/// a "Top Level (no parent)" option (result.id == null).
///
/// [activeOnly] (default true) hides inactive categories. This matters more
/// than it looks: several category names are duplicated across an active
/// branch and a long-dead/legacy one (e.g. a standalone top-level "Fruits &
/// Vegetables" alongside the real one nested under Food Store) — an inactive
/// duplicate sitting in the same flat list as the real one, with no visual
/// difference, is exactly how a product ends up tagged to a category that's
/// hidden from customers. Pass false only for screens that must manage
/// inactive categories directly (the main Categories browser itself).
/// [selectedId], when given, pre-drills the sheet down to wherever that
/// category actually lives (via its ancestor chain) and highlights it —
/// without this, opening the picker to *change* an already-assigned category
/// starts at the root and looks like nothing is selected, even though one is.
Future<CategoryPickResult?> showCategoryPicker(
  BuildContext context, {
  required List<AdminCategory> categories,
  int? excludeId,
  int? selectedId,
  bool allowTopLevel = false,
  bool activeOnly = true,
  String title = 'Select Category',
  bool preferTelugu = false,
}) {
  final visible = activeOnly
      ? categories.where((c) => c.active).toList()
      : categories;
  final byParent = groupByParent(visible);
  final excluded = excludeId == null
      ? <int>{}
      : _subtreeIds(excludeId, byParent);
  final byId = {for (final c in visible) c.id: c};
  return showModalBottomSheet<CategoryPickResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CategoryPickerSheet(
      byParent: byParent,
      excluded: excluded,
      allowTopLevel: allowTopLevel,
      title: title,
      preferTelugu: preferTelugu,
      selectedId: selectedId,
      initialStack: selectedId == null ? const [] : _ancestorPath(selectedId, byId),
    ),
  );
}

class _CategoryPickerSheet extends StatefulWidget {
  final Map<int?, List<AdminCategory>> byParent;
  final Set<int> excluded;
  final bool allowTopLevel;
  final String title;
  final bool preferTelugu;
  final int? selectedId;
  final List<AdminCategory> initialStack;
  const _CategoryPickerSheet({
    required this.byParent,
    required this.excluded,
    required this.allowTopLevel,
    required this.title,
    this.preferTelugu = false,
    this.selectedId,
    this.initialStack = const [],
  });

  @override
  State<_CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends State<_CategoryPickerSheet> {
  late final List<AdminCategory> _stack = List.of(widget.initialStack);

  List<AdminCategory> get _level {
    final parentId = _stack.isEmpty ? null : _stack.last.id;
    final kids = widget.byParent[parentId] ?? const [];
    return kids.where((c) => !widget.excluded.contains(c.id)).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  bool _hasChildren(AdminCategory c) => (widget.byParent[c.id] ?? const []).any(
    (k) => !widget.excluded.contains(k.id),
  );

  bool _hasRealTelugu(AdminCategory c) =>
      widget.preferTelugu &&
      c.nameTe != null &&
      c.nameTe!.trim().isNotEmpty &&
      c.nameTe!.trim().toLowerCase() != c.name.trim().toLowerCase();

  String _displayName(AdminCategory c) =>
      _hasRealTelugu(c) ? c.nameTe! : c.name;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.92,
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
                    if (_stack.isNotEmpty)
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: kAdminPrimary,
                        ),
                        onPressed: () => setState(() => _stack.removeLast()),
                      ),
                    Expanded(
                      child: Text(
                        _stack.isEmpty
                            ? widget.title
                            : _displayName(_stack.last),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: kEyebrow),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              if (_stack.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(
                        context,
                        CategoryPickResult(
                          id: _stack.last.id,
                          name: _stack.last.name,
                        ),
                      ),
                      icon: const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      label: Text(
                        'Use "${_displayName(_stack.last)}"',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAdminPrimary,
                        side: const BorderSide(color: kAdminPrimary),
                      ),
                    ),
                  ),
                ),
              if (_stack.isEmpty && widget.allowTopLevel)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(
                        context,
                        const CategoryPickResult(id: null, name: 'Top Level'),
                      ),
                      icon: const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      label: const Text(
                        'Top Level (no parent)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAdminPrimary,
                        side: const BorderSide(color: kAdminPrimary),
                      ),
                    ),
                  ),
                ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: _level.length,
                  itemBuilder: (ctx, i) {
                    final cat = _level[i];
                    final hasChildren = _hasChildren(cat);
                    final hasRealTelugu = _hasRealTelugu(cat);
                    final isSelected = cat.id == widget.selectedId;
                    final subtitleText = hasRealTelugu
                        ? (cat.parentName != null
                              ? '${cat.name} · in ${cat.parentName}'
                              : cat.name)
                        : (cat.parentName != null
                              ? 'in ${cat.parentName}'
                              : null);
                    return Container(
                      color: isSelected ? kAdminPrimarySoft : null,
                      child: ListTile(
                        leading: CategoryThumb(
                          url: cat.logoUrl,
                          size: 36,
                          accentColor: avatarColorFor(cat.name),
                        ),
                        title: Text(
                          _displayName(cat),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isSelected ? kAdminPrimary : kInk,
                          ),
                        ),
                        subtitle: subtitleText != null
                            ? Text(
                                subtitleText,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: kEyebrow,
                                ),
                              )
                            : null,
                        trailing: isSelected
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.check_circle_rounded, color: kAdminPrimary, size: 20),
                                  if (hasChildren) ...[
                                    const SizedBox(width: 6),
                                    const Icon(Icons.chevron_right_rounded, color: kEyebrow),
                                  ],
                                ],
                              )
                            : hasChildren
                            ? const Icon(
                                Icons.chevron_right_rounded,
                                color: kEyebrow,
                              )
                            : const Icon(
                                Icons.check_circle_outline_rounded,
                                color: kAdminPrimary,
                              ),
                        onTap: () {
                          if (hasChildren) {
                            setState(() => _stack.add(cat));
                          } else {
                            Navigator.pop(
                              context,
                              CategoryPickResult(id: cat.id, name: cat.name),
                            );
                          }
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Multi-select sibling of [showCategoryPicker] — same drill-down tree, but
/// tapping a row toggles it into a running selection (shown via a checkbox)
/// instead of immediately closing the sheet. A persistent bottom bar commits
/// the selection. Returns `null` if dismissed without confirming, or a
/// (possibly empty, if "Done" was tapped with nothing picked) list of
/// [CategoryPickResult] otherwise. Deliberately a separate function rather
/// than a mode flag on [showCategoryPicker] — that one has 5 other call
/// sites that only ever want a single tap-and-close result.
///
/// Pass [initialSelected] (whatever the field currently shows) when
/// reopening the picker to adjust an existing selection — without it, every
/// open starts from a blank slate and re-tapping the field after already
/// picking some categories throws that pick away.
Future<List<CategoryPickResult>?> showMultiCategoryPicker(
  BuildContext context, {
  required List<AdminCategory> categories,
  List<CategoryPickResult> initialSelected = const [],
  Set<int> excludeIds = const {},
  bool activeOnly = true,
  String title = 'Select Categories',
  bool preferTelugu = false,
}) {
  final visible = activeOnly
      ? categories.where((c) => c.active).toList()
      : categories;
  final byParent = groupByParent(visible);
  return showModalBottomSheet<List<CategoryPickResult>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MultiCategoryPickerSheet(
      byParent: byParent,
      title: title,
      preferTelugu: preferTelugu,
      initialSelected: initialSelected,
      excludeIds: excludeIds,
    ),
  );
}

class _MultiCategoryPickerSheet extends StatefulWidget {
  final Map<int?, List<AdminCategory>> byParent;
  final String title;
  final bool preferTelugu;
  final List<CategoryPickResult> initialSelected;
  final Set<int> excludeIds;
  const _MultiCategoryPickerSheet({
    required this.byParent,
    required this.title,
    this.preferTelugu = false,
    this.initialSelected = const [],
    this.excludeIds = const {},
  });

  @override
  State<_MultiCategoryPickerSheet> createState() => _MultiCategoryPickerSheetState();
}

class _MultiCategoryPickerSheetState extends State<_MultiCategoryPickerSheet> {
  final List<AdminCategory> _stack = [];
  // Selection persists across the whole tree, not just the current level —
  // an admin can drill into one branch, pick a category, back out, and pick
  // another from a sibling branch without losing the first pick. Seeded from
  // initialSelected so reopening the picker to adjust a prior pick doesn't
  // start blank.
  late final Map<int, String> _selected = {
    for (final r in widget.initialSelected)
      if (r.id != null) r.id!: r.name,
  };

  List<AdminCategory> get _level {
    final parentId = _stack.isEmpty ? null : _stack.last.id;
    final kids = widget.byParent[parentId] ?? const [];
    return kids.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  bool _hasChildren(AdminCategory c) => (widget.byParent[c.id] ?? const []).isNotEmpty;

  bool _hasRealTelugu(AdminCategory c) =>
      widget.preferTelugu &&
      c.nameTe != null &&
      c.nameTe!.trim().isNotEmpty &&
      c.nameTe!.trim().toLowerCase() != c.name.trim().toLowerCase();

  String _displayName(AdminCategory c) =>
      _hasRealTelugu(c) ? c.nameTe! : c.name;

  bool _isExcluded(AdminCategory cat) => widget.excludeIds.contains(cat.id);

  void _toggle(AdminCategory cat) {
    if (_isExcluded(cat)) return;
    setState(() {
      if (_selected.containsKey(cat.id)) {
        _selected.remove(cat.id);
      } else {
        _selected[cat.id] = cat.name;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.92,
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
                    if (_stack.isNotEmpty)
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: kAdminPrimary,
                        ),
                        onPressed: () => setState(() => _stack.removeLast()),
                      ),
                    Expanded(
                      child: Text(
                        _stack.isEmpty
                            ? widget.title
                            : _displayName(_stack.last),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: kEyebrow),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              if (_stack.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _isExcluded(_stack.last)
                          ? null
                          : () => _toggle(_stack.last),
                      icon: Icon(
                        _isExcluded(_stack.last)
                            ? Icons.check_box_rounded
                            : _selected.containsKey(_stack.last.id)
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                        size: 16,
                      ),
                      label: Text(
                        _isExcluded(_stack.last)
                            ? 'Already added "${_displayName(_stack.last)}"'
                            : _selected.containsKey(_stack.last.id)
                                ? 'Selected "${_displayName(_stack.last)}"'
                                : 'Select "${_displayName(_stack.last)}"',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAdminPrimary,
                        side: const BorderSide(color: kAdminPrimary),
                        disabledForegroundColor: kEyebrow,
                      ),
                    ),
                  ),
                ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: _level.length,
                  itemBuilder: (ctx, i) {
                    final cat = _level[i];
                    final hasChildren = _hasChildren(cat);
                    final hasRealTelugu = _hasRealTelugu(cat);
                    final isSelected = _selected.containsKey(cat.id);
                    final isExcluded = _isExcluded(cat);
                    final subtitleText = hasRealTelugu
                        ? (cat.parentName != null
                              ? '${cat.name} · in ${cat.parentName}'
                              : cat.name)
                        : (cat.parentName != null
                              ? 'in ${cat.parentName}'
                              : null);
                    return ListTile(
                      // Checkbox + thumbnail together — the image is what
                      // makes several similarly-named categories easy to
                      // tell apart at a glance while multi-selecting.
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: isExcluded ? true : isSelected,
                            activeColor: isExcluded ? kEyebrow : kAdminPrimary,
                            onChanged: isExcluded ? null : (_) => _toggle(cat),
                          ),
                          Opacity(
                            opacity: isExcluded ? 0.4 : 1,
                            child: CategoryThumb(
                              url: cat.logoUrl,
                              size: 36,
                              accentColor: avatarColorFor(cat.name),
                            ),
                          ),
                        ],
                      ),
                      title: Text(
                        _displayName(cat),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isExcluded ? kEyebrow : kInk,
                        ),
                      ),
                      subtitle: (subtitleText != null || isExcluded)
                          ? Text(
                              isExcluded
                                  ? 'Already added${subtitleText != null ? ' · $subtitleText' : ''}'
                                  : subtitleText!,
                              style: TextStyle(
                                fontSize: 11,
                                color: kEyebrow,
                                fontStyle: isExcluded ? FontStyle.italic : FontStyle.normal,
                              ),
                            )
                          : null,
                      trailing: hasChildren
                          ? IconButton(
                              icon: const Icon(
                                Icons.chevron_right_rounded,
                                color: kEyebrow,
                              ),
                              onPressed: () => setState(() => _stack.add(cat)),
                            )
                          : null,
                      onTap: () => _toggle(cat),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _selected.isEmpty
                        ? null
                        : () => Navigator.pop(
                            context,
                            _selected.entries
                                .map((e) => CategoryPickResult(id: e.key, name: e.value))
                                .toList(),
                          ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kAdminPrimary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: kAdminPrimary.withValues(alpha: 0.4),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      _selected.isEmpty ? 'Select categories' : 'Done (${_selected.length} selected)',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CategoryThumb extends StatelessWidget {
  final String? url;
  final double size;
  final Color? accentColor;
  const CategoryThumb({
    super.key,
    required this.url,
    this.size = 44,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final color = accentColor ?? kAdminPrimary;
    // A colored ring around the thumbnail — including real photos, not just
    // the icon fallback — so rows stay visually distinct even when several
    // categories happen to have similarly-toned photos (e.g. a run of gray
    // construction-material shots). The ring color is the one constant per
    // row no matter what the photo looks like.
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size),
        child: Container(
          color: color.withValues(alpha: 0.12),
          child: (url == null || url!.isEmpty)
              ? Icon(Icons.category_rounded, size: size * 0.42, color: color)
              : Image.network(
                  url!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.category_rounded,
                    size: size * 0.42,
                    color: color,
                  ),
                  loadingBuilder: (ctx, child, progress) => progress == null
                      ? child
                      : Icon(
                          Icons.category_rounded,
                          size: size * 0.42,
                          color: color.withValues(alpha: 0.4),
                        ),
                ),
        ),
      ),
    );
  }
}

/// Small pill stat badge used in place of a plain caption line — icon +
/// number, tinted to a meaningful accent instead of flat gray text.
class _CountChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _CountChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Editable 1-based rank field shown on each category row in place of
/// up/down arrows — typing "1" on the 11th item pulls it straight to the
/// front instead of requiring ten separate taps (see
/// _AdminCategoriesScreenState._setPosition, which does the actual reflow).
class _PositionInput extends StatefulWidget {
  final int position;
  final ValueChanged<int> onSubmit;
  const _PositionInput({super.key, required this.position, required this.onSubmit});

  @override
  State<_PositionInput> createState() => _PositionInputState();
}

class _PositionInputState extends State<_PositionInput> {
  late final TextEditingController _controller = TextEditingController(text: '${widget.position}');
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(covariant _PositionInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A sibling's edit can shift this row's rank without this field itself
    // being touched — resync the displayed number, but never while the
    // admin has it focused (would clobber whatever they're mid-typing).
    if (widget.position != oldWidget.position && !_focusNode.hasFocus) {
      _controller.text = '${widget.position}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1 || parsed == widget.position) {
      _controller.text = '${widget.position}';
      return;
    }
    widget.onSubmit(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 34,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kAdminPrimary),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          filled: true,
          fillColor: kAdminPrimarySoft,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
        ),
        onSubmitted: (_) => _focusNode.unfocus(),
      ),
    );
  }
}

class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  final _api = AdminApiService();
  List<AdminCategory> _categories = [];
  Map<int?, List<AdminCategory>> _byParent = {};
  bool _loading = true;
  String? _error;
  bool _accessDenied = false;

  final List<AdminCategory> _stack = [];

  // Fail-closed: Add/Edit/Delete affordances stay hidden until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  // For the area-override picker — every category row shares this one list
  // rather than each fetching it independently.
  List<AdminAreaOption> _allAreas = [];

  @override
  void initState() {
    super.initState();
    _load();
    _api
        .getMyPermissions()
        .then((v) {
          if (mounted)
            setState(
              () => _canWrite = v['global_categories']?.canWrite ?? false,
            );
        })
        .catchError((_) {});
    _api
        .getAreaOptions()
        .then((v) {
          if (mounted) setState(() => _allAreas = v);
        })
        .catchError((_) {});
  }

  Future<void> _editCategoryAreas(AdminCategory cat) async {
    final result = await showMultiAreaPicker(
      context,
      areas: _allAreas,
      initialSelectedIds: cat.areas.map((a) => a.id).toList(),
      title: 'Areas for "${cat.name}"',
    );
    if (result == null || !mounted) return;
    try {
      final updated = await _api.setCategoryAreas(
        cat.id,
        result.map((a) => a.id).toList(),
      );
      if (!mounted) return;
      setState(() => cat.areas = updated);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessDenied = false;
    });
    try {
      final categories = await _api.getCategories(areaIds: AdminAreaScope.selectedAreaIds);
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _byParent = groupByParent(categories);
        // Re-sync the breadcrumb stack with fresh data (ids may have been renamed).
        for (var i = 0; i < _stack.length; i++) {
          final fresh = categories.where((c) => c.id == _stack[i].id).toList();
          if (fresh.isEmpty) {
            _stack.removeRange(i, _stack.length);
            break;
          }
          _stack[i] = fresh.first;
        }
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

  // Sorted by Position — the same field the storefront uses to order these
  // sub-categories under their main category (see CategoryController.Browse
  // / ShopCategoryController on the backend). Name is only a tiebreak for
  // categories that haven't been explicitly reordered yet (they all default
  // to the same position).
  List<AdminCategory> get _currentChildren {
    final parentId = _stack.isEmpty ? null : _stack.last.id;
    final kids = _byParent[parentId] ?? const [];
    return [...kids]..sort((a, b) {
      final byPosition = a.position.compareTo(b.position);
      return byPosition != 0 ? byPosition : a.name.compareTo(b.name);
    });
  }

  bool _hasChildren(AdminCategory c) =>
      (_byParent[c.id] ?? const []).isNotEmpty;

  Future<void> _toggleActive(AdminCategory cat) async {
    final next = !cat.active;
    try {
      await _api.updateCategoryStatus(cat.id, next);
      HomeRefreshSignal.markDirty();
      if (!mounted) return;
      setState(() => cat.active = next);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  /// Moves [cat] to the given 1-based rank among its currently-visible
  /// siblings — e.g. typing "1" for the 11th item pulls it to the front and
  /// shifts everything between the old and new spot down/up by one, rather
  /// than requiring 10 individual up-taps. Renumbers every sibling to a
  /// clean sequential 0-based Position (also quietly fixes any legacy rows
  /// that all shared Position 0) and persists the whole set in one call.
  Future<void> _setPosition(AdminCategory cat, int oneBasedRank) async {
    final list = _currentChildren;
    final oldIndex = list.indexWhere((c) => c.id == cat.id);
    if (oldIndex < 0) return;
    final newIndex = (oneBasedRank - 1).clamp(0, list.length - 1);
    if (newIndex == oldIndex) return;

    final oldPositions = {for (final c in list) c.id: c.position};
    final reordered = [...list];
    reordered.insert(newIndex, reordered.removeAt(oldIndex));

    setState(() {
      for (var i = 0; i < reordered.length; i++) {
        reordered[i].position = i;
      }
    });
    try {
      await _api.reorderCategories([
        for (final c in reordered) (id: c.id, position: c.position),
      ]);
      HomeRefreshSignal.markDirty();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        for (final c in reordered) {
          c.position = oldPositions[c.id]!;
        }
      });
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _deleteCategory(AdminCategory cat) async {
    final hasKids = _hasChildren(cat);
    final confirmed = await showAdminConfirmDialog(
      context,
      title: 'Delete Category',
      message: hasKids
          ? 'Delete "${cat.name}"? Its sub-categories will move up to "${cat.name}"\'s parent.'
          : 'Delete "${cat.name}"?',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await _api.deleteCategory(cat.id);
      HomeRefreshSignal.markDirty();
      if (!mounted) return;
      _showSnack('Category deleted');
      _load();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _openAddEdit({AdminCategory? category, int? parentId}) async {
    final result = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => AdminAddEditCategoryScreen(
          category: category,
          allCategories: _categories,
          initialParentId: parentId,
        ),
      ),
    );
    if (result == true && mounted) {
      _load();
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? const Color(0xFFE85C4B) : kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final atTopLevel = _stack.isEmpty;
    return PopScope(
      canPop: atTopLevel,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !atTopLevel) setState(() => _stack.removeLast());
      },
      child: Scaffold(
        backgroundColor: kAdminPageBg,
        appBar: adminAppBar(
          atTopLevel ? 'Categories' : _stack.last.name,
          leading: atTopLevel
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, color: kInk),
                  onPressed: () => setState(() => _stack.removeLast()),
                ),
          actions: [
            if (_canWrite) ...[
              IconButton(
                icon: const Icon(
                  Icons.add_circle_rounded,
                  color: kAdminPrimary,
                  size: 26,
                ),
                onPressed: () =>
                    _openAddEdit(parentId: atTopLevel ? null : _stack.last.id),
              ),
              const SizedBox(width: 4),
            ],
          ],
        ),
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(color: kAdminPrimary),
              )
            : _accessDenied
            ? AdminAccessDeniedState(onRefresh: _load)
            : _error != null
            ? AdminErrorState(message: _error!, onRetry: _load)
            : Builder(builder: (context) {
                final children = _currentChildren;
                return RefreshIndicator(
                  color: kAdminPrimary,
                  onRefresh: _load,
                  child: children.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.only(top: 100),
                          children: [
                            AdminEmptyState(
                              icon: Icons.category_outlined,
                              title: atTopLevel
                                  ? 'No categories yet'
                                  : 'No sub-categories here yet',
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AdminSpace.lg,
                            AdminSpace.lg,
                            AdminSpace.lg,
                            100,
                          ),
                          itemCount: children.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: AdminSpace.md),
                          itemBuilder: (ctx, i) =>
                              _buildCategoryRow(children[i], index: i),
                        ),
                );
              }),
        floatingActionButton: !_canWrite
            ? null
            : FloatingActionButton.extended(
                onPressed: () =>
                    _openAddEdit(parentId: atTopLevel ? null : _stack.last.id),
                backgroundColor: kAdminPrimary,
                foregroundColor: Colors.white,
                elevation: 2,
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  atTopLevel ? 'Add Category' : 'Add Sub-category',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
      ),
    );
  }

  Widget _buildCategoryRow(AdminCategory cat, {required int index}) {
    final hasKids = _hasChildren(cat);
    return AdminCard(
      onTap: hasKids ? () => setState(() => _stack.add(cat)) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CategoryThumb(
                url: cat.logoUrl,
                size: 56,
                accentColor: avatarColorFor(cat.name),
              ),
              const SizedBox(width: AdminSpace.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.name,
                      style: AdminText.title.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: cat.active ? kInk : kEyebrow,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      cat.slug,
                      style: AdminText.caption.copyWith(
                        fontSize: 10.5,
                        color: kEyebrow.withValues(alpha: 0.75),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // Fixed-width slot regardless of hasKids, so every row's
              // trailing content lands in the exact same place — no
              // more rows shifting depending on whether a chevron shows.
              SizedBox(
                width: 20,
                child: hasKids
                    ? const Icon(
                        Icons.chevron_right_rounded,
                        color: kEyebrow,
                        size: 20,
                      )
                    : null,
              ),
            ],
          ),
          if (cat.description != null && cat.description!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              stripHtmlPreview(cat.description!),
              style: AdminText.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1, color: kCardBorder),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _CountChip(
                icon: Icons.inventory_2_outlined,
                label: '${cat.productCount} products',
                color: kAdminPrimary,
              ),
              if (hasKids)
                _CountChip(
                  icon: Icons.account_tree_outlined,
                  label:
                      '${(_byParent[cat.id] ?? const []).length} sub-categories',
                  color: kAdminSecondary,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _canWrite ? () => _toggleActive(cat) : null,
                child: StatusPill(
                  label: cat.active ? 'Active' : 'Inactive',
                  color: cat.active ? kSuccess : kEyebrow,
                ),
              ),
              const Spacer(),
              if (_canWrite) ...[
                _PositionInput(
                  key: ValueKey(cat.id),
                  position: index + 1,
                  onSubmit: (rank) => _setPosition(cat, rank),
                ),
                const SizedBox(width: 6),
                AdminIconAction(
                  icon: Icons.edit_outlined,
                  color: kAdminPrimary,
                  onTap: () => _openAddEdit(category: cat),
                ),
                AdminIconAction(
                  icon: Icons.delete_outline_rounded,
                  color: kDanger.withValues(alpha: 0.75),
                  onTap: () => _deleteCategory(cat),
                ),
              ],
            ],
          ),
          const Divider(height: 18, color: kCardBorder),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: cat.areas.isNotEmpty
                    ? Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final a in cat.areas) _CategoryAreaChip(a.name),
                        ],
                      )
                    : Text(
                        'Visible in every area',
                        style: AdminText.caption.copyWith(color: kEyebrow),
                      ),
              ),
              if (_canWrite)
                AdminIconAction(
                  icon: cat.areas.isNotEmpty ? Icons.edit_outlined : Icons.add_location_alt_outlined,
                  color: kAdminPrimary,
                  onTap: () => _editCategoryAreas(cat),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Small pill for one area override on a category row — same shape as
/// [_CountChip] but swapped to a location icon, so an override reads at a
/// glance instead of blending into plain text.
class _CategoryAreaChip extends StatelessWidget {
  final String name;
  const _CategoryAreaChip(this.name);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: kAdminPrimarySoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_on_rounded, size: 11, color: kAdminPrimary),
          const SizedBox(width: 3),
          Text(name, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: kAdminPrimary)),
        ],
      ),
    );
  }
}

class AdminAddEditCategoryScreen extends StatefulWidget {
  final AdminCategory? category;
  final List<AdminCategory> allCategories;
  final int? initialParentId;
  const AdminAddEditCategoryScreen({
    super.key,
    this.category,
    required this.allCategories,
    this.initialParentId,
  });

  @override
  State<AdminAddEditCategoryScreen> createState() =>
      _AdminAddEditCategoryScreenState();
}

class _AdminAddEditCategoryScreenState extends State<AdminAddEditCategoryScreen>
    with SingleTickerProviderStateMixin {
  final _api = AdminApiService();
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _slugCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _nameTeCtrl;
  late TextEditingController _descTeCtrl;
  late TabController _localeTabController;
  late bool _active;
  bool _slugEdited = false;
  bool _saving = false;
  String? _saveError;

  // Fail-closed: every write control stays disabled/hidden until the server
  // confirms write access — same convention used across the admin module.
  bool _canWrite = false;

  int? _parentId; // null = top level
  String? _parentName;

  List<AdminAreaOption> _areas = [];
  bool _loadingAreas = true;
  late List<int> _selectedAreaIds;

  File? _pickedLogo;
  String? _currentLogoUrl;
  bool _logoBusy = false;

  File? _pickedBanner;
  String? _currentBannerUrl;
  bool _bannerBusy = false;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _slugCtrl = TextEditingController(text: c?.slug ?? '');
    _descCtrl = TextEditingController(text: c?.description ?? '');
    _nameTeCtrl = TextEditingController(text: c?.nameTe ?? '');
    _descTeCtrl = TextEditingController(text: c?.descriptionTe ?? '');
    _localeTabController = TabController(length: 2, vsync: this)
      ..addListener(() => setState(() {}));
    _active = c?.active ?? true;
    if (c != null) _slugEdited = true;
    _nameCtrl.addListener(_autoSlug);

    _parentId = c?.parentId ?? widget.initialParentId;
    _parentName = c?.parentName;
    if (_parentName == null && _parentId != null) {
      final match = widget.allCategories
          .where((cat) => cat.id == _parentId)
          .toList();
      if (match.isNotEmpty) _parentName = match.first.name;
    }
    _currentLogoUrl = c?.logoUrl;
    _currentBannerUrl = c?.bannerUrl;

    // Editing keeps this category's own saved areas. A brand-new category
    // defaults to whichever area(s) the admin currently has selected
    // (AdminAreaScope) instead of silently applying to every area — so a
    // category created while "Podili" is selected is actually scoped to
    // Podili from the start, not left visible everywhere until someone
    // remembers to edit it afterward.
    _selectedAreaIds = c != null
        ? c.areas.map((a) => a.id).toList()
        : List<int>.from(AdminAreaScope.selectedAreaIds ?? const []);

    _api
        .getMyPermissions()
        .then((v) {
          if (mounted)
            setState(
              () => _canWrite = v['global_categories']?.canWrite ?? false,
            );
        })
        .catchError((_) {});
    _api.getAreaOptions().then((areas) {
      if (mounted) setState(() {
        // Merge in this category's own current areas (with their real
        // names) alongside the picker's scoped option list — otherwise
        // editing a category while the admin dashboard's area filter is
        // narrowed to a subset silently drops any area the category
        // already has outside that filter, and its chip falls back to a
        // generic "Area #<id>" placeholder instead of the real name. See
        // the matching fix in admin_vendors_screen.dart.
        final merged = {for (final a in areas) a.id: a};
        for (final a in c?.areas ?? const <AdminAreaOption>[]) {
          merged.putIfAbsent(a.id, () => a);
        }
        _areas = merged.values.toList();
        _loadingAreas = false;
      });
    }).catchError((_) {
      if (mounted) setState(() => _loadingAreas = false);
    });
  }

  // Parent category is a shared, locale-invariant selection — which parent
  // is chosen never changes with the tab. But the parent already carries its
  // own Telugu name, so purely for display, show that while the Telugu tab
  // is active instead of always showing English.
  String? get _displayParentName {
    if (_parentId == null || _localeTabController.index != 1)
      return _parentName;
    final match = widget.allCategories.where((c) => c.id == _parentId);
    final te = match.isEmpty ? null : match.first.nameTe;
    return (te != null && te.trim().isNotEmpty) ? te : _parentName;
  }

  void _autoSlug() {
    if (_slugEdited) return;
    _slugCtrl.text = _nameCtrl.text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _slugCtrl.dispose();
    _descCtrl.dispose();
    _nameTeCtrl.dispose();
    _descTeCtrl.dispose();
    _localeTabController.dispose();
    super.dispose();
  }

  Future<void> _pickParent() async {
    final result = await showCategoryPicker(
      context,
      categories: widget.allCategories,
      excludeId: widget.category?.id,
      allowTopLevel: true,
      title: 'Select Parent Category',
    );
    if (result == null) return;
    setState(() {
      _parentId = result.id;
      _parentName = result.id == null ? null : result.name;
    });
  }

  Future<void> _pickImage(bool isLogo) async {
    // Logos are small square icons, banners are wide promo strips — cap
    // dimensions to match so a full-resolution camera photo doesn't sail
    // through compression as a multi-MB upload for what's really a tiny image.
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: isLogo ? 800 : 1600,
      maxHeight: isLogo ? 800 : 600,
    );
    if (picked == null || !mounted) return;
    final file = File(picked.path);

    if (widget.category == null) {
      setState(() {
        if (isLogo) {
          _pickedLogo = file;
        } else {
          _pickedBanner = file;
        }
      });
      return;
    }

    setState(() => isLogo ? _logoBusy = true : _bannerBusy = true);
    try {
      final url = await _api.uploadCategoryImage(
        widget.category!.id,
        isLogo ? 'logo' : 'banner',
        file,
      );
      if (!mounted) return;
      setState(() {
        if (isLogo) {
          _currentLogoUrl = url;
          _logoBusy = false;
        } else {
          _currentBannerUrl = url;
          _bannerBusy = false;
        }
      });
      _snack('${isLogo ? 'Logo' : 'Banner'} updated');
    } catch (e) {
      if (!mounted) return;
      setState(() => isLogo ? _logoBusy = false : _bannerBusy = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _removeImage(bool isLogo) async {
    if (widget.category == null) {
      setState(() {
        if (isLogo) {
          _pickedLogo = null;
        } else {
          _pickedBanner = null;
        }
      });
      return;
    }

    setState(() => isLogo ? _logoBusy = true : _bannerBusy = true);
    try {
      await _api.deleteCategoryImage(
        widget.category!.id,
        isLogo ? 'logo' : 'banner',
      );
      if (!mounted) return;
      setState(() {
        if (isLogo) {
          _currentLogoUrl = null;
          _logoBusy = false;
        } else {
          _currentBannerUrl = null;
          _bannerBusy = false;
        }
      });
      _snack('${isLogo ? 'Logo' : 'Banner'} removed');
    } catch (e) {
      if (!mounted) return;
      setState(() => isLogo ? _logoBusy = false : _bannerBusy = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? kDanger : kAdminPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final isEdit = widget.category != null;
    final name = _nameCtrl.text.trim();
    final slug = _slugCtrl.text.trim();
    final description = _descCtrl.text.trim().isEmpty
        ? null
        : _descCtrl.text.trim();

    try {
      final AdminCategory result;
      final nameTe = _nameTeCtrl.text.trim();
      final descriptionTe = _descTeCtrl.text.trim();
      if (isEdit) {
        result = await _api.updateCategory(
          widget.category!.id,
          name: name,
          slug: slug,
          description: description,
          active: _active,
          parentId: _parentId,
          nameTe: nameTe,
          descriptionTe: descriptionTe,
          areaIds: _selectedAreaIds,
        );
      } else {
        result = await _api.createCategory(
          name: name,
          slug: slug,
          description: description,
          active: _active,
          parentId: _parentId,
          nameTe: nameTe.isEmpty ? null : nameTe,
          descriptionTe: descriptionTe.isEmpty ? null : descriptionTe,
          areaIds: _selectedAreaIds,
        );
        if (_pickedLogo != null) {
          try {
            await _api.uploadCategoryImage(result.id, 'logo', _pickedLogo!);
          } catch (_) {}
        }
        if (_pickedBanner != null) {
          try {
            await _api.uploadCategoryImage(result.id, 'banner', _pickedBanner!);
          } catch (_) {}
        }
      }
      HomeRefreshSignal.markDirty();
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      // Surfaces the server's 409 "slug already exists" message as-is.
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAdminPageBg,
      appBar: adminAppBar(
        widget.category == null ? 'Add Category' : 'Edit Category',
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            if (!_canWrite) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kAdminPrimarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.visibility_outlined,
                      size: 16,
                      color: kAdminPrimary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You have view-only access to Global Categories.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: kAdminPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_saveError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kDangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _saveError!,
                  style: const TextStyle(fontSize: 13, color: kDanger),
                ),
              ),
              const SizedBox(height: 14),
            ],
            AdminFieldLabel(
              label: 'Parent Category',
              child: AdminCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                // Also locked while saving — see the note on _save()'s
                // Navigator.pop for why (opening this picker mid-save would
                // let _save()'s pop close the picker instead of this form).
                onTap: (_canWrite && !_saving) ? _pickParent : null,
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: kAdminPrimarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.account_tree_outlined,
                        size: 17,
                        color: kAdminPrimary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _parentId == null
                            ? 'Top Level'
                            : (_displayParentName ?? '#$_parentId'),
                        style: AdminText.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: kEyebrow),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: AdminFieldLabel(
                    label: 'Logo',
                    child: _CategoryImageBox(
                      pickedFile: _pickedLogo,
                      imageUrl: _currentLogoUrl,
                      busy: _logoBusy,
                      onChange: !_canWrite ? null : () => _pickImage(true),
                      onRemove:
                          (!_canWrite ||
                              (_pickedLogo == null && _currentLogoUrl == null))
                          ? null
                          : () => _removeImage(true),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AdminFieldLabel(
                    label: 'Banner',
                    child: _CategoryImageBox(
                      pickedFile: _pickedBanner,
                      imageUrl: _currentBannerUrl,
                      busy: _bannerBusy,
                      onChange: !_canWrite ? null : () => _pickImage(false),
                      onRemove:
                          (!_canWrite ||
                              (_pickedBanner == null &&
                                  _currentBannerUrl == null))
                          ? null
                          : () => _removeImage(false),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Slug *',
              child: TextFormField(
                controller: _slugCtrl,
                enabled: _canWrite,
                onChanged: (_) => setState(() => _slugEdited = true),
                decoration: adminInputDecoration('e.g. food-groceries'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Slug is required' : null,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kCardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: TabBar(
                controller: _localeTabController,
                labelColor: kAdminPrimary,
                unselectedLabelColor: kEyebrow,
                indicatorColor: kAdminPrimary,
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                tabs: const [
                  Tab(text: 'English'),
                  Tab(text: 'తెలుగు'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_localeTabController.index == 0) ...[
              AdminFieldLabel(
                label: 'Category Name *',
                child: TextFormField(
                  controller: _nameCtrl,
                  enabled: _canWrite,
                  decoration: adminInputDecoration('e.g. Food & Groceries'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Name is required'
                      : null,
                ),
              ),
              const SizedBox(height: 14),
              AdminFieldLabel(
                label: 'Description',
                child: HtmlEditableField(
                  controller: _descCtrl,
                  hint: 'Short description…',
                  minLines: 2,
                  maxLines: 6,
                  enabled: _canWrite,
                ),
              ),
            ] else ...[
              /*Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: kAdminPrimarySoft, borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 15, color: kAdminPrimary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Optional — leave blank to show the English text to Telugu-locale customers',
                        style: TextStyle(fontSize: 11.5, color: kAdminPrimary),
                      ),
                    ),
                  ],
                ),
              ),*/
              AdminFieldLabel(
                label: 'Category Name (Telugu)',
                child: TextFormField(
                  controller: _nameTeCtrl,
                  enabled: _canWrite,
                  decoration: adminInputDecoration('తెలుగులో వర్గం పేరు'),
                ),
              ),
              const SizedBox(height: 14),
              AdminFieldLabel(
                label: 'Description (Telugu)',
                child: HtmlEditableField(
                  controller: _descTeCtrl,
                  hint: 'తెలుగులో చిన్న వివరణ',
                  minLines: 2,
                  maxLines: 6,
                  enabled: _canWrite,
                ),
              ),
            ],
            const SizedBox(height: 14),
            AdminFieldLabel(
              label: 'Restrict to Areas (optional)',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: (!_canWrite || _loadingAreas) ? null : () async {
                  final result = await showMultiAreaPicker(
                    context,
                    areas: _areas,
                    title: 'Restrict This Category to Areas',
                    initialSelectedIds: _selectedAreaIds,
                  );
                  if (result == null) return;
                  setState(() => _selectedAreaIds = result.map((a) => a.id).toList());
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kCardBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedAreaIds.isEmpty ? Icons.map_outlined : Icons.map_rounded,
                        size: 18,
                        color: _selectedAreaIds.isEmpty ? kEyebrow : kAdminPrimary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _loadingAreas
                            ? const Text('Loading areas…', style: TextStyle(fontSize: 13.5, color: kEyebrow))
                            : Text(
                                _selectedAreaIds.isEmpty
                                    ? 'No override — visible in every area'
                                    : '${_selectedAreaIds.length} area${_selectedAreaIds.length == 1 ? '' : 's'} only',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: _selectedAreaIds.isEmpty ? FontWeight.w500 : FontWeight.w700,
                                  color: _selectedAreaIds.isEmpty ? kEyebrow : kInk,
                                ),
                              ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 20, color: kEyebrow),
                    ],
                  ),
                ),
              ),
            ),
            if (_selectedAreaIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _selectedAreaIds.map((id) {
                  final match = _areas.where((a) => a.id == id);
                  final name = match.isEmpty ? 'Area #$id' : match.first.name;
                  return Chip(
                    label: Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    backgroundColor: kAdminPrimarySoft,
                    deleteIcon: _canWrite ? const Icon(Icons.close_rounded, size: 16) : null,
                    onDeleted: !_canWrite
                        ? null
                        : () => setState(() => _selectedAreaIds.remove(id)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide.none,
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 14),
            AdminCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Active', style: AdminText.title),
                  Switch.adaptive(
                    value: _active,
                    activeThumbColor: kAdminPrimary,
                    onChanged: !_canWrite
                        ? null
                        : (v) => setState(() => _active = v),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: !_canWrite
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: AdminFilledButton(
                  label: widget.category == null
                      ? 'Add Category'
                      : 'Save Changes',
                  onPressed: _save,
                  loading: _saving,
                ),
              ),
            ),
    );
  }
}

class _CategoryImageBox extends StatelessWidget {
  final File? pickedFile;
  final String? imageUrl;
  final bool busy;
  final VoidCallback? onChange;
  final VoidCallback? onRemove;

  const _CategoryImageBox({
    required this.pickedFile,
    required this.imageUrl,
    required this.busy,
    required this.onChange,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage =
        pickedFile != null || (imageUrl != null && imageUrl!.isNotEmpty);
    return Container(
      height: 100,
      decoration: BoxDecoration(
        color: hasImage ? Colors.white : kAdminPrimarySoft,
        borderRadius: BorderRadius.circular(16),
        boxShadow: hasImage
            ? [
                BoxShadow(
                  color: kInk.withValues(alpha: 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: busy
                ? const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: kAdminPrimary,
                      ),
                    ),
                  )
                : pickedFile != null
                ? Image.file(pickedFile!, fit: BoxFit.cover)
                : hasImage
                ? Image.network(
                    imageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.broken_image_outlined,
                      color: kEyebrow,
                    ),
                  )
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 22,
                          color: kAdminPrimary.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Add image',
                          style: AdminText.caption.copyWith(
                            color: kAdminPrimary.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          if (!busy)
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onChange,
                ),
              ),
            ),
          if (!busy && onRemove != null)
            Positioned(
              top: 4,
              right: 4,
              child: InkWell(
                onTap: onRemove,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    color: kDanger,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
