/// Compares two dotted-numeric version strings (e.g. "1.2.0" vs "1.10.0")
/// component-wise, never lexicographically — "1.10.0" must compare greater
/// than "1.9.0", which plain string comparison would get wrong.
///
/// Returns negative if [a] < [b], positive if [a] > [b], zero if equal.
///
/// Defensive by design: this drives whether real users get force-blocked
/// out of the app, so a malformed or empty admin-entered string must never
/// throw — it falls back to comparing as far as it can and treats anything
/// unparseable as 0, rather than crashing or blocking everyone.
int compareVersions(String a, String b) {
  final segmentsA = _parseSegments(a);
  final segmentsB = _parseSegments(b);
  final length = segmentsA.length > segmentsB.length ? segmentsA.length : segmentsB.length;
  for (var i = 0; i < length; i++) {
    final partA = i < segmentsA.length ? segmentsA[i] : 0;
    final partB = i < segmentsB.length ? segmentsB[i] : 0;
    if (partA != partB) return partA - partB;
  }
  return 0;
}

/// True if [installed] is strictly older than [other].
bool isVersionOlderThan(String installed, String other) =>
    compareVersions(installed, other) < 0;

List<int> _parseSegments(String version) {
  return version
      .trim()
      .split('.')
      .map((part) => int.tryParse(part.trim()) ?? 0)
      .toList();
}
