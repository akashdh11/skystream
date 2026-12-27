/// A system's stored listings as one action adds them up (Rulings 2H-79 (d)
/// and 2H-80): SkyStream's and CloudStream's hold at most
/// [kCatalogSystemListingsMaxBytes] together, and only growth past it is
/// refused.
library;

import 'catalog_fetcher.dart' show kCatalogSystemListingsMaxBytes;

/// The total of a system's stored listings, as one action read them and
/// changes them, in `String.length`: it starts from the listings the action
/// read, and each listing it writes replaces its row's stored one, so the
/// total is the total, less the stored one, plus the new one.
final class CatalogListingsTotal {
  /// The total of [lengths], how long each stored listing the action read is:
  /// 0 for a row that has none. The texts themselves are not needed.
  CatalogListingsTotal(Iterable<int> lengths)
    : _total = lengths.fold(0, (sum, length) => sum + length);

  int _total;

  /// The total now.
  int get length => _total;

  /// Takes a listing of length [next], about to replace one of length [stored]
  /// (0 for a new row), into the total, and answers true; or, when it would
  /// grow the system past [kCatalogSystemListingsMaxBytes], leaves the total as
  /// it was and answers false.
  ///
  /// Only growth is refused: a [next] no longer than [stored] is always taken,
  /// even with the total already past the limit; a longer one only while the
  /// total, with it in place of [stored], stays within the limit.
  bool admit(int stored, int next) {
    final after = _total - stored + next;
    if (next > stored && after > kCatalogSystemListingsMaxBytes) {
      return false;
    }
    _total = after;
    return true;
  }
}
