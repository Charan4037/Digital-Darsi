/// Holds the area(s) picked on [AdminAreaGateScreen] for the current Admin
/// Dashboard visit — purely in-memory, never written to SharedPreferences or
/// any other disk-backed store. Every admin screen reads [selectedAreaIds]
/// when calling its list/summary endpoints instead of threading the value
/// through every route's constructor (most admin screens are reached via
/// `Navigator.push` from Quick Actions, not nested under one shared widget).
///
/// Deliberately not persisted: the gate screen always starts fully-checked
/// again on the next visit, regardless of what's held here — this class only
/// exists to carry the current visit's selection across screens, not to
/// remember it between visits or app restarts.
class AdminAreaScope {
  AdminAreaScope._();

  /// Null means "no filter — show every area". A non-null list is always
  /// non-empty (the gate screen requires at least one area to continue).
  static List<int>? selectedAreaIds;
}
