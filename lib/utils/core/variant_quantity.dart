import '../../data/models/product_model.dart';

/// Matches a leading number + unit token in a variant's display value (e.g.
/// "500g", "1kg", "250 ml", "2L") so variants can be ranked by actual size
/// instead of whatever order the backend happens to return them in.
final RegExp _quantityPattern = RegExp(
  r'(\d+(?:\.\d+)?)\s*(kilograms?|kgs?|kg|grams?|grms?|gms?|g|'
  r'liters?|litres?|ltrs?|milliliters?|millilitres?|mls?|ml|l|'
  r'pieces?|pcs?|packs?|pack|nos?|ozs?|oz|lbs?|lb)\b',
  caseSensitive: false,
);

/// Parses [value] into a common numeric scale (grams for weight, millilitres
/// for volume, the bare count for pieces/packs) so two variants can be
/// compared regardless of unit. Returns null when no recognizable quantity
/// is found (e.g. "Small", "Red") — callers should fall back to keeping the
/// existing order/selection in that case.
double? parseVariantQuantityScale(String value) {
  final match = _quantityPattern.firstMatch(value.trim());
  if (match == null) return null;

  final qty = double.tryParse(match.group(1)!);
  if (qty == null) return null;

  final unit = match.group(2)!.toLowerCase();
  if (unit.startsWith('kilo') || unit.startsWith('kg')) return qty * 1000;
  if (unit == 'l' || unit.startsWith('lit') || unit.startsWith('ltr')) {
    return qty * 1000;
  }
  if (unit.startsWith('oz')) return qty * 28.35;
  if (unit.startsWith('lb')) return qty * 453.6;
  // grams, ml, pieces/pcs/packs/nos all share the same base (×1) scale.
  return qty;
}

/// Returns [variations] reordered so recognizable quantities sort smallest
/// first (e.g. 500g ahead of 1kg). Entries with no parseable quantity (e.g.
/// "Small"/"Large" style variants) keep their original relative order and
/// are placed after every parsed entry.
List<ProductVariation> sortedBySmallestFirst(List<ProductVariation> variations) {
  final withQty = <int>[];
  final withoutQty = <int>[];
  for (var i = 0; i < variations.length; i++) {
    if (parseVariantQuantityScale(variations[i].value) != null) {
      withQty.add(i);
    } else {
      withoutQty.add(i);
    }
  }
  withQty.sort((a, b) => parseVariantQuantityScale(variations[a].value)!
      .compareTo(parseVariantQuantityScale(variations[b].value)!));
  return [for (final i in [...withQty, ...withoutQty]) variations[i]];
}

/// Index of the smallest-quantity in-stock variant in [variations] — used to
/// pick the default-selected/highlighted option instead of blindly using
/// whichever order the backend returned them in. Falls back to the first
/// in-stock entry when none of them have a parseable quantity (e.g. "Small"
/// / "Large" style variants), and to index 0 when nothing is in stock.
int defaultVariantIndex(List<ProductVariation> variations) {
  if (variations.isEmpty) return 0;

  int? smallestIndex;
  double? smallestQty;
  for (var i = 0; i < variations.length; i++) {
    if (!variations[i].inStock) continue;
    final qty = parseVariantQuantityScale(variations[i].value);
    if (qty == null) continue;
    if (smallestQty == null || qty < smallestQty) {
      smallestQty = qty;
      smallestIndex = i;
    }
  }
  if (smallestIndex != null) return smallestIndex;

  final firstInStock = variations.indexWhere((v) => v.inStock);
  return firstInStock >= 0 ? firstInStock : 0;
}
