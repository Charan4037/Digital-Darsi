import 'package:flutter/material.dart';
import '../../home/screens/home_screen.dart' show kInk, kCardBorder, kEyebrow;
import '../models/admin_models.dart' show kAdminPrimary;

/// Renders a known, bounded HTML tag set (div/p/ul/li/br/strong/b — the
/// shape both the scraper and [HtmlEditableField] produce) as styled spans
/// instead of a raw markup blob. Mirrors the storefront's own renderer
/// (product_details_screen.dart's private `_htmlToSpans`) so an admin
/// preview matches what customers actually see.
List<InlineSpan> htmlToSpans(String html, TextStyle baseStyle) {
  if (html.isEmpty) return [TextSpan(text: html, style: baseStyle)];

  var text = html
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n• ')
      .replaceAll(RegExp(r'</(p|div|li|ul|ol|h[1-6])>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');

  final boldStyle = baseStyle.copyWith(fontWeight: FontWeight.w700);
  final spans = <InlineSpan>[];
  final tagPattern = RegExp(r'<(/?)(strong|b)\s*>', caseSensitive: false);
  var lastEnd = 0;
  var bold = false;

  void addSpan(String raw) {
    final cleaned = _decodeAndCollapse(raw);
    if (cleaned.isNotEmpty) {
      spans.add(TextSpan(text: cleaned, style: bold ? boldStyle : baseStyle));
    }
  }

  for (final match in tagPattern.allMatches(text)) {
    addSpan(text.substring(lastEnd, match.start));
    bold = match.group(1) != '/';
    lastEnd = match.end;
  }
  addSpan(text.substring(lastEnd));

  return spans.isEmpty ? [TextSpan(text: '', style: baseStyle)] : spans;
}

/// Strips HTML down to a single line of plain text — for card/list previews
/// (a subtitle under a name, a 2-line clamp) where styled rendering isn't
/// warranted, just readable text with no tags or excess whitespace.
String stripHtmlPreview(String html) {
  if (html.isEmpty) return html;
  final noTags = html.replaceAll(RegExp(r'<[^>]*>'), ' ');
  final decoded = noTags
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"');
  return decoded.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _decodeAndCollapse(String input) {
  final noTags = input.replaceAll(RegExp(r'<[^>]*>'), '');
  final decoded = noTags
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"');
  return decoded
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
}

/// HTML → admin-editable plain text. See [HtmlEditableField] doc comment for
/// the convention (blank line = paragraph, "- " = bullet, *word* = bold).
String _htmlToPlainMarkup(String html) {
  if (html.trim().isEmpty) return '';
  var text = html
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n- ')
      .replaceAll(RegExp(r'</li>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<(strong|b)[^>]*>', caseSensitive: false), '*')
      .replaceAll(RegExp(r'</(strong|b)>', caseSensitive: false), '*')
      .replaceAll(RegExp(r'</(p|div|ul|ol|h[1-6])>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"');
  text = text.split('\n').map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trimRight()).join('\n');
  return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// Plain text (the [HtmlEditableField] convention) → real HTML for storage.
/// Never trusts admin-typed `<`/`>`/`&` as markup — they're escaped first, so
/// the only way to produce a tag is through the recognized conventions.
String _plainMarkupToHtml(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return '';

  String escape(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

  String inline(String s) => escape(s)
      .replaceAllMapped(RegExp(r'\*([^*\n]+)\*'), (m) => '<strong>${m[1]}</strong>');

  final blocks = trimmed.split(RegExp(r'\n\s*\n'));
  final buffer = StringBuffer('<div class="full-description">');

  for (final block in blocks) {
    final lines = block.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty) continue;
    final isList = lines.every((l) => l.startsWith('- ') || l.startsWith('• '));
    if (isList) {
      buffer.write('<ul>');
      for (final line in lines) {
        buffer.write('<li>${inline(line.replaceFirst(RegExp(r'^[-•]\s*'), ''))}</li>');
      }
      buffer.write('</ul>');
    } else {
      buffer.write('<p>${lines.map(inline).join('<br>')}</p>');
    }
  }
  buffer.write('</div>');
  return buffer.toString();
}

/// A description/notes field whose underlying storage is HTML (scraped
/// product copy, category blurbs — divs, lists, bold section headers).
/// Admins shouldn't have to read or type that markup. This edits plain text
/// with WhatsApp-style conventions instead — a blank line starts a new
/// paragraph, a line starting with "- " is a bullet, and *asterisks* mark
/// bold — then converts that back into the small HTML tag set the storefront
/// already knows how to render. [controller] (the field the rest of the
/// form/save logic reads) always holds real HTML; this widget is the only
/// thing that ever sees the plain-text form.
///
/// If the admin never touches the field, the original HTML is sent back
/// byte-for-byte instead of being re-derived from the plain-text round-trip
/// — existing content can carry structure (extra classes, nested spans) this
/// simple converter doesn't preserve, so an untouched field must not be
/// silently rewritten just because the form was saved.
class HtmlEditableField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final int minLines;
  final int maxLines;
  final bool enabled;
  const HtmlEditableField({
    super.key,
    required this.controller,
    required this.hint,
    this.minLines = 2,
    this.maxLines = 6,
    this.enabled = true,
  });

  @override
  State<HtmlEditableField> createState() => _HtmlEditableFieldState();
}

class _HtmlEditableFieldState extends State<HtmlEditableField> {
  bool _editing = false;
  late final TextEditingController _plainCtrl;
  late final String _originalHtml;
  late final String _originalPlain;

  @override
  void initState() {
    super.initState();
    _originalHtml = widget.controller.text;
    _originalPlain = _htmlToPlainMarkup(_originalHtml);
    _plainCtrl = TextEditingController(text: _originalPlain);
    _plainCtrl.addListener(_syncHtml);
  }

  void _syncHtml() {
    final current = _plainCtrl.text;
    widget.controller.text = current == _originalPlain ? _originalHtml : _plainMarkupToHtml(current);
  }

  @override
  void dispose() {
    _plainCtrl.dispose();
    super.dispose();
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12, color: kEyebrow),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kCardBorder)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kCardBorder)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kAdminPrimary, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      );

  @override
  Widget build(BuildContext context) {
    final hasContent = widget.controller.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.enabled) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _ModeChip(label: 'Preview', selected: !_editing, onTap: () => setState(() => _editing = false)),
              const SizedBox(width: 6),
              _ModeChip(label: 'Edit', selected: _editing, onTap: () => setState(() => _editing = true)),
            ],
          ),
          const SizedBox(height: 6),
        ],
        if (_editing && widget.enabled) ...[
          TextFormField(
            controller: _plainCtrl,
            minLines: widget.minLines,
            maxLines: widget.maxLines,
            style: const TextStyle(fontSize: 13, color: kInk),
            decoration: _dec(widget.hint),
          ),
          const SizedBox(height: 4),
          Text(
            'Tip: blank line = new paragraph · "- " at the start of a line = bullet point · *word* = bold',
            style: TextStyle(fontSize: 11, color: kEyebrow.withValues(alpha: 0.9)),
          ),
        ] else
          InkWell(
            onTap: widget.enabled ? () => setState(() => _editing = true) : null,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(minHeight: 24.0 * widget.minLines),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kCardBorder)),
              child: hasContent
                  ? Text.rich(TextSpan(
                      children: htmlToSpans(
                        widget.controller.text,
                        const TextStyle(fontSize: 13, color: kInk, height: 1.45),
                      ),
                    ))
                  : Text(widget.hint, style: const TextStyle(fontSize: 13, color: kEyebrow)),
            ),
          ),
      ],
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ModeChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? kAdminPrimary.withValues(alpha: 0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? kAdminPrimary : kCardBorder),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? kAdminPrimary : kEyebrow),
        ),
      ),
    );
  }
}
