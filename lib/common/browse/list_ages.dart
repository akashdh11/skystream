import 'package:clock/clock.dart';
import 'package:skystream/common/home/home_feed.dart' show kHomeFeedMaxAge;

/// When a page's lists are asked again by themselves (plan 3S, decision 14):
/// one rule for every page that holds more than one, each list by its key.
///
/// A list is due once it is [kHomeFeedMaxAge] old, as on Home and the grids,
/// or was answered before the person's last refresh. A page asks for the due
/// ones among those in view, and for another when it next comes into view.
/// A list with no answer is never due: it was never asked, or it failed.
///
/// Time is `package:clock`'s.
final class ListAges<K> {
  final _answeredAt = <K, DateTime>{};

  /// The lists answered before the last [refreshed], and not since.
  final _refreshed = <K>{};

  /// [list]'s answer has come.
  void answered(K list) {
    _answeredAt[list] = clock.now();
    _refreshed.remove(list);
  }

  /// The person refreshed the page: every answer so far is an old one.
  void refreshed() => _refreshed.addAll(_answeredAt.keys);

  /// [list] is no longer held, or its answer no longer counts.
  void forget(K list) {
    _answeredAt.remove(list);
    _refreshed.remove(list);
  }

  /// Whether [list] is to be asked again.
  bool isDue(K list) {
    final at = _answeredAt[list];
    if (at == null) return false;
    return _refreshed.contains(list) ||
        !clock.now().isBefore(at.add(kHomeFeedMaxAge));
  }
}
