import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        LaunchLogo,
        LaunchPicture,
        LaunchStart,
        ProviderTitle,
        TitleTarget;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy, titleDownloadsProvider;
import 'package:skystream/common/extensions/listed_titles.dart'
    show ListedTitles, listedTitlesProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, TmdbOrigin;
import 'package:skystream/common/sources/episode_links.dart'
    show episodeLinksProvider;
import 'package:skystream/features/title/application/other_player.dart'
    show OtherPlayerPage;
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_download.dart';
import 'package:skystream/features/title/application/title_found_ids.dart';
import 'package:skystream/features/title/application/title_handover.dart';
import 'package:skystream/features/title/application/title_launcher.dart';
import 'package:skystream/features/title/application/title_load.dart'
    show titleLoadProvider;
import 'package:skystream/features/title/application/title_names.dart';
import 'package:skystream/features/title/application/title_plan.dart'
    show isWhatWasAsked;
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_watch.dart'
    show titleWatchProvider;

part 'title_launch.g.dart';

/// One page's plays (plan 2J-9).
///
/// It is one page's own: `TitlePageKey` says why.
///
/// The plays go to `TitleLauncher`, and through it to the app's one
/// `PlayerGate`, which opens one player at a time, whatever page asks (plan 4A,
/// Task 4A-4; R6):
/// - a provider's title's at once ([playProvider]): the player asks the
///   provider for its links;
/// - any other's on the source picked in the page's sources panel ([play];
///   Ruling 2J-9).
///
/// With another player chosen in the settings they go there; what that asks and
/// tells goes through the page's [OtherPlayerPage] (plan 4E, Task 4E-11).
///
/// They open under the page's own scope, so one that waits opens nothing once
/// the page has gone. The page therefore holds this for as long as it is there,
/// also while it shows no play of it.
@riverpod
class TitleLaunch extends _$TitleLaunch {
  /// The page's own scope, made as it opens and cancelled as it goes ([build]).
  late CallScope _page;

  @override
  void build(TitleTarget target, Object routeKey) {
    final page = _page = CallScope();
    ref.onDispose(page.cancel);
  }

  /// The title's picture as the page shows it now, or none.
  LaunchPicture? Function()? _picture;

  /// Every player that opens from here on goes on with what [picture] gives as it
  /// opens (the owner, 27 December 2026).
  void opensFrom(LaunchPicture? Function() picture) => _picture = picture;

  /// The last logo of the title that the page has shown, or none.
  LaunchLogo? _logo;

  /// Every player that opens from here on shows [logo] until the film does.
  void namesWith(LaunchLogo logo) => _logo = logo;

  LaunchLook _look() => (picture: _picture?.call(), logo: _logo);

  /// Where [request] begins that somebody asked for from another device, and had
  /// begun there (`TitleSeed.left`), or null for where this device goes on.
  ///
  /// Who watched last counts: once it was watched here after that, its place here
  /// does. And it is the place of what was asked for alone, whatever else of the
  /// title is played from this page.
  LaunchStart? _askedStart(SourcesRequest request) {
    final seed = ref.read(titleLoadProvider(target, routeKey)).seed;
    if (seed == null || !seed.isAsked) return null;
    final left = seed.left;
    if (left == null || !isWhatWasAsked(request, seed.episode)) return null;
    final here = ref
        .read(titleWatchProvider(target, routeKey))
        ?.pointOf(request.episode);
    // A row without a place says nothing, however new it is.
    return here != null && here.positionMs > 0 && here.atMs >= left.atMs
        ? null
        : LaunchStart(left.place);
  }

  /// Waits for the ids that came with the page, and for nothing else that is looked for
  /// (`TitleFoundIds.whenCame`). False where the page has gone meanwhile.
  Future<bool> _waitForIds(Future<void> coming) async {
    await coming.timeout(_longestAsk, onTimeout: () {});
    return ref.mounted;
  }

  Future<void>? get _idsComing =>
      ref.read(titleFoundIdsProvider(target, routeKey).notifier).whenCame();

  /// Keeps by which address a plugin listed this title, where its details gave it
  /// another: what is watched is kept under theirs ([ListedTitles]).
  void _noteListing(SourcesRequest request) {
    if (target case final ProviderTitle listed) {
      final address = request.title.item.url;
      unawaited(ref.read(listedTitlesProvider.notifier).note(listed, address));
    }
  }

  /// Whether Play, or an episode, may open the title's sources now: not while
  /// the player is up, or opens (`TitleLauncher.mayOpenSources`). Otherwise OK
  /// pressed twice on a TV, whose second press lands on Play once focus is back
  /// on the page, opens a panel under the player, whose calls run while it
  /// plays. The refusal is said in the log, as [play]'s is, and as the
  /// developer page refuses before its picker opens (1E Rulings 46 and 61).
  bool mayOpenSources() => ref.read(titleLauncherProvider).mayOpenSources();

  /// Plays [request], this provider's title's, at once (plan 4A, Task 4A-4;
  /// R1): the player opens with no links, and asks the title's provider itself
  /// (`TitleLauncher.playProvider`). Nothing opens while the player is up, or
  /// opens, for this page or another. Another player starts [at] a place.
  ///
  /// It completes when the player closes, or at once when it opens none.
  Future<void> playProvider(
    SourcesRequest request, {
    required OtherPlayerPage prompts,
    Duration? at,
  }) async {
    if (_idsComing case final coming? when !await _waitForIds(coming)) return;
    final start = _askedStart(request);
    _noteListing(request);
    return ref
        .read(titleLauncherProvider)
        .playProvider(
          _named(request),
          ids: ref.read(titleFoundIdsProvider(target, routeKey)),
          page: _page,
          look: _look,
          start: start,
          prompts: prompts,
          at: start?.at ?? at,
        );
  }

  /// Plays [pick], picked in [request]'s sources panel: opens the internal
  /// player, the picked source first (`TitleLauncher.playPick`; Ruling 2J-9).
  /// Nothing opens while the player is up, or opens, for this page or another.
  /// Another player starts [at] a place.
  ///
  /// With a TMDB series' episode go the episodes around it that the page has by
  /// now ([handedEpisodesOf]).
  ///
  /// It completes when the player closes, or at once when it opens none.
  Future<void> play(
    SourcesRequest request,
    SourcesPick pick, {
    required OtherPlayerPage prompts,
    Duration? at,
  }) async {
    if (_idsComing case final coming? when !await _waitForIds(coming)) return;
    final start = _askedStart(request);
    _noteListing(request);
    return ref
        .read(titleLauncherProvider)
        .playPick(
          request,
          pick,
          handed: _handed(request),
          ids: ref.read(titleFoundIdsProvider(target, routeKey)),
          page: _page,
          look: _look,
          start: start,
          prompts: prompts,
          at: start?.at ?? at,
        );
  }

  /// Plays [copy], what is saved of [request], and asks nobody for a link
  /// (`TitleLauncher.playCopy`). [sourceName] is what the player calls it. The
  /// episodes around it go along, as with [play].
  ///
  /// It completes when the player closes, or at once when it opens none.
  Future<void> playCopy(
    SourcesRequest request,
    DownloadedCopy copy, {
    required String sourceName,
    required OtherPlayerPage prompts,
    Duration? at,
  }) async {
    if (_idsComing case final coming? when !await _waitForIds(coming)) return;
    final start = _askedStart(request);
    _noteListing(request);
    return ref
        .read(titleLauncherProvider)
        .playCopy(
          _named(request),
          copy,
          sourceName: sourceName,
          handed: _handed(request),
          ids: ref.read(titleFoundIdsProvider(target, routeKey)),
          page: _page,
          look: _look,
          start: start,
          prompts: prompts,
          at: start?.at ?? at,
        );
  }

  /// How long a play waits to hear what is saved of a title that has just come.
  static const Duration _longestAsk = Duration(milliseconds: 300);

  /// Whether another player is chosen in the settings.
  bool playsElsewhere() => ref.read(titleLauncherProvider).playsElsewhere;

  /// Looks for the file of [request], which plays before any link (4E-R11;
  /// `TitleLauncher.lookForSaved`). Null, and nothing is asked or waited for,
  /// where nothing of it is saved.
  ///
  /// Of a film that was sent in several copies any that is saved will do, unless
  /// the person has picked this one, and it [isNamed].
  Future<SavedFound>? lookForSaved(
    SourcesRequest request, {
    bool isNamed = false,
  }) {
    final saves = ref.read(titleSavesProvider(target, routeKey));
    final downloads = ref.read(titleDownloadsProvider);
    if (saves == null || downloads == null) return null;
    ({Episode? entry})? of(TitleSavesState saves) =>
        saves.savedOf(request.episode, isNamed: isNamed);
    if (saves.isKnown && of(saves) == null) return null;
    return ref.read(titleLauncherProvider).lookForSaved(() async {
      final saved = of(
        saves.isKnown
            ? saves
            : saves.knowing(
                await downloadsNow(downloads, saves.item, limit: _longestAsk),
              ),
      );
      if (saved == null) return null;
      final (:entry) = saved;
      return (
        // The first entry is what a film plays anyway. A film that names one is
        // another of its copies.
        request:
            entry == null ||
                request.episode == null &&
                    identical(entry, request.title.item.episodes?.firstOrNull)
            ? request
            : SourcesRequest(title: request.title, episode: entry),
        copy: await downloads.copyOf(saves.item, entry),
      );
    });
  }

  /// [request] with the names and pictures that were found for the title's episodes
  /// ([TitleNames]), for the player to show, now and for those that come next.
  ///
  /// One that is saved goes as it was sent: its file can be known by that name
  /// (`downloadRowFor`). So do all, while nobody knows what is saved.
  SourcesRequest _named(SourcesRequest request) {
    final names = ref.read(titleNamesProvider(target, routeKey));
    if (names.isEmpty) return request;
    final saves = ref.read(titleSavesProvider(target, routeKey));
    if (saves != null && !saves.isKnown) return request;
    // Asked of each only where something is: it looks through the whole list.
    final hasSaved = saves != null && !saves.isEmpty;
    bool isSaved(Episode it) => hasSaved && saves.stateOf(it) != null;
    final SourcesRequest(:title, :episode, :purpose) = request;
    return SourcesRequest(
      title: LoadedTitle(
        names.on(title.item, stay: isSaved),
        title.origin,
        facts: title.facts,
      ),
      episode: episode == null || isSaved(episode)
          ? episode
          : names.of(episode),
      purpose: purpose,
    );
  }

  /// What the player is handed besides [request]'s episode: nothing while it has
  /// no way to find another one's links.
  HandedEpisodes? _handed(SourcesRequest request) {
    final episode = request.episode;
    if (episode == null || request.title.origin is! TmdbOrigin) return null;
    if (ref.read(episodeLinksProvider) == null) return null;
    final seasons = ref.read(titleSeasonsProvider(target, routeKey));
    return seasons == null
        ? null
        : handedEpisodesOf(seasons, episode, now: clock.now());
  }
}
