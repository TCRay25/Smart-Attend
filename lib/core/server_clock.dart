/// Tracks the clock offset between the local device and the backend server
/// so session countdowns stay accurate even if the device clock drifts.
class ServerClock {
  ServerClock._();

  static Duration _offset = Duration.zero;
  static bool _synced = false;

  /// Current estimated server time in local timezone.
  static DateTime now() => DateTime.now().add(_offset);

  /// Current clock offset (`serverUtc - localUtc`).
  static Duration get offset => _offset;

  /// Whether at least one server timestamp sync has succeeded.
  static bool get isSynced => _synced;

  /// Updates the offset from an observed server timestamp.
  static void syncWithServerTime(DateTime serverTime, {DateTime? localNow}) {
    final local = (localNow ?? DateTime.now()).toUtc();
    _offset = serverTime.toUtc().difference(local);
    _synced = true;
  }

  /// Calls [fetchServerTime], compensates for round-trip midpoint, and updates
  /// the offset. Errors are ignored so offline/demo usage remains resilient.
  static Future<DateTime> sync(
    Future<DateTime> Function() fetchServerTime,
  ) async {
    try {
      final before = DateTime.now().toUtc();
      final server = await fetchServerTime();
      final after = DateTime.now().toUtc();
      final midpoint = before.add(after.difference(before) ~/ 2);
      syncWithServerTime(server, localNow: midpoint);
    } catch (_) {
      // Keep the previous offset if server sync fails.
    }
    return now();
  }

  /// Resets the offset to zero (primarily for unit tests).
  static void reset() {
    _offset = Duration.zero;
    _synced = false;
  }
}
