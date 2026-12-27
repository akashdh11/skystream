import 'dart:async' show Timer, unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        Episode,
        MultimediaItem,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle,
        titleKeyOf;
import 'package:skystream/common/data/data_providers.dart'
    show episodeWatchStoreProvider, historyStoreProvider;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/home/watched_words.dart' show isEpisodicRow;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/title_download.dart'
    show downloadsNow;
import 'package:skystream/features/title/application/title_finders.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_own_links.dart';
import 'package:skystream/features/title/application/title_plan.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/application/title_watch.dart'
    show markKeysOf;
import 'package:skystream/features/title/domain/play_plan.dart'
    show PlayNothing, resumeAt;

part 'title_first.g.dart';

/// Whether the person had begun a title when its page opened, or has its last
/// minutes to go on with; under which address its row in the history was, if there
/// was one and it wasn't finished; and whether that was left in the middle of
/// something.
typedef Begun = ({bool isBegun, String? row, bool isMidway});

const Begun _notBegun = (isBegun: false, row: null, isMidway: false);

/// Whether the person had begun the page's title as it opened (plan 4D, 4D-R5): it has
/// a row in the history, or episodes marked as watched. Null until that is known.
///
/// It is asked once, by what the device has, and doesn't change while the page
/// is open: what it decides stands on the page by then. That is [titleFirst] where no
/// provider gave the title, and on every page the room that Play keeps for how far the
/// person is.
///
/// - **A provider's title** is looked up by the address it was listed with, for that
///   room alone, and its marks aren't asked. One that calls itself by another address
///   once it has loaded has none kept.
/// - **The marks** are kept under keys that only an episode's number makes, and
///   how many episodes there are comes with the details, which this can't wait
///   for. So it looks at the numbers that whoever watches a series has marked:
///   the first few of each season, and more of the first.
/// - **An AniList title** has none here: which TMDB title it is, and so its row,
///   is known only once its details are here.
/// - A store that fails, or takes longer than [longestWait], knows nothing.
@riverpod
class TitleBegun extends _$TitleBegun {
  /// The page of a title that no provider gave has no buttons until this is over.
  static const Duration longestWait = Duration(milliseconds: 500);

  @override
  Begun? build(TitleTarget target, Object routeKey) {
    final key = switch (target) {
      ProviderTitle(:final address) => address,
      _ => titleKeyOf(target),
    };
    if (key == null) return _notBegun;
    final limit = Timer(longestWait, () => _decide(_notBegun));
    ref.onDispose(limit.cancel);
    unawaited(_ask(key).then(_decide).whenComplete(limit.cancel));
    return null;
  }

  void _decide(Begun begun) {
    if (ref.mounted && state == null) state = begun;
  }

  Future<Begun> _ask(String key) async {
    final isSeries = switch (target) {
      TmdbTitle(:final kind) => kind == TmdbKind.tv,
      // An add-on may call what has episodes by any word.
      StremioTitle(:final type) => type != 'movie',
      _ => false,
    };
    try {
      final its = await ref.read(historyStoreProvider).anyTitle(key);
      if (its case (:final entry, :final isFinished)) {
        final isMidway = resumeAt(entry.positionMs, entry.durationMs) != null;
        // A finished film can still have its last minutes to go on with. Of a
        // series that is over the row says nothing about where Play begins.
        if (!isFinished || isMidway && !isEpisodicRow(entry)) {
          return (
            isBegun: true,
            row: isFinished ? null : entry.titleUrl,
            isMidway: isMidway,
          );
        }
      }
      if (!isSeries || !ref.mounted) return _notBegun;
      final store = ref.read(episodeWatchStoreProvider);
      final keys = await markKeysOf(
        key,
        _likelyMarked,
        isWanted: () => ref.mounted,
      );
      final marks = await store.marksOf(keys.values.expand((its) => its));
      return (
        isBegun: marks.values.any((mark) => mark.watched),
        row: null,
        isMidway: false,
      );
    } on Object catch (error) {
      talker.warning(
        'Title page: what was watched did not come (${error.runtimeType})',
      );
      return _notBegun;
    }
  }

  static final _likelyMarked = [
    for (var season = 1; season <= 40; season++)
      for (var number = 1; number <= (season == 1 ? 30 : 3); number++)
        Episode(name: '', url: '', season: season, episode: number),
  ];
}

/// Whether something of the page's title was saved as the page opened (plan 4E,
/// 4E-R11): the film, or any episode. Null until that is known, for
/// [TitleBegun.longestWait] at most. It doesn't change while the page is open: a
/// download that ends then moves none of its buttons. An AniList title's downloads
/// aren't known by its target: false.
@riverpod
class TitleSavedBefore extends _$TitleSavedBefore {
  /// The same, for whoever waits until it is known.
  Future<bool> whenKnown() => _answer;
  Future<bool> _answer = Future.value(false);

  @override
  bool? build(TitleTarget target, Object routeKey) {
    final key = switch (target) {
      ProviderTitle(:final address) => address,
      _ => titleKeyOf(target),
    };
    final downloads = ref.read(titleDownloadsProvider);
    if (key == null || downloads == null) return false;
    _answer = _ask(downloads, key);
    return null;
  }

  Future<bool> _ask(TitleDownloads downloads, String key) async {
    var isSaved = false;
    try {
      final states = await downloadsNow(
        downloads,
        // Its downloads go by its address alone.
        MultimediaItem(title: '', url: key, posterUrl: ''),
        limit: TitleBegun.longestWait,
      );
      isSaved = states.values.any((it) => it.phase == DownloadPhase.done);
    } on Object catch (error) {
      talker.warning(
        'Title page: what is saved did not come (${error.runtimeType})',
      );
    }
    if (ref.mounted) state = isSaved;
    return isSaved;
  }
}

/// Which of the main buttons a title's page has that no provider gave: "Find
/// streams", or a Stremio title's "Search add-ons", and Play before it, which is
/// out of use while it can't [canPlay].
typedef TitleFirst = ({bool hasPlay, bool canPlay, bool hasFind});

/// Which main buttons stand on the page of a title that no provider gave (plan
/// 4D, 4D-R5), or null until that is known: the page then shows none.
///
/// A **Stremio** title has Play where its own add-on has its links
/// ([TitleOwnLinks]; 4D-R9), which is known from the first frame; where something
/// of it is saved ([TitleSavedBefore]); or where the person had begun it
/// ([TitleBegun]) and somebody is on who has links for such a title: Play then
/// says where it goes on, and opens what all of them have. And it has the search
/// of all add-ons while one is on. Without its details it has neither. What
/// follows is a TMDB or an AniList title's.
///
/// **Play** stands there, and first, for a title the person had begun as the page
/// opened ([TitleBegun]), while Nuvio or an add-on that has links for it is on. One
/// that is still starting counts as on: whoever has begun had one. It goes with
/// the last of them, and where the title turns out to have nothing that Play could
/// play. It stands there as well for a title of which something is saved, with
/// nobody on too: what Play plays may be an episode that isn't, and that says
/// then where links come from. After a load that ended without the title it stays,
/// out of use, so that nothing under it moves then, nor when a Retry brings the
/// title.
///
/// **Find sources** always does, but on an AniList title whose details didn't come
/// and whose card had no name: there is nothing then to search by.
///
/// **A title that stands in as it was saved** ([TitleLoaded.instead]) has Play, and
/// nothing else: there is nobody to ask.
@riverpod
TitleFirst? titleFirst(Ref ref, TitleTarget target, Object routeKey) {
  final isSavedPage = ref.watch(
    titleLoadProvider(
      target,
      routeKey,
    ).select((load) => load is TitleLoaded && load.instead != null),
  );
  if (isSavedPage) {
    final hasNothing = ref.watch(
      titlePlanProvider(target, routeKey).select((plan) => plan is PlayNothing),
    );
    return (hasPlay: !hasNothing, canPlay: true, hasFind: false);
  }
  if (target is StremioTitle) return _ofStremio(ref, target, routeKey);
  final begun = ref.watch(titleBegunProvider(target, routeKey));
  final isSaved = ref.watch(titleSavedBeforeProvider(target, routeKey));
  if (begun == null || isSaved == null) return null;
  final hasFailed = ref.watch(
    titleLoadProvider(target, routeKey).select(_hasFailed),
  );
  return (
    hasPlay:
        (isSaved ||
            begun.isBegun &&
                ref.watch(
                  titleFindersProvider(
                    target,
                    routeKey,
                  ).select((it) => it.mayFind),
                )) &&
        (hasFailed ||
            ref.watch(
              titlePlanProvider(
                target,
                routeKey,
              ).select((it) => it is! PlayNothing),
            )),
    canPlay: !hasFailed,
    hasFind:
        !(hasFailed && target is AniListTitle) ||
        ref.watch(
          titleLoadProvider(
            target,
            routeKey,
          ).select((load) => load.name != null),
        ),
  );
}

TitleFirst? _ofStremio(Ref ref, TitleTarget target, Object routeKey) {
  // Held also while the page shows no button of either.
  final hasOwn = ref.watch(
    titleOwnLinksProvider(target, routeKey).select((own) => own.isThere),
  );
  final isSaved = ref.watch(titleSavedBeforeProvider(target, routeKey));
  final isBegun = ref.watch(
    titleBegunProvider(target, routeKey).select((begun) => begun?.isBegun),
  );
  final plays = hasOwn || (isSaved ?? false);
  // Play would come in front of a button that stands, and has the focus on a TV.
  if (!plays && (isSaved == null || isBegun == null)) return null;
  final mayFind = ref.watch(
    titleFindersProvider(target, routeKey).select((it) => it.mayFind),
  );
  final hasFailed = ref.watch(
    titleLoadProvider(target, routeKey).select(_hasFailed),
  );
  final hasNothing = ref.watch(
    titlePlanProvider(target, routeKey).select((plan) => plan is PlayNothing),
  );
  return (
    hasPlay:
        (plays || (isBegun ?? false) && mayFind) && !hasFailed && !hasNothing,
    canPlay: true,
    hasFind: mayFind && !hasFailed,
  );
}

bool _hasFailed(TitleViewState load) =>
    load is! TitleLoading && load is! TitleWaiting && load is! TitleLoaded;
