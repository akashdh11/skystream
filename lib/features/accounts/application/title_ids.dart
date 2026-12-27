import 'dart:async';

import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show SimklIds, TrackerFailure, TrackerRateLimited, TrackerTitle;
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/features/accounts/application/tracker_pace.dart';

/// No answer to a lookup, and so no word about the title: whoever needs its ids
/// waits (Ruling 6E-R15).
final class TitleLookupFailed implements Exception {
  const TitleLookupFailed(this.why);

  final TrackerFailure why;

  /// The kind alone, as [why]'s.
  @override
  String toString() => 'TitleLookupFailed(${why.kind})';
}

/// The ids a title goes by at the trackers, looked up at Simkl by its IMDb or
/// TMDB id: MyAnimeList and AniList know a title by their own alone.
///
/// An answer is kept for the title it was asked for, while the app runs. One
/// without an id isn't: Simkl learns of new titles.
final class TitleIds {
  /// Lookups by [_ask], which gives null for a title Simkl doesn't know.
  TitleIds(this._ask);

  final Future<SimklIds?> Function(TrackerTitle title) _ask;

  /// When a lookup may be tried again.
  final TrackerPace pace = TrackerPace();

  final Map<_Asked, Map<String, String>> _known = {};
  final Map<_Asked, Future<Map<String, String>>> _running = {};

  /// How many answers are kept: a full queue has 100 titles at most.
  static const _most = 200;

  /// Whether [item] has an id to be looked up by.
  static bool canLookUp(MultimediaItem item) =>
      item.imdbId != null || item.tmdbId != null;

  /// What an earlier lookup of [item] gave, by the services' stored names.
  Map<String, String>? known(MultimediaItem item) => _known[_askedBy(item)];

  /// The ids of [item] by the services' stored names, empty when Simkl knows
  /// none. Throws [TitleLookupFailed] when it gave no answer.
  Future<Map<String, String>> of(MultimediaItem item) async {
    if (!canLookUp(item)) return const {};
    final by = _askedBy(item);
    final kept = _known[by];
    if (kept != null) return kept;
    if (pace.isQuiet) {
      throw TitleLookupFailed(TrackerRateLimited(retryAfter: pace.quietLeft));
    }
    // Two services want the same title at once. A block body: `remove` gives
    // back the very future that `whenComplete` would wait for.
    return _running[by] ??= _lookUp(by).whenComplete(() {
      unawaited(_running.remove(by));
    });
  }

  Future<Map<String, String>> _lookUp(_Asked by) async {
    final (kind, imdbId, tmdbId) = by;
    final SimklIds? found;
    try {
      found = await _ask(
        kind == MultimediaContentType.movie
            ? TrackerTitle.film(imdbId: imdbId, tmdbId: tmdbId)
            : TrackerTitle.series(imdbId: imdbId, tmdbId: tmdbId),
      );
    } on TrackerFailure catch (why) {
      // Whatever it was, nobody has the ids.
      why is TrackerRateLimited ? pace.failed(why) : pace.missed();
      throw TitleLookupFailed(why);
    }
    pace.answered();
    if (found == null) return const {};
    final ids = {
      Tracker.simkl.storedName: found.simkl,
      Tracker.myAnimeList.storedName: ?found.mal,
      Tracker.aniList.storedName: ?found.anilist,
    };
    if (_known.length >= _most) _known.remove(_known.keys.first);
    return _known[by] = ids;
  }

  static _Asked _askedBy(MultimediaItem item) =>
      (item.contentType, item.imdbId, item.tmdbId);
}

/// What a lookup was asked by: TMDB numbers films and series apart.
typedef _Asked = (MultimediaContentType, String?, int?);
