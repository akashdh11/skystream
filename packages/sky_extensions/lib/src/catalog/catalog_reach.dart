/// How much of a system one pass covers (plan 6C-3, R6 and R10).
library;

/// What a `CatalogPass` covers of its system: everything ([CatalogReachAll]),
/// one repository ([CatalogReachOne]), or the lists nobody has read yet
/// ([CatalogReachUnread]).
sealed class CatalogReach {
  const CatalogReach();
}

/// Every active repository, and what follows from its list: updates, sources
/// moved, what a collection newly lists.
final class CatalogReachAll extends CatalogReach {
  const CatalogReachAll();
}

/// One repository, and what follows from its list for the extensions that come
/// from it. The others are left as they are. One that is no longer active is
/// not asked, and the pass does nothing more.
final class CatalogReachOne extends CatalogReach {
  const CatalogReachOne(this.url);

  /// Its address as stored. It can hold a key: it is never logged.
  final String url;

  @override
  String toString() => 'CatalogReachOne()';
}

/// The lists nobody has read yet, one after another: the active repositories
/// that have none stored, as the import from v2 leaves them. Lists only: no
/// extension is updated, moved or fetched, and nothing a collection lists is
/// added. One that fails is no matter to the next.
///
/// It is one reading's state, held by whoever began it, and may go through
/// more than one pass: a reading that gave way goes on where it was, and one
/// asked for again tries what is left. The pass asks [next] before each list,
/// so one asked for meanwhile ([askFor]) comes next.
///
/// Each list is tried once, once more when somebody asks for it by name, and
/// again only when its row has changed. So who asks again whenever they are
/// told of a change, as a page does, comes to an end, though the list fails each
/// time.
final class CatalogReachUnread extends CatalogReach {
  /// The unread lists, that of [first], a repository's address as stored,
  /// before the others.
  CatalogReachUnread({String? first}) {
    if (first != null) askFor(first);
  }

  /// The addresses asked for by name, the last one last.
  final Set<String> _asked = {};

  /// The addresses whose lists were tried, read or not, each with its row as
  /// it was then.
  final Map<String, Object?> _tried = {};

  /// The lists that were unread at the last look, each with its row.
  Map<String, Object?> _unread = const {};
  String? _current;

  /// The address whose list is being fetched, while a pass runs; null between
  /// two lists, and before the first.
  String? get current => _current;

  /// Takes the list of the repository stored at [url] to the front, tried
  /// already or not: a person waits for it. That counts once: asked for again,
  /// it changes nothing, and answers false.
  bool askFor(String url) {
    if (!_asked.add(url)) return false;
    _tried.remove(url);
    return true;
  }

  /// Those of [unread] that are still to be tried: one that was is again once
  /// its row has changed. [unread] holds the addresses that have no list now, in
  /// the person's order, each with what tells its row from the one it was
  /// before.
  List<String> leftOf(Map<String, Object?> unread) {
    _unread = unread;
    _tried.removeWhere(
      (url, row) => unread.containsKey(url) && unread[url] != row,
    );
    return [
      for (final url in unread.keys)
        if (!_tried.containsKey(url)) url,
    ];
  }

  /// Which of [left] ([leftOf]) is next: the one asked for last, else the
  /// first; null when there is none. It is [current] from then on.
  String? next(List<String> left) =>
      _current = _asked.where(left.contains).lastOrNull ?? left.firstOrNull;

  /// Notes that the list of the repository stored at [url] was tried.
  void triedOne(String url) {
    _tried[url] = _unread[url];
    _current = null;
  }

  @override
  String toString() => 'CatalogReachUnread(tried: ${_tried.length})';
}
