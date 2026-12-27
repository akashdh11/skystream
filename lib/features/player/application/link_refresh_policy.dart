import 'package:clock/clock.dart';

/// How often one mirror may be asked for again: [limit] times in [window].
///
/// A server whose links run out every few minutes would have the provider asked
/// all evening, and the next mirror would never get its turn.
final class LinkRefreshPolicy {
  LinkRefreshPolicy({
    this.limit = 2,
    this.window = const Duration(minutes: 10),
  });

  final int limit;
  final Duration window;

  /// When each mirror was asked for, by its row in the list. Its text would not
  /// do: two mirrors can say the same of themselves.
  final Map<int, List<DateTime>> _asked = {};

  /// Takes one ask for the mirror in [row]. False when it has none left for now.
  bool take(int row) {
    final now = clock.now();
    final asked = _asked.putIfAbsent(row, () => [])
      ..removeWhere((at) => now.difference(at) >= window);
    if (asked.length >= limit) return false;
    asked.add(now);
    return true;
  }

  /// Something has changed for the mirror in [row]: it has all its asks again.
  void forgetRow(int row) => _asked.remove(row);

  /// Another list: its rows are other mirrors.
  void forget() => _asked.clear();
}
