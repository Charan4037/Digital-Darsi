import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../home/screens/home_screen.dart' show kInk, kMuted, kEyebrow, kCardBorder;
import '../../../utils/core/currency_formatter.dart';
import '../models/admin_models.dart' show kAdminPrimary;

/// Shared visual language for the admin panel.
///
/// Rules that keep every screen consistent:
/// - Color is reserved for meaning: [kAdminPrimary] marks the one primary
///   action per screen; [kSuccess]/[kWarning]/[kDanger] mark real states
///   (active/inactive, pending, destructive) — never decoration for plain
///   metadata like a vendor name or SKU.
/// - Every list row has exactly ONE primary action (tap the row) and at most
///   one secondary affordance (an icon button or switch) — never a row of
///   equal-weight labeled buttons competing for attention.
/// - Peer items in a list (rows that belong to the same set) live inside ONE
///   [AdminGroupedList] surface, divided by hairlines — not as a stack of
///   individually-shadowed [AdminCard]s. Reserve [AdminCard] for standalone,
///   featured, or one-off content (a hero summary, a single detail block).
const Color kAdminPageBg = Color(0xFFFAF7F5);
const Color kAdminPrimarySoft = Color(0xFFF4E9EA);
const Color kSuccess = Color(0xFF10B981);
const Color kWarning = Color(0xFFF59E0B);
const Color kDanger = Color(0xFFE1483A);
const Color kDangerSoft = Color(0xFFFDECEB);

class AdminSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 28.0;
}

/// Typography built on Manrope rather than the system default — a
/// deliberate, distinct type identity for the admin panel instead of the
/// generic platform font every unstyled Flutter app ships with.
class AdminText {
  static TextStyle get display => GoogleFonts.manrope(fontSize: 22, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4, height: 1.2);
  static TextStyle get screenTitle => GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.3);
  static TextStyle get title => GoogleFonts.manrope(fontSize: 14.5, fontWeight: FontWeight.w700, color: kInk, letterSpacing: -0.1, height: 1.3);
  static TextStyle get price => GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.2);
  static TextStyle get body => GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w500, color: kInk, height: 1.4);
  static TextStyle get subtitle => GoogleFonts.manrope(fontSize: 12.5, fontWeight: FontWeight.w500, color: kMuted, height: 1.35);
  static TextStyle get caption => GoogleFonts.manrope(fontSize: 11.5, fontWeight: FontWeight.w500, color: kEyebrow);
  static TextStyle get sectionLabel => GoogleFonts.manrope(fontSize: 12.5, fontWeight: FontWeight.w800, color: kInk, letterSpacing: 0.2);
  static TextStyle get statValue => GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.4);
}

/// The base surface for every list row / content block. Soft shadow for
/// depth, a barely-visible hairline for edge crispness, generous padding by
/// default. Pass [onTap] to make the whole card the row's primary action —
/// almost always "open detail / edit", never a labeled button living inside.
class AdminCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  const AdminCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AdminSpace.lg),
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: kInk.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8)),
          BoxShadow(color: kInk.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 1)),
        ],
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: content),
    );
  }
}

/// A single elevated surface holding a set of peer rows, divided by
/// hairlines — the antidote to "every row is its own floating shadowed
/// card". Use this for any list of similar items (categories, vendors,
/// orders, menu entries); reserve [AdminCard] for standalone content.
class AdminGroupedList extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry dividerIndent;
  const AdminGroupedList({super.key, required this.children, this.dividerIndent = const EdgeInsets.symmetric(horizontal: AdminSpace.lg)});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: kInk.withValues(alpha: 0.07), blurRadius: 22, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Padding(padding: dividerIndent, child: const Divider(height: 1, color: kCardBorder)),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// A genuine status indicator — dot + label. Reserve for real states
/// (active/inactive, in stock/out, order status). Never use for plain
/// metadata (a name, a SKU, a category) — that dilutes what this signals.
class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool dense;
  const StatusPill({super.key, required this.label, required this.color, this.dense = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 9, vertical: dense ? 3 : 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 5, height: 5, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: dense ? 10.5 : 11.5, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

/// Compact icon-only affordance for a row's one secondary action (delete,
/// more options). Deliberately smaller and quieter than the row's primary
/// tap target so it never competes with it.
class AdminIconAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;
  const AdminIconAction({super.key, required this.icon, required this.onTap, this.color = kEyebrow});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Icon(icon, size: 18, color: color),
        ),
      ),
    );
  }
}

/// The one full-width primary action a screen offers (Save, Add, etc).
class AdminFilledButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  const AdminFilledButton({super.key, required this.label, required this.onPressed, this.icon, this.loading = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: kAdminPrimary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: kAdminPrimary.withValues(alpha: 0.5),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: loading
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
                  Text(label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                ],
              ),
      ),
    );
  }
}

/// Rounded-square thumbnail with an icon fallback — products, categories,
/// vendors all use this for consistent framing.
class AdminThumb extends StatelessWidget {
  final String? url;
  final double size;
  final IconData fallbackIcon;
  const AdminThumb({super.key, required this.url, this.size = 56, this.fallbackIcon = Icons.image_outlined});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.26),
      child: Container(
        width: size,
        height: size,
        color: kAdminPrimarySoft,
        child: (url == null || url!.isEmpty)
            ? Icon(fallbackIcon, size: size * 0.42, color: kAdminPrimary.withValues(alpha: 0.6))
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(fallbackIcon, size: size * 0.42, color: kAdminPrimary.withValues(alpha: 0.6)),
                loadingBuilder: (ctx, child, progress) => progress == null
                    ? child
                    : Icon(fallbackIcon, size: size * 0.42, color: kAdminPrimary.withValues(alpha: 0.25)),
              ),
      ),
    );
  }
}

/// Deterministic accent color for a name-derived avatar — same name always
/// maps to the same color, giving repeated rows (vendors, customers) a
/// distinct identity instead of one repeated generic icon.
// Warm jewel tones matching the wine/bronze brand identity — no leftover
// cool indigo/blue/teal from the old palette, which would clash on sight.
const List<Color> _avatarPalette = [
  Color(0xFF7A2E3D), Color(0xFF9C6B3F), Color(0xFFC1502E),
  Color(0xFFC68A2E), Color(0xFF0F6B3F), Color(0xFF6B3550), Color(0xFF6B7A3F),
];

Color avatarColorFor(String seed) {
  if (seed.isEmpty) return kAdminPrimary;
  final code = seed.codeUnits.fold<int>(0, (a, b) => a + b);
  return _avatarPalette[code % _avatarPalette.length];
}

/// Round initials avatar — the default identity marker for rows that have
/// no real image (vendors, customers). Color is derived from the name so
/// the same entity always renders the same accent.
class AdminInitialsAvatar extends StatelessWidget {
  final String name;
  final double size;
  const AdminInitialsAvatar({super.key, required this.name, this.size = 42});

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final color = avatarColorFor(name);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.13), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(_initials, style: TextStyle(fontSize: size * 0.36, fontWeight: FontWeight.w800, color: color)),
    );
  }
}

/// Section label used above grouped content ("Recent Orders", "Overview"...).
class AdminSectionLabel extends StatelessWidget {
  final String label;
  final Widget? trailing;
  const AdminSectionLabel(this.label, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 3, height: 13, decoration: BoxDecoration(color: kAdminPrimary, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Text(label, style: AdminText.sectionLabel),
        if (trailing != null) ...[const Spacer(), trailing!],
      ],
    );
  }
}

/// Search field used at the top of every list screen.
class AdminSearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  const AdminSearchField({super.key, required this.hint, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return TextField(
      onChanged: onChanged,
      style: AdminText.body,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AdminText.subtitle,
        prefixIcon: const Icon(Icons.search_rounded, size: 20, color: kEyebrow),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kCardBorder)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kCardBorder)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kAdminPrimary, width: 1.4)),
      ),
    );
  }
}

/// Horizontal filter chip row (All / Active / Inactive style).
class AdminFilterChips extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;
  const AdminFilterChips({super.key, required this.options, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          final opt = options[i];
          final isSel = opt == selected;
          return GestureDetector(
            onTap: () => onSelect(opt),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSel ? kAdminPrimary : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: isSel ? kAdminPrimary : kCardBorder),
              ),
              child: Text(opt, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: isSel ? Colors.white : kMuted)),
            ),
          );
        },
      ),
    );
  }
}

/// A tappable chip that opens a picker (category, vendor, ...) for filtering
/// a list. Shows [placeholder] when nothing is selected, or [value] with a
/// clear (×) affordance once something is — same visual language as
/// [AdminFilterChips] so the two read as one filter row.
class AdminFilterPickerChip extends StatelessWidget {
  final IconData icon;
  final String placeholder;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  const AdminFilterPickerChip({
    super.key,
    required this.icon,
    required this.placeholder,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final isSel = value != null && value!.isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: EdgeInsets.only(left: 12, right: isSel ? 6 : 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSel ? kAdminPrimarySoft : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isSel ? kAdminPrimary : kCardBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isSel ? kAdminPrimary : kMuted),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                isSel ? value! : placeholder,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: isSel ? kAdminPrimary : kMuted),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isSel && onClear != null) ...[
              const SizedBox(width: 2),
              GestureDetector(
                onTap: onClear,
                child: Icon(Icons.close_rounded, size: 15, color: kAdminPrimary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Standard empty-state — icon in a soft circle, message, optional action.
class AdminEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  const AdminEmptyState({super.key, required this.icon, required this.title, this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: kAdminPrimarySoft, shape: BoxShape.circle),
              child: Icon(icon, size: 32, color: kAdminPrimary.withValues(alpha: 0.55)),
            ),
            const SizedBox(height: 16),
            Text(title, style: AdminText.title, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!, style: AdminText.subtitle, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

/// Standard error-state with retry.
class AdminErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const AdminErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: kDangerSoft, shape: BoxShape.circle),
              child: const Icon(Icons.wifi_off_rounded, size: 30, color: kDanger),
            ),
            const SizedBox(height: 16),
            Text('Something went wrong', style: AdminText.title),
            const SizedBox(height: 6),
            Text(message, style: AdminText.subtitle, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 18),
            SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kAdminPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown instead of [AdminErrorState] when a request fails with 401/403 —
/// i.e. the admin's role doesn't grant read access to this section, not a
/// network/server problem. Labeled and colored distinctly (no alarming
/// "Something went wrong", no "Retry" framing that implies the request
/// itself was broken) since nothing the admin does here will fix it; only a
/// role change will. [onRefresh] still re-runs the load — useful if their
/// role was just updated and they want to recheck without restarting the app.
class AdminAccessDeniedState extends StatelessWidget {
  final VoidCallback onRefresh;
  const AdminAccessDeniedState({super.key, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: kWarning.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: const Icon(Icons.lock_outline_rounded, size: 30, color: kWarning),
            ),
            const SizedBox(height: 16),
            Text('Access Restricted', style: AdminText.title),
            const SizedBox(height: 6),
            Text(
              'You don\'t have permission to view this section. Ask a Super Admin to grant you access from Roles & Access.',
              style: AdminText.subtitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 42,
              child: OutlinedButton.icon(
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh', style: TextStyle(fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kAdminPrimary,
                  side: const BorderSide(color: kAdminPrimary),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Consistent form input decoration for text fields across product/category/
/// vendor forms.
InputDecoration adminInputDecoration(String hint, {bool hasError = false}) => InputDecoration(
      hintText: hint,
      hintStyle: AdminText.subtitle,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kCardBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kCardBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kAdminPrimary, width: 1.4)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kDanger)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kDanger, width: 1.4)),
    );

/// Field label above a form input.
class AdminFieldLabel extends StatelessWidget {
  final String label;
  final Widget child;
  const AdminFieldLabel({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 7),
        child,
      ],
    );
  }
}

/// The one shared confirmation dialog for the whole admin panel — replaces
/// every hand-rolled `AlertDialog(...)` (delete confirmations, destructive
/// actions). Consistent rounded shape, typography, and button treatment;
/// [danger] swaps the confirm button to [kDanger] for destructive actions.
Future<bool> showAdminConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: danger ? kDangerSoft : kAdminPrimarySoft,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                danger ? Icons.delete_outline_rounded : Icons.help_outline_rounded,
                color: danger ? kDanger : kAdminPrimary,
                size: 22,
              ),
            ),
            const SizedBox(height: 16),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.2)),
            const SizedBox(height: 8),
            Text(message, style: AdminText.body.copyWith(color: kMuted)),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kMuted,
                        side: const BorderSide(color: kCardBorder),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      child: Text(cancelLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: danger ? kDanger : kAdminPrimary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      child: Text(confirmLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return result ?? false;
}

/// Shared by the standalone Refunds screen and the order-detail refund card
/// — asks the one question every refund approval hinges on: has the money
/// actually been sent yet? Returns `true` (mark paid, close the order),
/// `false` ("not yet" — approve only, payment stays pending), or `null` if
/// the admin backs out.
Future<bool?> showRefundPaymentConfirmDialog(
  BuildContext context, {
  required double amount,
  required String orderLabel,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(color: kAdminPrimarySoft, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: const Icon(Icons.help_outline_rounded, color: kAdminPrimary, size: 22),
            ),
            const SizedBox(height: 16),
            const Text('Approve Refund', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.2)),
            const SizedBox(height: 8),
            Text(
              'Has the ${formatInr(amount)} refund for order $orderLabel already been sent to the customer?',
              style: AdminText.body.copyWith(color: kEyebrow),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kSuccess,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                child: const Text('Yes, Payment Sent', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx, false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kWarning,
                  side: const BorderSide(color: kWarning),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                child: const Text('Not Yet — Approve Only', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: kEyebrow)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Standard admin screen AppBar — large title, flat, no divider shadow.
PreferredSizeWidget adminAppBar(String title, {List<Widget>? actions, Widget? leading, PreferredSizeWidget? bottom}) {
  return AppBar(
    backgroundColor: Colors.white,
    elevation: 0,
    scrolledUnderElevation: 1,
    surfaceTintColor: Colors.white,
    leading: leading,
    title: Text(title, style: AdminText.screenTitle),
    actions: actions,
    bottom: bottom,
  );
}
