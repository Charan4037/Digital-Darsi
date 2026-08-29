import 'package:flutter/material.dart';

import '../../../data/models/cart_model.dart';
import '../../home/screens/home_screen.dart'
    show kEmerald, kEmeraldDark, kPageBg, kInk, kCardBorder, kEyebrow, kPillBg;

// Abbreviated on purpose — a 4-wide date grid gives each chip roughly
// 70-85dp, not enough to fit "Wednesday"/"Saturday" on one line at a
// readable size without either truncating or shrinking the font too far.
const _weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

// kEyebrow (slate-400) reads at ~2:1 contrast against kPillBg — fine for a
// genuinely de-emphasized label, but the date/time subtext here is an
// actual selectable option, not a hint, so it needs to be legible on its
// own. These two are local to this sheet, not shared kEyebrow-style tokens.
const _kChipBorder = Color(
  0xFFCBD5E1,
); // slate-300 — gives an unselected chip a visible edge instead of blending into the page
const _kChipSubText = Color(
  0xFF475569,
); // slate-600 — ~4.9:1 against kPillBg, passes AA
const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Change delivery slot" bottom sheet — lets the customer pick a delivery
/// date (within the cart's preorder window, starting today) and a time
/// slot. Purely a picker: returns the chosen (date, slotId) to the caller
/// via `Navigator.pop`, same convention as the admin pickers — it does not
/// call the API itself, so the caller decides what to do with the
/// selection (dispatch a CartBloc event, then optionally proceed to
/// checkout).
///
/// Same-day delivery is reachable: a date only needs ONE slot that still
/// clears [minLeadHours] of notice before its start time to be offered.
/// Dates with zero clearing slots are dropped from the picker entirely;
/// within a date that IS offered, individual slots that don't clear the
/// cutoff are still shown (so the customer understands why they're
/// missing) but grayed out and untappable — mirrors how real delivery-slot
/// pickers (e.g. Amazon's) present unavailable slots rather than hiding
/// them silently.
class PreorderSlotSheet extends StatefulWidget {
  final int windowDays;
  final int minLeadHours;
  final List<PreorderSlotOption> slots;
  final DateTime? initialDate;
  final int? initialSlotId;

  /// Which item(s) this slot applies to (e.g. "Canvas Local Darsi + 1 more")
  /// — a cart can have several preorder groups open this same sheet in a
  /// row, and with no item context shown, the customer picking a slot has
  /// no way to tell which group they're actually setting it for. Shown as a
  /// subtitle under the title; null/empty hides the line.
  final String? itemsLabel;

  const PreorderSlotSheet({
    super.key,
    required this.windowDays,
    required this.minLeadHours,
    required this.slots,
    this.initialDate,
    this.initialSlotId,
    this.itemsLabel,
  });

  static Future<({DateTime date, int slotId})?> show(
    BuildContext context, {
    required int windowDays,
    required int minLeadHours,
    required List<PreorderSlotOption> slots,
    DateTime? initialDate,
    int? initialSlotId,
    String? itemsLabel,
  }) {
    return showModalBottomSheet<({DateTime date, int slotId})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => PreorderSlotSheet(
        windowDays: windowDays,
        minLeadHours: minLeadHours,
        slots: slots,
        initialDate: initialDate,
        initialSlotId: initialSlotId,
        itemsLabel: itemsLabel,
      ),
    );
  }

  @override
  State<PreorderSlotSheet> createState() => _PreorderSlotSheetState();

  /// "09:00" (24h, as sent by the backend) -> "9 AM" / "9:30 AM". Public so
  /// other screens (cart banner, checkout review) that echo back the
  /// customer's chosen slot can format it the same way this picker does,
  /// instead of showing just the bare label.
  static String formatHour(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return hhmm;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return hhmm;
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return m == 0
        ? '$h12 $period'
        : '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  static String timeRangeLabel(PreorderSlotOption s) =>
      '${formatHour(s.startTime)} - ${formatHour(s.endTime)}';

  /// "Evening" + its own time range -> "Evening · 4 PM - 6 PM". Skips the
  /// redundant time range if the slot's label already is one ("6 AM - 8 AM").
  static String fullSlotLabel(PreorderSlotOption s) {
    final range = timeRangeLabel(s);
    final label = s.label.trim();
    if (label.isEmpty || label.toLowerCase() == range.toLowerCase())
      return range;
    return '$label · $range';
  }
}

class _PreorderSlotSheetState extends State<PreorderSlotSheet> {
  late final List<DateTime> _dates;
  DateTime? _selectedDate;
  int? _selectedSlotId;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    final startOfToday = DateTime(today.year, today.month, today.day);
    final candidates = List.generate(
      widget.windowDays,
      (i) => startOfToday.add(Duration(days: i)),
    );
    // Today only stays in the list if at least one slot still clears the
    // lead-time cutoff; every later day always does (a whole day ahead is
    // far more than any sane lead time), so this only ever filters today.
    _dates = candidates
        .where((d) => widget.slots.any((s) => _isSlotSelectable(d, s)))
        .toList();

    final initial = widget.initialDate;
    _selectedDate =
        (initial != null && _dates.any((d) => _isSameDay(d, initial)))
        ? _dates.firstWhere((d) => _isSameDay(d, initial))
        : (_dates.isNotEmpty ? _dates.first : null);

    _selectedSlotId = _firstSelectableSlotId(preferring: widget.initialSlotId);
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Whether [slot] on [date] still leaves at least [PreorderSlotSheet.minLeadHours]
  /// of notice before its start time — same rule as PreorderService.IsSlotSelectable
  /// on the API side (which has the final say; this is for a responsive UI).
  bool _isSlotSelectable(DateTime date, PreorderSlotOption slot) {
    final parts = slot.startTime.split(':');
    if (parts.length < 2) return false;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return false;
    final slotStart = DateTime(date.year, date.month, date.day, h, m);
    return slotStart.isAfter(
          DateTime.now().add(Duration(hours: widget.minLeadHours)),
        ) ||
        slotStart.isAtSameMomentAs(
          DateTime.now().add(Duration(hours: widget.minLeadHours)),
        );
  }

  /// Picks [preferring] if it's still selectable for the current date,
  /// otherwise the date's first selectable slot, otherwise null.
  int? _firstSelectableSlotId({int? preferring}) {
    final date = _selectedDate;
    if (date == null) return null;
    final selectable = widget.slots
        .where((s) => _isSlotSelectable(date, s))
        .toList();
    if (preferring != null && selectable.any((s) => s.id == preferring))
      return preferring;
    return selectable.isNotEmpty ? selectable.first.id : null;
  }

  void _selectDate(DateTime d) {
    setState(() {
      _selectedDate = d;
      _selectedSlotId = _firstSelectableSlotId(preferring: _selectedSlotId);
    });
  }

  String _dateLabel(DateTime d) {
    final today = DateTime.now();
    if (_isSameDay(d, today)) return 'Today';
    if (_isSameDay(d, today.add(const Duration(days: 1)))) return 'Tomorrow';
    return _weekdayNames[d.weekday - 1];
  }

  String _dateSubLabel(DateTime d) => '${d.day} ${_monthNames[d.month - 1]}';

  bool get _canConfirm => _selectedDate != null && _selectedSlotId != null;

  void _confirm() {
    if (!_canConfirm) return;
    Navigator.of(context).pop((date: _selectedDate!, slotId: _selectedSlotId!));
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * 0.85),
        child: Material(
          color: kPageBg,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildHandle(),
                _buildHeader(),
                if (_dates.isEmpty)
                  _buildEmptyState()
                else
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSectionLabel('SELECT DELIVERY DATE'),
                          const SizedBox(height: 10),
                          _buildDateGrid(),
                          const SizedBox(height: 22),
                          _buildSectionLabel('SELECT A TIME SLOT'),
                          const SizedBox(height: 10),
                          _buildSlotChips(),
                        ],
                      ),
                    ),
                  ),
                _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHandle() => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Container(
      width: 42,
      height: 4,
      decoration: BoxDecoration(
        color: kCardBorder,
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );

  Widget _buildHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Change delivery slot',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              if (widget.itemsLabel != null &&
                  widget.itemsLabel!.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  'For ${widget.itemsLabel}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: kEmeraldDark,
                  ),
                ),
              ],
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close_rounded, color: kEyebrow),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    ),
  );

  Widget _buildEmptyState() => const Padding(
    padding: EdgeInsets.fromLTRB(20, 24, 20, 8),
    child: Text(
      'No delivery slots available right now — please check back later.',
      style: TextStyle(
        fontSize: 13,
        color: kEyebrow,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _buildSectionLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w900,
      letterSpacing: 1.1,
      color: kEyebrow,
    ),
  );

  // Fixed-width, evenly-spaced grid (4 date columns, 3 slot columns) — matches
  // how real delivery-slot pickers (e.g. Amazon's) lay these out. A plain
  // Wrap lets each chip hug its own text width, so "Today" ends up visibly
  // narrower than "Wednesday" and rows don't line up into clean columns;
  // pinning every chip in a row to the same computed width fixes that.
  Widget _fixedGrid({
    required int columns,
    required int itemCount,
    required Widget Function(int index) itemBuilder,
    double spacing = 10,
  }) {
    if (itemCount == 0) return const SizedBox.shrink();
    // If everything fits in one short row (fewer items than the target
    // column count), size cells to that row instead of the full column
    // count — otherwise 2 chips split across a 4-wide grid come out too
    // narrow to fit their own text and wrap mid-word ("Tomorro/w").
    final effectiveColumns = itemCount < columns ? itemCount : columns;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellWidth =
            (constraints.maxWidth - spacing * (effectiveColumns - 1)) /
            effectiveColumns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: List.generate(
            itemCount,
            (i) => SizedBox(width: cellWidth, child: itemBuilder(i)),
          ),
        );
      },
    );
  }

  Widget _buildDateGrid() {
    return _fixedGrid(
      columns: 4,
      itemCount: _dates.length,
      itemBuilder: (i) {
        final d = _dates[i];
        final selected = _selectedDate != null && _isSameDay(_selectedDate!, d);
        return _PickerChip(
          selected: selected,
          onTap: () => _selectDate(d),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _dateLabel(d),
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? kEmeraldDark : kInk,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _dateSubLabel(d),
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: selected ? kEmeraldDark : _kChipSubText,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSlotChips() {
    if (widget.slots.isEmpty) {
      return const Text(
        'No delivery time slots are configured yet.',
        style: TextStyle(fontSize: 12.5, color: kEyebrow),
      );
    }
    final date = _selectedDate;
    // Only show the label as its own line when it says something the time
    // range doesn't already ("Morning" above "9 AM - 12 PM") — many rules
    // label a slot with its time range directly, and stacking "6 AM - 8 AM"
    // twice just reads as a duplicated, cluttered chip.
    bool hasDistinctLabel(PreorderSlotOption s) {
      final label = s.label.trim().toLowerCase();
      final range = PreorderSlotSheet.timeRangeLabel(s).toLowerCase();
      return label.isNotEmpty && label != range;
    }

    return _fixedGrid(
      columns: 3,
      itemCount: widget.slots.length,
      itemBuilder: (i) {
        final s = widget.slots[i];
        final selectable = date != null && _isSlotSelectable(date, s);
        final selected = selectable && _selectedSlotId == s.id;
        final showLabel = hasDistinctLabel(s);
        final color = !selectable ? kEyebrow : (selected ? kEmeraldDark : kInk);
        final subColor = !selectable
            ? kEyebrow
            : (selected ? kEmeraldDark : _kChipSubText);
        return _PickerChip(
          selected: selected,
          disabled: !selectable,
          onTap: selectable
              ? () => setState(() => _selectedSlotId = s.id)
              : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showLabel) ...[
                Text(
                  s.label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                // Allowed to wrap to a 2nd line (rather than truncate) — a
                // range with minutes ("9:30 AM - 10:30 AM") is longer than
                // the chip is wide, and clipping it hides the real end time.
                Text(
                  selectable
                      ? PreorderSlotSheet.timeRangeLabel(s)
                      : 'Not available',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: subColor,
                    height: 1.2,
                  ),
                ),
              ] else ...[
                Text(
                  PreorderSlotSheet.timeRangeLabel(s),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                    height: 1.2,
                  ),
                ),
                if (!selectable) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Not available',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: subColor,
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: kCardBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_canConfirm)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Select a slot to proceed',
                style: TextStyle(
                  fontSize: 11.5,
                  color: kEyebrow,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _canConfirm ? _confirm : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: kEmerald,
                disabledBackgroundColor: kCardBorder,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Confirm',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerChip extends StatelessWidget {
  final bool selected;
  final bool disabled;
  final VoidCallback? onTap;
  final Widget child;

  const _PickerChip({
    required this.selected,
    this.disabled = false,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? kEmerald.withValues(alpha: 0.12) : kPillBg,
            borderRadius: BorderRadius.circular(12),
            // kPillBg is nearly the same tone as the sheet's own background,
            // so an unselected chip needs a real border to read as a
            // distinct, tappable box rather than fading into the page.
            border: Border.all(
              color: selected ? kEmerald : _kChipBorder,
              width: 1.4,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
