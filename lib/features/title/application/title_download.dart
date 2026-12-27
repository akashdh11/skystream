import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        AniListTitle,
        ProviderTitle,
        StreamResult,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show AniListOrigin, LoadedTitle, ProviderOrigin, SavedOrigin;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/download_presses.dart'
    show TakenDownload, takenDownloadsProvider;
import 'package:skystream/features/title/application/title_finders.dart';
import 'package:skystream/features/title/application/title_first.dart'
    show TitleSavedBefore, titleSavedBeforeProvider;
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_plan.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

part 'title_download.g.dart';

/// The ids of a title's downloads, each worked out once: it takes a look through
/// the title's whole list, which can have thousands.
final class _Ids {
  _Ids(this.item);

  final MultimediaItem item;
  final _known = Map<Episode?, DownloadId>.identity();

  DownloadId of(Episode? episode) =>
      _known[episode] ??= DownloadId.of(item, episode);
}

/// The downloads of one page's title, by its episodes.
@immutable
final class TitleSavesState {
  const TitleSavesState._(
    this.title,
    this.kind,
    this._ids,
    this._states,
    this._taken, {
    required this.offersNew,
  });

  final LoadedTitle title;
  final TitleKind kind;
  final _Ids _ids;

  /// Null until they have been told for the first time.
  final Map<DownloadId, DownloadState>? _states;

  /// Those that a press has taken and that aren't among them yet.
  final Map<DownloadId, TakenDownload> _taken;

  /// The title as the player and Library know it. Its downloads go by it.
  MultimediaItem get item => _ids.item;

  /// Whether they are known.
  bool get isKnown => _states != null;

  /// Whether none is known.
  bool get isEmpty => _states?.isEmpty ?? true;

  /// Whether a new download can begin from the page: where the title's own
  /// provider is asked for its links, and on any other title's page while
  /// somebody is on who finds direct ones (4E-R6). None from a page that shows the
  /// title as it was saved. A download that is there shows without that.
  final bool offersNew;

  /// How the download of [episode] is doing, of the film for null. Null when
  /// there is none.
  DownloadState? stateOf(Episode? episode) => _states?[_ids.of(episode)];

  /// This title when its downloads are [states].
  TitleSavesState knowing(Map<DownloadId, DownloadState> states) =>
      TitleSavesState._(
        title,
        kind,
        _ids,
        states,
        _taken,
        offersNew: offersNew,
      );

  /// This title when presses have [taken] these.
  TitleSavesState taking(Map<DownloadId, TakenDownload> taken) =>
      TitleSavesState._(
        title,
        kind,
        _ids,
        _states,
        taken,
        offersNew: offersNew,
      );

  /// This title when a new one can begin, or no longer.
  TitleSavesState offering({required bool offersNew}) => TitleSavesState._(
    title,
    kind,
    _ids,
    _states,
    _taken,
    offersNew: offersNew,
  );

  /// The entry whose file plays in place of the links of [episode], or of the
  /// film for null; null when nothing of it is saved. Of a film that was sent in
  /// several copies it is whichever is saved, unless the person has picked
  /// [episode] among them, and it [isNamed]: who wants the Sub isn't given the
  /// Dub.
  ({Episode? entry})? savedOf(Episode? episode, {bool isNamed = false}) {
    if (kind != TitleKind.film || isNamed) {
      return _isSaved(episode) ? (entry: episode) : null;
    }
    final (:plays, :entries) = _entriesOf(episode);
    if (_isSaved(plays)) return (entry: plays);
    // Also one whose download failed or still runs hides no other that is here.
    for (final entry in entries) {
      if (_isSaved(entry)) return (entry: entry);
    }
    return null;
  }

  /// Whether there is a file to look for: [savedOf] names one, or nobody knows
  /// so far.
  bool maySave(Episode? episode, {bool isNamed = false}) =>
      !isKnown || savedOf(episode, isNamed: isNamed) != null;

  bool _isSaved(Episode? episode) =>
      stateOf(episode)?.phase == DownloadPhase.done;

  /// What the control of [episode] shows, or null when none is to stand there:
  /// there is no download, and none is offered, or it isn't out yet ([isOut]);
  /// or nobody knows so far. One that a press has just taken looks as if it were
  /// in the queue.
  DownloadShown? shownOf(Episode? episode, {required bool isOut}) {
    if (!isKnown) return null;
    final state = stateOf(episode);
    if (state == null || state.phase == DownloadPhase.failed) {
      switch (_taken[_ids.of(episode)]) {
        case TakenDownload.asks || TakenDownload.begins:
          return const DownloadShown(DownloadLook.starting);
        case TakenDownload.waits || TakenDownload.begun:
          return const DownloadShown(DownloadLook.queued);
        case null:
          break;
      }
    }
    return state == null && !(offersNew && isOut)
        ? null
        : DownloadShown.of(state);
  }

  /// Which entry the title's own control stands for, a film's or that of a title
  /// of one episode, when Play plays [played]: that one, or for null the first,
  /// which Play opens then. But of a film that was sent in several copies, the
  /// one with a download when that has none. Null where the title lists nothing.
  Episode? entryOf(Episode? played) {
    final (:plays, :entries) = _entriesOf(played);
    if (stateOf(plays) != null) return plays;
    for (final entry in entries) {
      if (stateOf(entry) != null) return entry;
    }
    return plays;
  }

  /// What a play of [played] plays, for null the first, among all that the title
  /// lists.
  ({Episode? plays, List<Episode> entries}) _entriesOf(Episode? played) {
    // What ani.zip names under an AniList title is nothing that plays.
    final entries = title.origin is AniListOrigin
        ? const <Episode>[]
        : title.item.episodes ?? const <Episode>[];
    return (plays: played ?? entries.firstOrNull, entries: entries);
  }
}

/// What [downloads] say of [item] now, or nothing when that takes longer than
/// [limit]. `Stream.first` would wait for the end of the listening as well.
Future<Map<DownloadId, DownloadState>> downloadsNow(
  TitleDownloads downloads,
  MultimediaItem item, {
  required Duration limit,
}) {
  final told = Completer<Map<DownloadId, DownloadState>>();
  void tell(Map<DownloadId, DownloadState> states) {
    if (!told.isCompleted) told.complete(states);
  }

  final heard = downloads
      .watchTitle(item)
      .listen(
        tell,
        onError: (Object error, StackTrace trace) {
          if (!told.isCompleted) told.completeError(error, trace);
        },
        onDone: () => tell(const {}),
      );
  return told.future
      .timeout(limit, onTimeout: () => const {})
      .whenComplete(() => unawaited(heard.cancel()));
}

/// How the downloads of one page's title are doing (plan 4E, 4E-R6), from
/// contract 2's [TitleDownloads.watchTitle]. Null where the page shows none: the
/// title hasn't loaded, is a live channel, or is still to come, or the app has no
/// downloads to offer (`titleDownloadsProvider`). Then nothing is listened to.
///
/// It is asked as the title lands, together with what was watched of it, and
/// nothing waits for it: until it has answered its controls have their room and
/// show nothing ([TitleSavesState.isKnown]).
///
/// While the page is covered nothing is listened to. A stream that was only
/// paused would keep every step of a long download for the page's return; the
/// contract gives the current answer to whoever listens anew. What was known
/// stays meanwhile.
///
/// Downloads that the app gets while the page is open are for the next page:
/// their controls would push the titles that are there aside.
@riverpod
class TitleSaves extends _$TitleSaves {
  @override
  TitleSavesState? build(TitleTarget target, Object routeKey) {
    final shown = ref.watch(
      titleSeasonsProvider(target, routeKey).select(
        (seasons) =>
            seasons == null ||
                seasons.kind == TitleKind.live ||
                seasons.title.item.comingSoon
            ? null
            : (title: seasons.title, kind: seasons.kind),
      ),
    );
    if (shown == null) return null;
    final downloads = ref.read(titleDownloadsProvider);
    if (downloads == null) return null;
    final (:title, :kind) = shown;
    final ids = _Ids(playedItemOf(title));
    StreamSubscription<Map<DownloadId, DownloadState>>? heard;
    void hear() => heard ??= downloads.watchTitle(ids.item).listen(
      (states) {
        state = state?.knowing(states);
        ref.read(takenDownloadsProvider.notifier).heardOf(states.keys);
      },
      onError: (Object error) => talker.warning(
        'Title page: the downloads did not come (${error.runtimeType})',
      ),
    );
    void rest() {
      unawaited(heard?.cancel());
      heard = null;
    }

    hear();
    ref
      ..onCancel(rest)
      ..onResume(hear)
      ..onDispose(rest);
    var offersNew = title.origin is ProviderOrigin;
    // AniList's own is found by nobody, and nobody is asked for one that stands in as
    // it was saved.
    if (!offersNew &&
        title.origin is! AniListOrigin &&
        title.origin is! SavedOrigin) {
      final finders = titleFindersProvider(target, routeKey);
      offersNew = ref.read(finders).isOn;
      ref.listen(
        finders.select((it) => it.isOn),
        (_, isOn) => state = state?.offering(offersNew: isOn),
      );
    }
    ref.listen(
      takenDownloadsProvider,
      (_, taken) => state = state?.taking(taken),
    );
    return TitleSavesState._(
      title,
      kind,
      ids,
      null,
      ref.read(takenDownloadsProvider),
      offersNew: offersNew,
    );
  }
}

/// The episodes that are saved together with the one a link is picked for (plan
/// 4E, 4E-R5): how many they are [count]ed with it, and what queues them behind
/// it, once that has begun with a link.
typedef SavedTogether = ({int count, void Function(StreamResult link) follow});

/// The links that a page is to open: of `request`, and `together` with whom it is
/// saved, if several are.
typedef WantedLinks = ({SourcesRequest request, SavedTogether? together});

/// Asks the page of a title to open its sources panel for a request: the page
/// alone knows what has to rest meanwhile. Each request is a new one, so the same
/// can be asked for again.
@riverpod
class LinksWanted extends _$LinksWanted {
  @override
  WantedLinks? build(TitleTarget target, Object routeKey) => null;

  void open(SourcesRequest request, {SavedTogether? together}) =>
      state = (request: request, together: together);
}

/// What the title's own Download shows, and which entry it is for, null for a
/// film that lists none. With nothing in `shown` it is only its room, until it is known.
typedef OwnSave = ({Episode? entry, DownloadShown? shown});

/// The title's own Download, among its buttons (4E-R6): of a film, or of a title
/// of one episode. Null where there is none: on a series, whose episodes have
/// theirs; where nothing plays; and where no new download is offered
/// ([TitleSavesState.offersNew]) unless there is one.
///
/// A film has its room from the first frame, as soon as the card that opened the
/// page says that it is one: a provider's, and any other while somebody is on who
/// finds its links, or when it is saved already ([TitleSavedBefore]). It keeps
/// that when the title doesn't come, and when AniList's own does, which nobody has
/// links for: on a phone all that is under it would move up.
@riverpod
OwnSave? titleOwnSave(Ref ref, TitleTarget target, Object routeKey) {
  const OwnSave room = (entry: null, shown: null);
  final isTmdbFilm = target is TmdbTitle && target.kind == TmdbKind.movie;
  final isRoomAlone = ref.watch(
    titleLoadProvider(target, routeKey).select((load) {
      final isFilmsCard = load.seed?.item.type == MultimediaContentType.movie;
      return switch (load) {
        TitleLoading() => isTmdbFilm || isFilmsCard,
        TitleLoaded(:final title) =>
          isFilmsCard && title.origin is AniListOrigin,
        _ => isTmdbFilm || isFilmsCard && target is AniListTitle,
      };
    }),
  );
  bool isFound() =>
      ref.watch(titleFindersProvider(target, routeKey).select((it) => it.isOn));
  bool wasSaved() =>
      ref.watch(titleSavedBeforeProvider(target, routeKey)) ?? false;
  if (isRoomAlone) {
    final hasRoom = switch (target) {
      ProviderTitle() => true,
      // Without a key it never is TMDB's, whose links are found.
      AniListTitle() => ref.read(sourcesCallsProvider).hasTmdbKey && isFound(),
      TmdbTitle() || StremioTitle() => isFound() || wasSaved(),
    };
    return ref.read(titleDownloadsProvider) != null && hasRoom ? room : null;
  }
  final saves = ref.watch(titleSavesProvider(target, routeKey));
  if (saves == null || saves.kind != TitleKind.film) return null;
  final plan = ref.watch(titlePlanProvider(target, routeKey));
  final plays = plan is! PlayNothing;
  if (plan == null || !saves.isKnown) {
    return plays && (saves.offersNew || wasSaved()) ? room : null;
  }
  final entry = saves.entryOf(plan is PlayThis ? plan.episode : null);
  final shown = saves.shownOf(entry, isOut: plays);
  return shown == null ? null : (entry: entry, shown: shown);
}
