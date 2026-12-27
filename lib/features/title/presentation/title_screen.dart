import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        FormFactor,
        NfToast,
        NfToasts,
        afterFrameFocus;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        Episode,
        LibraryTab,
        ProviderTitle,
        SettingsPage,
        StremioTitle,
        TitleTarget,
        TmdbTitle;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/bookmark_add.dart' show BookmarkAdds;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show ExtensionProblem;
import 'package:skystream/common/extensions/sources_calls.dart' show FindersOn;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show
        AniListNoSources,
        AniListOrigin,
        LoadedTitle,
        ProviderOrigin,
        SavedOrigin;
import 'package:skystream/common/l10n/anilist_no_sources_text.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/playback/picture_decoders.dart'
    show pictureDecodersProvider;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopIdOf;
import 'package:skystream/common/widgets/wifi_sign_in_or.dart'
    show AsksForSignIn, openWifiSignIn;
import 'package:skystream/features/title/application/debrid_news.dart';
import 'package:skystream/features/title/application/title_checks.dart'
    show checkEndedAt;
import 'package:skystream/features/title/application/title_first.dart'
    show TitleFirst;
import 'package:skystream/features/title/application/title_launcher.dart'
    show NothingSaved, SavedFile, SavedOutOfReach;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_plan.dart'
    show isWhatWasAsked;
import 'package:skystream/features/title/application/title_shelf.dart'
    show TitleShelfState;
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart';
import 'package:skystream/features/title/presentation/debrid_refused.dart';
import 'package:skystream/features/title/presentation/episode_list.dart';
import 'package:skystream/features/title/presentation/overlay_opener.dart'
    show isOnTop;
import 'package:skystream/features/title/presentation/play_elsewhere.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_actions.dart'
    show bookmarkStop, titlePlayStop;
import 'package:skystream/features/title/presentation/title_auto_play.dart';
import 'package:skystream/features/title/presentation/title_by_hand.dart';
import 'package:skystream/features/title/presentation/title_episodes.dart';
import 'package:skystream/features/title/presentation/title_find_actions.dart'
    show titleFindStreamsStop;
import 'package:skystream/features/title/presentation/title_links.dart';
import 'package:skystream/features/title/presentation/title_page_tv.dart';
import 'package:skystream/features/title/presentation/title_page_view.dart';
import 'package:skystream/features/title/presentation/title_sources_search.dart';
import 'package:skystream/features/title/presentation/title_states.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The stop id of the page's Back button. The focus memory keeps a stop by its
/// id, and the tests name it, so it stays as it is.
const String _backStop = 'title-back';

/// Whether [stop] may go when the page shows something else: Play, what a state
/// offers, and all of the box of the site checks.
bool _goes(String stop) => _going.contains(stop) || isTitleChecksStop(stop);

final Set<String> _going = {
  titlePlayStop,
  titleFindStreamsStop,
  for (final offer in TitleOffer.values) offer.stop,
};

/// The title page of [target] (plan 4B): what the card that opened it knew of the
/// title, then the title loaded from its own provider or add-on.
///
/// This is what the page does; how it looks is [TitlePageView]'s, and on a TV
/// [TitlePageTv]'s. Its state is in pieces, and each part of the page hears only
/// what it shows ([TitlePageKey]): the title, its seasons and episodes, its plan,
/// its plays. So a season that lands builds the episodes again, and nothing over
/// them.
///
/// ## What it shows
///
/// - **Loading,** until what Play plays is known (`TitleShelf`), so that nothing
///   is shown and then taken back. Play stands there from the first frame, and a
///   press waits for the plan (`TitlePress`).
/// - **The title.** A series has its seasons and episodes; a film or a live
///   channel that was sent in several copies has those ([sourcesOf]). A title
///   that nothing plays yet, or that nobody here can play, says so ([_noteOf]).
/// - **Why there is none,** and the one thing that helps ([titleNoticeOf]).
///
/// ## What plays
///
/// Play and an episode of a provider's title play at once (plan 4A, R1), and a
/// Stremio title's what its own add-on has, where that has its links (4D-R9). Any
/// other title opens its links first, and the one picked there plays
/// ([TitleLinks]).
/// Leaving the page plays nothing. A page opened to play presses Play by itself,
/// once ([TitleAutoPlay]).
///
/// What else a person does with a series' episodes, marking them, one or many, is
/// [EpisodesByHand]'s.
///
/// ## Focus
///
/// The stops are Play's `title-play`, `title-find-streams`, `title-back` (never on
/// a TV, whose remote has the key), a state's own ([TitleOffer]), the seasons' `title-season-<n>`,
/// the episodes' ([episodeStops]) and [seasonRetryStop]. When the one with the
/// focus goes with a change of the page's state, the focus goes to what the page
/// offers now ([_TitlePageState._onLoad]).
class TitleScreen extends StatefulWidget {
  const TitleScreen({super.key, required this.target, this.autoPlay = false});

  /// The title the page shows.
  final TitleTarget target;

  /// Whether the page plays its title as it opens, once ([TitleAutoPlay]).
  final bool autoPlay;

  @override
  State<TitleScreen> createState() => _TitleScreenState();
}

/// Reads the key of the page's route, once for the whole page ([TitlePageKey]).
///
/// Reading it makes this state depend on the route, so it is built again at
/// every push and pop over the page. It then gives back the page it has, and
/// nothing of that is built.
class _TitleScreenState extends State<TitleScreen> {
  _TitlePage? _shown;

  @override
  Widget build(BuildContext context) {
    final page = TitlePageKey(widget.target, FocusMemory.routeKeyOf(context));
    final shown = _shown;
    if (shown != null && shown.page == page) return shown;
    return _shown = _TitlePage(
      key: ValueKey(page),
      page: page,
      // The route says so for as long as it is there. It was meant once.
      autoPlay: widget.autoPlay && shown == null,
    );
  }
}

/// The page that the [TitleScreen] at [screen] shows, for a test or a suite,
/// which finds a page by its widget and reads its state by this.
@visibleForTesting
TitlePageKey titlePageOf(Element screen) =>
    ((screen as StatefulElement).state as _TitleScreenState)._shown!.page;

/// The page [page] names: its header, and what stands under it.
class _TitlePage extends ConsumerStatefulWidget {
  const _TitlePage({super.key, required this.page, required this.autoPlay});

  final TitlePageKey page;

  final bool autoPlay;

  @override
  ConsumerState<_TitlePage> createState() => _TitlePageState();
}

class _TitlePageState extends ConsumerState<_TitlePage>
    with EpisodesByHand, TitleSourcesSearch, TitleLinks, AsksForSignIn {
  @override
  TitlePageKey get page => widget.page;

  @override
  bool get showsFocus => focusShowsIn<_TitlePageState>(this);

  /// What the bookmark adds of the page's posters run under: cancelled as the
  /// page goes.
  final CallScope _adds = CallScope();

  /// A press that waits goes as the app does: whoever has left it for another
  /// would have the player open behind their back.
  late final AppLifecycleListener _app = AppLifecycleListener(
    onHide: () => ref.read(page.press.notifier).drop(),
  );

  @override
  void initState() {
    super.initState();
    _app;
    // The second of two quick presses on what opened the page to play would press
    // the button that finds its links, and take the play back.
    if (widget.autoPlay && (isStremio || sourcesKey != null)) {
      ref.read(titleSecondPressProvider(page)).begin();
    }
    // The first list of links waits for this answer, and Android takes its time
    // over it. So it is asked for as soon as the page shows. It is kept.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(pictureDecodersProvider.future).ignore();
    });
  }

  /// Play was pressed: what it plays starts now, or as soon as that is known
  /// (`TitlePress`), and on a Stremio title once its own add-on has said what it
  /// has (`TitleOwnLinks`).
  @override
  void pressPlay() {
    if (_looksForPlay) return;
    if (isStremio && !ref.read(page.launch.notifier).mayOpenSources()) return;
    _pressPlay(byItself: false);
  }

  /// The page was opened to play. A Stremio title without a Play then does
  /// nothing: the links of all add-ons open only when they are asked for. They are
  /// where somebody asked for exactly this title from somewhere else, who sees
  /// nothing of this page (`TitleSeed.isAsked`).
  Future<void> _playByItself(bool Function() isWanted) async {
    if (ref.read(page.load).seed?.isAsked ?? false) {
      if (isStremio && !ref.read(page.launch.notifier).mayOpenSources()) return;
      return _pressPlay(byItself: false, isAsked: true);
    }
    if (!isStremio) return pressPlay();
    bool hasPlay() => ref.read(page.first)?.hasPlay ?? false;
    if (!hasPlay()) {
      // What is saved gives it one, a moment after the page has opened.
      await ref.read(page.savedBefore.notifier).whenKnown();
      if (!mounted || !isWanted() || !hasPlay()) return;
    }
    _pressPlay(byItself: true);
  }

  /// Whether the file of what Play plays is looked for. Another press of Play
  /// leaves that alone.
  bool _looksForPlay = false;

  /// Presses Play. What is saved of what it plays comes first, unless
  /// [asksLinks]: it has been looked for then. Where it [isAsked] for from somewhere
  /// else, nothing plays but what was asked for.
  void _pressPlay({
    required bool byItself,
    bool asksLinks = false,
    bool isAsked = false,
  }) {
    void play(
      PlayThis plan,
      Future<void>? Function(SourcesRequest, Duration?) links,
    ) {
      final request = _requestOf(plan.episode);
      if (request == null) return;
      if (isAsked &&
          !isWhatWasAsked(request, ref.read(page.load).seed?.episode)) {
        return;
      }
      final at = _placeOf(plan.resume);
      if (asksLinks) {
        unawaited(links(request, at));
      } else {
        unawaited(_playSaved(request, at, orElse: () => links(request, at)));
      }
    }

    ref
        .read(page.press.notifier)
        .press(
          (plan) => play(plan, (request, at) {
            // Its own add-on wasn't asked for what is said to be saved.
            if (isStremio &&
                !asksLinks &&
                ref.read(page.own.notifier).mayHave(plan.episode)) {
              _pressPlay(byItself: byItself, asksLinks: true, isAsked: isAsked);
              return null;
            }
            return isStremio && byItself ? null : _playLinks(request, at);
          }),
          own: isStremio
              ? (
                  isOnTop: _isOnTop,
                  // No add-on is waited for while it isn't known: without a
                  // network none answers, and the file may be here.
                  isSaved: (plan) =>
                      !asksLinks &&
                      (ref.read(page.saves)?.maySave(plan.episode) ?? false),
                  play: (plan, pick) => play(
                    plan,
                    (request, at) =>
                        playOwn(request, pick, at: at, byItself: byItself),
                  ),
                )
              : null,
          byItself: byItself,
        );
  }

  /// Whether what a play of [episode] plays, or of the film for null, is saved:
  /// itself where the person has picked it, and it [isNamed].
  bool _isSaved(Episode? episode, {bool isNamed = false}) =>
      ref.read(page.saves)?.savedOf(episode, isNamed: isNamed) != null;

  bool _isOnTop() => mounted && isOnTop(context);

  @override
  bool playsEpisode(Episode episode) =>
      _isSaved(episode, isNamed: true) ||
      (isStremio
          ? ref.read(page.own.notifier).mayHave(episode)
          : sourcesKey == null);

  @override
  void playEpisode(Episode episode) {
    final request = _requestOf(episode);
    if (request == null) return;
    final asksOwn = isStremio && ref.read(page.own.notifier).mayHave(episode);
    if (asksOwn) {
      // It is looked for already.
      if (ref.read(page.own).opening == episode) return;
      if (!ref.read(page.launch.notifier).mayOpenSources()) return;
    }
    final at = _placeOf(ref.read(page.watch)?.resumeIn(episode));
    ref.read(page.press.notifier).drop();
    unawaited(
      _playSaved(
        request,
        at,
        isNamed: true,
        orElse: () {
          if (!asksOwn) return _playLinks(request, at);
          ref
              .read(page.own.notifier)
              .press(
                request,
                isOnCard: true,
                isOnTop: _isOnTop,
                then: (pick) => unawaited(playOwn(request, pick, at: at)),
              );
          return null;
        },
      ),
    );
  }

  SourcesRequest? _requestOf(Episode? episode) => switch (ref.read(page.load)) {
    TitleLoaded(:final title) => SourcesRequest(title: title, episode: episode),
    _ => null,
  };

  /// Where [resume] says that it was left, which another player is told; ours
  /// knows it by itself.
  static Duration? _placeOf(ResumeAt? resume) =>
      resume == null ? null : Duration(milliseconds: resume.positionMs);

  /// Plays what is saved of [request], from [at] on, before any link, and asks
  /// nobody (4E-R11). Of a film in several copies any will do, unless the person
  /// has picked this one, and it [isNamed].
  ///
  /// The look at the file is a press that waits: a card that sleeps takes its
  /// time, the page says that something opens, and the person can take it back.
  ///
  /// [orElse] plays the links, where nothing is saved or its file can't be had.
  /// That is said then, before anything opens; but the app shows no toast over
  /// its own player, which a provider's title opens at once, so there it is said
  /// as that closes. Without a network there are no links.
  Future<void> _playSaved(
    SourcesRequest request,
    Duration? at, {
    bool isNamed = false,
    required Future<void>? Function() orElse,
  }) async {
    final launch = ref.read(page.launch.notifier);
    void say() {
      if (!mounted) return;
      NfToasts.of(context)
          .show(NfToast(AppLocalizations.of(context)!.titleCopyOutOfReach));
    }

    final look = launch.lookForSaved(request, isNamed: isNamed);
    if (look == null) {
      if (request.title.origin is SavedOrigin) return say();
      return orElse();
    }
    _looksForPlay = !isNamed;
    final found = await ref
        .read(page.press.notifier)
        .waitFor(look, onCard: isNamed ? request.episode : null);
    if (!isNamed) _looksForPlay = false;
    if (found == null || !_isOnTop()) return;
    switch (found) {
      case SavedFile(:final request, :final copy):
        await playCopy(request, copy, at);
      // Of a title that stands in as it was saved there is nothing else.
      case NothingSaved() || SavedOutOfReach()
          when request.title.origin is SavedOrigin:
        say();
      case NothingSaved():
        await orElse();
      case SavedOutOfReach(hasNetwork: false):
        say();
      case SavedOutOfReach():
        final isLater =
            request.title.origin is ProviderOrigin && !launch.playsElsewhere();
        if (!isLater) say();
        await orElse();
        if (isLater) say();
    }
  }

  /// A provider's title plays at once: the player asks the provider for its
  /// links (`TitleLaunch.playProvider`; plan 4A, R1). Any other title opens
  /// its sources first ([openLinks]).
  Future<void> _playLinks(SourcesRequest request, Duration? at) =>
      request.title.origin is ProviderOrigin
      ? ref
            .read(page.launch.notifier)
            .playProvider(request, prompts: PlayElsewhere(context), at: at)
      : openLinks(request, at: at);

  @override
  void openTitleLinks() => _openLinks(null, null);

  @override
  void openLinksOf(Episode? episode) {
    ref.read(page.press.notifier).drop();
    _openLinks(episode, ref.read(page.watch)?.resumeIn(episode));
  }

  void _openLinks(Episode? episode, ResumeAt? resume) {
    final request = _requestOf(episode);
    if (request != null) unawaited(_playLinks(request, _placeOf(resume)));
  }

  @override
  void dispose() {
    _app.dispose();
    _adds.cancel();
    super.dispose();
  }

  /// Goes to the page of Settings where the title's extension can be put
  /// right: its own system's, where that system is switched on too.
  void _openExtensions() =>
      ref.read(appNavigatorProvider).openSettings(switch (page.target) {
        ProviderTitle(:final plugin) => SettingsPage.of(plugin.system),
        // No one extension is missing where any of several may answer.
        StremioTitle() ||
        TmdbTitle() ||
        AniListTitle() => SettingsPage.extensions,
      });

  @override
  void loadAgain() {
    final loader = ref.read(page.load.notifier);
    ref.read(page.load) is TitleLoaded ? loader.reload() : loader.retry();
  }

  /// Does what a state of the page offers.
  void _take(TitleOffer offer) {
    final navigator = ref.read(appNavigatorProvider);
    switch (offer) {
      case TitleOffer.retry:
        loadAgain();
      case TitleOffer.verify:
        if (ref.read(page.load).ofLoad case TitleFailed(
          problem: ExtensionProblem(:final host?),
        )) {
          unawaited(ref.read(page.checks.notifier).verify(host));
        }
      case TitleOffer.extensions:
        _openExtensions();
      case TitleOffer.addons:
        navigator.openSettings(SettingsPage.stremioDiscover);
      case TitleOffer.downloads:
        navigator.openLibrary(LibraryTab.downloads);
      case TitleOffer.signIn:
        unawaited(openWifiSignIn(context, ref));
      case TitleOffer.tmdbKey:
        unawaited(askForKey());
    }
  }

  /// The title as it was shown last. It stays while it loads again, and when it
  /// then doesn't come: whatever becomes of a load, what is known stays.
  LoadedTitle? _known;

  /// What the page showed last, as far as it can take a button away.
  (TitleViewState, TitleFirst?, {bool hasNone, bool wantsSignIn})? _shown;

  /// Whether the way to Stremio's add-ons stood there while the title loaded.
  bool _offeredAddons = false;

  /// Whether that button has the focus only because a Retry was pressed, which
  /// goes while the title loads again.
  bool _isFromRetry = false;

  /// Puts the focus where it belongs when the page is about to show something
  /// else and what has it goes with that: on the same button where [offers] has
  /// it again, else on what [offers] there are, else on Bookmark, else on Back;
  /// and while the title loads again, on Play. A Retry that comes back has it
  /// again, where the way to an add-on kept it meanwhile.
  void _keepFocus(Iterable<TitleOffer> offers) {
    if (!showsFocus) return;
    final had = stopIdOf(FocusManager.instance.primaryFocus);
    if (had == null || !_goes(had)) return;
    final routeKey = page.routeKey;
    final engine = FocusEngine.of(context);
    final goesBack =
        _isFromRetry &&
        had == TitleOffer.addons.stop &&
        offers.contains(TitleOffer.retry);
    afterFrameFocus(() {
      // The links have opened over the page, and have the focus.
      if (!_isOnTop()) return;
      // It is there still, as Play is once the title has loaded.
      final isThere = stopIdOf(FocusManager.instance.primaryFocus) == had;
      if (isThere && !goesBack) return;
      for (final stop in [
        if (goesBack) TitleOffer.retry.stop,
        // It has moved, as Retry does while the Wi-Fi wants a sign-in.
        if (offers.any((offer) => offer.stop == had)) had,
        titlePlayStop,
        titleFindStreamsStop,
        titleChecksVerifyStop,
        for (final offer in offers) offer.stop,
        bookmarkStop,
        _backStop,
        titleLeaveStop,
      ]) {
        if (!engine.focusStop(routeKey, stop)) continue;
        _isFromRetry =
            (had == TitleOffer.retry.stop || had == TitleOffer.signIn.stop) &&
            stop == TitleOffer.addons.stop;
        return ref.read(titleSecondPressProvider(page)).begin();
      }
    }, requestFrame: true);
  }

  /// Asks the shown season, [season], again, after it failed to load. It keeps
  /// the focus where [retrySeasonOf] says. A tap hides focus first, and moves
  /// none.
  void _retrySeason(int season) => retrySeasonOf(
    context,
    ref,
    page,
    season,
    routeKey: page.routeKey,
    hasFocus:
        showsFocus &&
        stopIdOf(FocusManager.instance.primaryFocus) == seasonRetryStop,
  );

  @override
  Widget build(BuildContext context) {
    // The page holds its plays for as long as it is there, whatever it shows.
    // Only the parts that show them hear them.
    ref
      ..listen(page.launch, (_, _) {})
      // Without a listener it would forget what there is to take back.
      ..listen(page.marks, (_, _) {})
      // Watched, and never built again for it: only what a widget watches rests
      // while the page is covered, and a press that waits is dropped then.
      ..watch(page.press.select((_) => null))
      // So does the search for the ids that the title came without.
      ..watch(page.foundIds.select((_) => null))
      ..watch(titleSecondPressProvider(page))
      // What is saved plays first, also where no control shows it.
      ..watch(page.saves.select((_) => null))
      ..listen(debridNewsProvider, (_, service) {
        if (service == null) return;
        if (!ref.read(debridNewsProvider.notifier).take()) return;
        final navigator = ref.read(appNavigatorProvider);
        NfToasts.of(context).show(
          debridRefusedToast(
            context,
            service,
            openSettings: () =>
                navigator.openSettings(SettingsPage.accountsDebrid),
          ),
        );
      })
      // Its Download opens the links that can be saved.
      ..listen(page.linksWanted, (_, wanted) {
        if (wanted case (:final request, :final together)) {
          unawaited(openLinks(request, together: together));
        }
      });
    // What the page shows of the title is what was saved of it, for as long as the
    // title itself doesn't come: nobody is asked for links then.
    final instead = ref.watch(
      page.load.select((load) => load is TitleLoaded ? load.instead : null),
    );
    if (instead case TitleFailed(isOffline: true)) {
      // As in the slot of a page that has nothing to show ([TitleSlot]).
      ref.watch(page.waitsForNetwork.select((_) => null));
    }
    final sources = instead == null ? sourcesKey : null;
    restSources(isResting: instead != null);
    // The search may start before the section that shows it stands there.
    if (sources != null) ref.watch(page.sources.select((_) => null));
    // What a press waits for must not end while the buttons are made anew.
    if (isStremio) ref.watch(page.own.select((_) => null));
    // A title shows once it is known what Play plays and which season that is
    // in, so that neither is shown and then taken back.
    final isReady = ref.watch(page.shelf.select((shelf) => shelf != null));
    final load = switch (ref.watch(page.load)) {
      TitleLoaded(:final seed) when !isReady => TitleLoading(
        name: page.target.name,
        seed: seed,
      ),
      final load => load,
    };
    if (load case TitleLoaded(:final title)) _known = title;
    final form = FormFactor.of(context);
    // Bookmark keeps what was pressed when the window's layout changes, as Play
    // does.
    if (!form.isTv) ref.listen(page.bookmark, (_, _) {});
    final l10n = AppLocalizations.of(context)!;
    final first = watchFirst();
    final hasNone =
        load is TitleLoaded && ref.watch(page.shelf.select(_hasNoEpisodes));
    var note = _noteOf(load, l10n);
    // Nobody who is on has sources for it: the way to somebody who has. Where
    // nobody is on who has links at all, that is known before the title has come,
    // and the button stands from then on, also when the title doesn't come: on a
    // TV it is the first one, and has the focus, and on a phone it would go from
    // under a finger. It never comes with a failure. Else the title may bring an
    // id that somebody finds it by. While extensions are off for this launch it
    // isn't known at all.
    final isSafeStart = ref.watch(safeStartDecisionProvider).skipExtensions;
    final isComing = load is TitleLoading || load is TitleWaiting;
    final isLacking = switch (load) {
      TitleLoaded() => !hasNone,
      _ when isSafeStart || !isComing && !_offeredAddons => false,
      _ => ref.watch(
        page.finders.select(
          (it) =>
              !it.mayFind &&
              it.addonsOn != FindersOn.links &&
              it.scrapersOn != FindersOn.links,
        ),
      ),
    };
    final lacksAddon =
        isStremio &&
        isLacking &&
        first != null &&
        !first.hasPlay &&
        !first.hasFind &&
        instead == null &&
        note == null;
    if (isComing) _offeredAddons = lacksAddon;
    if (lacksAddon && load is TitleLoaded) {
      note = isSafeStart
          ? l10n.extensionsOffThisLaunch
          : l10n.titleNoAddonHasIt;
    }
    final noteOffer = lacksAddon && !isSafeStart ? TitleOffer.addons : null;
    // A title that is still to come, say, says that, and not that it has none.
    final lists = _listsEpisodes(load) && !(hasNone && note != null);
    final hasSeasons = lists && ref.watch(page.shelf.select(_hasSeasons));
    // Where nobody is on who has direct links, no line says why there are none.
    final check = ref.watch(
      page.checks.select((it) => checkEndedAt(load.ofLoad, it.rows)),
    );
    final wantsSignIn = isSignInWanted(
      hasFailed: mayWantSignIn(load.ofLoad, check),
      onSignedIn: loadAgain,
    );
    final saved = instead == null || load is! TitleLoaded
        ? null
        : savedNoticeOf(
            instead,
            page.target,
            l10n,
            wantsSignIn: wantsSignIn,
            check: check,
          );
    final why = hasNone && sourcesKey != null ? _whyNoEpisodes(load) : null;
    final hasLinksPlace = ref.watch(page.finders.select((it) => it.hasPlace));
    final notice = why != null && !hasLinksPlace
        ? noEpisodesBecause(l10n, why)
        : hasNone && note == null
        ? noEpisodesNotice(l10n)
        : titleNoticeOf(
            load,
            page.target,
            l10n,
            isSaved: ref.watch(page.savedBefore.select((it) => it ?? false)),
            wantsSignIn: wantsSignIn,
            check: check,
          );
    final shows = (load, first, hasNone: hasNone, wantsSignIn: wantsSignIn);
    if (_shown != null && _shown != shows) {
      _keepFocus([...?notice?.offers, ?noteOffer, ...?saved?.offers]);
    }
    _shown = shows;
    Widget seasonsOf({required bool isInColumn}) =>
        TitleSeasonChips(page: page, mayHavePosters: isInColumn);
    final episodes = lists
        ? TitleEpisodes(
            page: page,
            waits: waits,
            onPlay: pressEpisode,
            onOptions: openMenu,
            onUndo: undo,
            onSelect: pressSelect,
            selectionBar: form.isTv ? selectionToolbar : null,
            onRetry: _retrySeason,
          )
        : null;
    final view = form.isTv
        ? TitlePageTv(
            page: page,
            load: load,
            known: _known,
            // A TMDB or an AniList title says it where its direct links would be.
            note: sources == null ? note : null,
            noteOffer: noteOffer,
            notice: notice,
            saved: saved,
            onPlay: pressPlay,
            onOffer: _take,
            seasons: hasSeasons ? seasonsOf(isInColumn: false) : null,
            episodes: episodes,
            sources: sources,
            first: first,
            links: linksOf(isBeside: true),
            onFind: findOrSearch,
          )
        : TitlePageView(
            page: page,
            load: load,
            known: _known,
            // A TMDB or an AniList title says it where its direct links would be.
            note: sources == null ? note : null,
            noteOffer: noteOffer,
            notice: notice,
            saved: saved,
            hasEpisodes: load is TitleLoaded
                ? lists && titleKindOf(load.title) == TitleKind.series
                // Without its details nothing stands beside its story.
                : isSeriesToCome(page.target, load) &&
                      (notice == null || sourcesKey == null),
            onPlay: pressPlay,
            onOffer: _take,
            seasons: hasSeasons ? seasonsOf : null,
            episodes: episodes,
            sources: sources,
            first: first,
            links: linksOf,
            onFind: findOrSearch,
            dock: lists ? selectionToolbar : null,
          );
    final name = load.name ?? _known?.item.title;
    final shown = handled(
      BookmarkAdds(
        scope: _adds,
        host: context,
        // What the page is called as it opens. It stands on the whole page: its
        // heading is out of the tree where the page is scrolled, and would name
        // it late. The node comes with its name: Android says each page once, as
        // its node comes, and then nothing where it had no name.
        child: Semantics(
          scopesRoute: name != null,
          namesRoute: name != null,
          explicitChildNodes: true,
          label: name,
          child: view,
        ),
      ),
    );
    if (!widget.autoPlay) return shown;
    return TitleAutoPlay(
      page: page,
      // Find sources takes it back itself, but for the press that opened the page.
      stops: const {titlePlayStop, titleFindStreamsStop, titleChecksVerifyStop},
      onPlay: _playByItself,
      child: shown,
    );
  }
}

/// Whether [shelf] has seasons to choose from.
bool _hasSeasons(TitleShelfState? shelf) =>
    shelf != null && shelf.seasons.length >= 2;

/// Whether the series of [shelf] came without an episode, in any season.
bool _hasNoEpisodes(TitleShelfState? shelf) =>
    shelf != null &&
    shelf.kind == TitleKind.series &&
    shelf.seasons.length < 2 &&
    shelf.shown.count == 0 &&
    !shelf.loading &&
    shelf.failed == null;

/// Whether the page of what has loaded lists what there is to play: a series'
/// episodes, or the copies a film or a live channel was sent in, under Play.
bool _listsEpisodes(TitleViewState load) =>
    load is TitleLoaded &&
    (titleKindOf(load.title) == TitleKind.series ||
        sourcesOf(load.title).isNotEmpty);

/// Why the page of an anime that is out has no episodes, or null.
AniListNoSources? _whyNoEpisodes(TitleViewState load) => switch (load) {
  TitleLoaded(:final title) when !title.item.comingSoon =>
    switch (title.origin) {
      AniListOrigin(:final why) => why,
      _ => null,
    },
  _ => null,
};

/// Why the title has nothing to play, said in its Play's place, which it lacks,
/// or null: it isn't out yet, or it is an AniList title shown from AniList's own
/// details (Ruling 3K-16).
String? _noteOf(TitleViewState load, AppLocalizations l10n) => switch (load) {
  TitleLoaded(:final title) when title.item.comingSoon => l10n.comingSoon,
  TitleLoaded(:final title) => switch (title.origin) {
    AniListOrigin(:final why) => aniListNoSourcesText(l10n, why),
    _ => null,
  },
  _ => null,
};
