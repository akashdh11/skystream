/// Whether the connections a film came over so far are worth anything still.
///
/// One can be dead without a sign of it: the computer has left the network it
/// went over, has slept, or nobody has read from it for so long that the server
/// let go of it. What is loaded plays on meanwhile, so what is missing is better
/// asked for on a new one at once than once the silence was too long.
final class ConnectionDoubt {
  Set<String>? _addresses;
  DateTime? _looked;
  DateTime? _pausedAt;

  /// A look at the film at [now], some of them each second while it plays. True
  /// when it goes on after more than a minute.
  bool look({required bool isPaused, required DateTime now}) {
    final since = _pausedAt ?? _looked;
    _looked = now;
    if (isPaused) {
      _pausedAt ??= now;
      return false;
    }
    _pausedAt = null;
    return since != null && now.difference(since) > _long;
  }

  /// This computer has these [addresses] now. True when one of them has gone, or
  /// when it is back on a network.
  bool see(Set<String> addresses) {
    final before = _addresses;
    _addresses = addresses;
    if (before == null) return false;
    return before.isEmpty
        ? addresses.isNotEmpty
        : !addresses.containsAll(before);
  }

  static const _long = Duration(minutes: 1);
}
