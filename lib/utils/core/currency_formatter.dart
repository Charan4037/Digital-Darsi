/// Formats a rupee amount for display, keeping only as many decimal places
/// as the amount actually needs: ₹90 for a whole rupee, ₹90.5 for one real
/// paisa digit, ₹90.52 for two — never a padded ₹90.50. A flat
/// `toStringAsFixed(0)` would silently round 90.5 up to "91", and a flat
/// `toStringAsFixed(2)` would pad 90.5 into "90.50"; this avoids both.
String formatInr(num value) {
  final rounded = double.parse(value.toStringAsFixed(2));
  if (rounded == rounded.roundToDouble()) {
    return '₹${rounded.toStringAsFixed(0)}';
  }
  var text = rounded.toStringAsFixed(2);
  if (text.endsWith('0')) text = text.substring(0, text.length - 1);
  return '₹$text';
}
