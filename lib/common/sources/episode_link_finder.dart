/// The app's [EpisodeLinks]: another episode's links from every Stremio add-on
/// and every Nuvio scraper, as the sources panel gathers them (plan 4D,
/// 4D-R15).
library;

import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaItem,
        StreamResult,
        TmdbKind,
        closestFirst,
        isCloseEnough,
        kTmdbItemSource;
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallScope;
import 'package:skystream/common/extensions/link_gatherer.dart';
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/stremio_play.dart'
    show subtitleLanguageNameProvider;
import 'package:skystream/common/sources/episode_links.dart';
import 'package:skystream/common/sources/source_debrid.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderProvider;

/// What a title's links are asked for by: two calls with the same one ask the
/// same.
typedef _Asked = ({
  TmdbKind kind,
  int? tmdbId,
  String imdbId,
  int? season,
  int? episode,
});

/// One link, and what the player gets for it.
typedef _Found = ({SourceLink link, StreamResult result});

/// The links of a call, best first, and whether everybody asked had answered by
/// then, or had their time.
typedef _Gathered = ({List<_Found> links, bool isWhole});

/// [EpisodeLinks] over the app's [LinkGatherer]. Every call gathers for itself,
/// so two at once never see each other's links.
///
/// **How long.** The add-ons and the scrapers have [findersLimit]. Debrid, for a
/// torrent on top, is asked after them and has its own time
/// (`DebridService.unrestrict`): 25 s to hold the file and 20 s for the link to
/// it, so 70 s for the whole at the very most. Whoever waits can stop at any
/// moment, by the call's scope.
///
/// **After the answer nothing goes on:** whoever has not answered by then is
/// ended, so that a weak TV has its strength for the picture.
///
/// **What is asked `ahead`** is remembered once it has links: the last such
/// answer alone, for [keptFor] at most, since signed addresses run out. The
/// person's call for the same episode takes it, and nobody is asked twice. An
/// answer that didn't wait for everybody is taken only while it still has a link
/// close enough to what plays now: whoever went to another source since is not
/// sent back to the first. It also goes when another `ahead` begins, and when
/// somebody asks `again`. A
/// person's call ends every `ahead` that is still out, whatever it is for: the
/// person's own needs the places.
final class EpisodeLinkFinder implements EpisodeLinks {
  /// Reads the calls, the subtitles' language table and debrid by [_read], each
  /// at each call.
  EpisodeLinkFinder(this._read);

  /// The most the add-ons and the scrapers are waited for.
  static const Duration findersLimit = Duration(seconds: 25);

  /// How long an answer asked for `ahead` may be taken.
  static const Duration keptFor = Duration(minutes: 10);

  final T Function<T>(ProviderListenable<T> provider) _read;

  /// The `ahead` calls that are still out.
  final _ahead = <CallScope>{};

  /// The last `ahead` answer that had links, and when they came.
  ({_Asked asked, _Gathered found, DateTime at})? _kept;

  @override
  Future<List<StreamResult>> find(
    MultimediaItem item, {
    Episode? episode,
    StreamResult? playing,
    bool ahead = false,
    bool again = false,
    required CallScope scope,
  }) async {
    if (scope.isCancelled) return const [];
    if (!ahead) {
      for (final other in _ahead) {
        other.cancel();
      }
    }
    final asked = _askedOf(item, episode);
    if (asked == null) return const [];
    // All of this call waits on a scope of its own, so that nothing of it stays
    // on the caller's.
    final call = CallScope(parent: scope);
    if (ahead) _ahead.add(call);
    try {
      if (ahead || again) _kept = null;
      final found =
          _takeKept(asked, playing: playing) ??
          await _gather(
            item,
            episode,
            kind: asked.kind,
            playing: playing,
            priority: ahead ? CallPriority.background : CallPriority.sources,
            again: again,
            scope: call,
          );
      if (call.isCancelled || found.links.isEmpty) return const [];
      if (ahead) _kept = (asked: asked, found: found, at: clock.now());
      final links = closestFirst([
        for (final one in found.links) one.result,
      ], playing: playing);
      if (ahead || again) return links;
      final top = found.links.firstWhere(
        (one) => identical(one.result, links.first),
      );
      final direct = await _throughDebrid(
        top.link,
        isEpisode: episode != null,
        scope: call,
      );
      // The torrent stays right after it, so that one that fails falls back to
      // what it was made from.
      return call.isCancelled ? const [] : [?direct, ...links];
    } on Object catch (error) {
      // By its type alone: its text can hold an address.
      talker.warning('Episode links: none were found (${error.runtimeType})');
      return const [];
    } finally {
      _ahead.remove(call);
      call.cancel();
    }
  }

  /// What [item] is asked for by, or null for one that isn't a TMDB title's or
  /// has no id: nobody is asked for that.
  _Asked? _askedOf(MultimediaItem item, Episode? episode) {
    final imdbId = item.imdbId?.trim() ?? '';
    if (item.source != kTmdbItemSource) return null;
    if (item.tmdbId == null && imdbId.isEmpty) return null;
    return (
      kind: tmdbKindOf(item),
      tmdbId: item.tmdbId,
      imdbId: imdbId,
      season: episode?.season,
      episode: episode?.episode,
    );
  }

  /// The kept links for [asked], which are kept no longer; null when there are
  /// none, when they are too old, or when they are some alone and none of them is
  /// close enough to [playing].
  _Gathered? _takeKept(_Asked asked, {required StreamResult? playing}) {
    final kept = _kept;
    if (kept == null) return null;
    final age = clock.now().difference(kept.at);
    // A device's clock can be set back.
    final isOld = age.isNegative || age > keptFor;
    if (!isOld && kept.asked != asked) return null;
    _kept = null;
    if (isOld) return null;
    final found = kept.found;
    final isEnough =
        found.isWhole ||
        playing != null &&
            found.links.any(
              (one) => isCloseEnough(one.result, playing: playing),
            );
    return isEnough ? found : null;
  }

  /// What everybody has for [item], or its [episode], best first, without what
  /// can't be played here. It is over as [EpisodeLinks.find] says, and then so
  /// is everyone who is still out.
  Future<_Gathered> _gather(
    MultimediaItem item,
    Episode? episode, {
    required TmdbKind kind,
    required StreamResult? playing,
    required CallPriority priority,
    required bool again,
    required CallScope scope,
  }) async {
    final calls = _read(sourcesCallsProvider);
    final languageName = _read(subtitleLanguageNameProvider);
    final heights = _read(heightOrderProvider)();
    final finders = CallScope(parent: scope);
    final over = Completer<void>();
    void end() {
      if (!over.isCompleted) over.complete();
    }

    // What the player gets for each link, made as its finder answers.
    final results = <SourceLink, StreamResult?>{};
    late final LinkGatherer gatherer;
    void look() {
      if (over.isCompleted) return;
      try {
        final list = gatherer.snapshot;
        var isEnough = !list.isGathering;
        for (final link in list.links) {
          if (results.containsKey(link)) continue;
          final result = link.toStreamResult(languageName: languageName);
          results[link] = result;
          if (result == null || playing == null) continue;
          isEnough = isEnough || isCloseEnough(result, playing: playing);
        }
        if (isEnough) end();
      } on Object catch (error, trace) {
        over.completeError(error, trace);
      }
    }

    var hadTheirTime = false;
    final limit = Timer(findersLimit, () {
      hadTheirTime = true;
      end();
    });
    unawaited(finders.whenCancelled.then((_) => end()));
    try {
      gatherer = LinkGatherer(
        calls: calls,
        stremio: tmdbStremioRequestOf(item, episode, kind: kind),
        nuvio: nuvioRequestOf(item, episode, hasTmdbKey: calls.hasTmdbKey),
        scope: finders,
        onChange: look,
        priority: priority,
        again: again,
      );
      // It tells nothing while it is made, and may be over by then.
      look();
      await over.future;
      if (scope.isCancelled) return (links: const <_Found>[], isWhole: false);
      final gathered = gatherer.snapshot;
      final ranked = rankLinks(
        gathered.links,
        title: item.title,
        year: item.year,
        heights: await heights,
      );
      return (
        links: [
          for (final link in ranked)
            if (results[link] case final result?) (link: link, result: result),
        ],
        isWhole: hadTheirTime || !gathered.isGathering,
      );
    } finally {
      limit.cancel();
      finders.cancel();
    }
  }

  /// [link]'s file at a direct address when it is a torrent that debrid has,
  /// else null: the torrent then plays as it is.
  Future<StreamResult?> _throughDebrid(
    SourceLink link, {
    required bool isEpisode,
    required CallScope scope,
  }) async {
    if (!link.isTorrent) return null;
    try {
      return await Future.any([
        debridLinkOf(
          _read,
          link,
          isEpisode: isEpisode,
          scope: scope,
          languageName: _read(subtitleLanguageNameProvider),
        ),
        scope.whenCancelled.then((_) => null),
      ]);
    } on Object catch (error) {
      talker.warning('Episode links: debrid failed (${error.runtimeType})');
      return null;
    }
  }
}
