import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FormFactor, NfToast, NfToasts, afterFrameFocus;
import 'package:sky_core/sky_core.dart'
    show Episode, StreamResult, StremioTitle;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show AniListNoSources, AniListOrigin;
import 'package:skystream/common/net/wifi_sign_in.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShows, stopIdOf;
import 'package:skystream/features/settings/settings.dart' show showTmdbKeyForm;
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_download.dart'
    show SavedTogether;
import 'package:skystream/features/title/application/title_finders.dart'
    show DirectLinksAsk, DirectLinksCard, DirectLinksMissing, DirectLinksPlace;
import 'package:skystream/features/title/application/title_first.dart'
    show TitleFirst;
import 'package:skystream/features/title/application/title_play.dart'
    show addonUrlOf;
import 'package:skystream/features/title/application/title_sources.dart'
    show SourcesSlot, TitleSourcesState;
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;
import 'package:skystream/features/title/domain/play_plan.dart'
    show PlayNothing;
import 'package:skystream/features/title/presentation/download_press.dart'
    show linkDownloadPressedProvider;
import 'package:skystream/features/title/presentation/episode_picker.dart';
import 'package:skystream/features/title/presentation/overlay_opener.dart'
    show Opener;
import 'package:skystream/features/title/presentation/play_elsewhere.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/sources_panel.dart';
import 'package:skystream/features/title/presentation/sources_saving.dart'
    show PanelDownloads;
import 'package:skystream/features/title/presentation/title_direct_links.dart';
import 'package:skystream/features/title/presentation/title_find_actions.dart'
    show titleFindStreamsStop;
import 'package:skystream/features/title/presentation/title_sources_search.dart';
import 'package:skystream/features/title/presentation/title_sources_section.dart';
import 'package:skystream/features/title/presentation/title_words.dart'
    show downloadNameOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How a title page comes to the links of a title that no provider has given it:
/// by the panel that lists them, on a TMDB or an AniList title by its Available
/// Sources, and on a Stremio title by what its own add-on has (plan 4A; plan 4D,
/// 4D-R5, R8 and R9, and overview R12).
mixin TitleLinks<W extends ConsumerStatefulWidget>
    on ConsumerState<W>, TitleSourcesSearch<W> {
  /// Presses Play: what it plays starts now, or as soon as that is known.
  void pressPlay();

  /// The section of its sources, which only some titles have.
  late final GlobalKey<TitleSourcesSectionState>? sourcesKey =
      TitleSourcesSection.isOn(page.target) ? GlobalKey() : null;

  /// Whether the page's sources panel is open, the question which episode it is
  /// for, or the form for a TMDB key, from its open until it has closed: one at a
  /// time.
  bool _panelOpen = false;

  /// Until when the word on where the sources are is up.
  DateTime? _saidUntil;

  /// Whether the title is Stremio's, whose own add-on may have its links.
  late final bool isStremio = page.target is StremioTitle;

  /// Which main buttons a title has that no provider gave, which the page is built
  /// again for; null until that is known, and for a provider's.
  TitleFirst? watchFirst() =>
      isStremio || sourcesKey != null ? ref.watch(page.first) : null;

  /// Opens [request]'s sources panel, and plays the source picked there, from
  /// [at] on (`TitleLaunch.play`, plan 2J-9). Nothing opens while the player is
  /// up, or opens (`TitleLaunch.mayOpenSources`), and a panel closed with no pick,
  /// or a page that went meanwhile, plays nothing.
  ///
  /// Nor does anything open while the page's panel is open: OK pressed twice
  /// inside one frame, as on a TV stick in a long frame, or from a remote
  /// that sends its code twice, lands on Play both times, since focus moves
  /// into the panel only once a frame has built it. A second panel would
  /// stay under the first, its calls running on under the player (the final
  /// review's M1, as Ruling 2J-52 closed the later window).
  ///
  /// On a TMDB or an AniList title nothing opens while nobody is on who finds
  /// links, or when nobody could be asked for it: the page has its sources, and
  /// says so.
  ///
  /// A link that is saved there is for all that are saved [together].
  Future<void> openLinks(
    SourcesRequest request, {
    Duration? at,
    SavedTogether? together,
  }) async {
    if (sourcesKey != null &&
        (!ref.read(page.finders).mayFind || _hasNoIds(request))) {
      return _sayWhereSourcesAre();
    }
    final launch = ref.read(page.launch.notifier);
    if (_panelOpen || !launch.mayOpenSources()) return;
    final SourcesPick? pick;
    final opener = Opener();
    StreamResult? begun;
    _panelOpen = true;
    // The panel asks for links, and the player that a pick opens for its film:
    // the search of the page's sources leaves them the device.
    coverSources(isCovered: true);
    _holdOwn(isHeld: true);
    try {
      try {
        pick = await openSourcesPanel(
          context,
          request,
          downloads: _downloadsOf(
            request,
            together == null
                ? null
                : (count: together.count, follow: (link) => begun = link),
          ),
        );
      } finally {
        _panelOpen = false;
      }
      if (begun case final link?) {
        // As if the panel had never lain over it.
        opener.focus();
        together!.follow(link);
      }
      if (pick == null || !mounted) return;
      await launch.play(request, pick, prompts: PlayElsewhere(context), at: at);
    } finally {
      coverSources(isCovered: false);
      _holdOwn(isHeld: false);
    }
  }

  /// What saves a link of [request]'s panel; null for a title that nothing is
  /// saved of.
  PanelDownloads? _downloadsOf(
    SourcesRequest request,
    SavedTogether? together,
  ) {
    final downloads = ref.read(titleDownloadsProvider);
    final saves = ref.read(page.saves);
    if (downloads == null || saves == null) return null;
    final episode = request.episode;
    return PanelDownloads(
      downloads: downloads,
      together: together,
      state: page.saves.select((saves) => saves?.stateOf(episode)),
      item: (link) {
        final item = saves.item.copyWith(streamAddonUrl: addonUrlOf(link));
        return ref.read(page.foundIds)?.on(item, episode: episode) ?? item;
      },
      name: downloadNameOf(
        request.title,
        episode,
        AppLocalizations.of(context)!,
      ),
      onThere: (panel, state, close) => ref.read(linkDownloadPressedProvider)(
        panel,
        (page: page, episode: episode, state: state),
        (copy, at) {
          close();
          unawaited(playCopy(request, copy, at));
        },
      ),
    );
  }

  /// Plays the saved [copy] of [request], from [at] on.
  Future<void> playCopy(
    SourcesRequest request,
    DownloadedCopy copy,
    Duration? at,
  ) => ref
      .read(page.launch.notifier)
      .playCopy(
        request,
        copy,
        sourceName: AppLocalizations.of(context)!.downloaded,
        prompts: PlayElsewhere(context),
        at: at,
      );

  /// Plays [pick], which the Stremio title's own add-on has for [request], from
  /// [at] on. Without one the links of all add-ons open, unless the page played
  /// it [byItself].
  Future<void> playOwn(
    SourcesRequest request,
    SourcesPick? pick, {
    Duration? at,
    bool byItself = false,
  }) async {
    if (pick == null) return byItself ? null : openLinks(request, at: at);
    _holdOwn(isHeld: true);
    try {
      await ref
          .read(page.launch.notifier)
          .play(request, pick, prompts: PlayElsewhere(context), at: at);
    } finally {
      _holdOwn(isHeld: false);
    }
  }

  /// Leaves a Stremio title's add-on to the links panel and to the player.
  void _holdOwn({required bool isHeld}) {
    if (isStremio && mounted) {
      ref.read(page.own.notifier).hold(isHeld: isHeld);
    }
  }

  /// "Search add-ons": opens the links of the episode that the button names, or
  /// of the film, as soon as that is known.
  void searchAddons() {
    // The episode that the button names, whatever Play waits for.
    if (ref.read(page.addonSearch)?.episode case final named?) {
      return openLinksOf(named);
    }
    // Pressed before the title was here, the button names nothing yet.
    void open([Episode? playing]) {
      final episode = ref.read(page.addonSearch)?.episode ?? playing;
      if (ref.read(page.directLinks)
          case DirectLinksCard(ask: DirectLinksAsk.episode)
          when episode == null) {
        // Links are found by the episode alone, and the question says that there
        // is none.
        return unawaited(_chooseEpisode());
      }
      openLinksOf(episode);
    }

    ref
        .read(page.press.notifier)
        // Nothing of it is out yet, and somebody may have it all the same.
        .press((plan) => open(plan.episode), orNothing: open);
  }

  /// Whether the title is AniList's own, which no link is found by.
  static bool _hasNoIds(SourcesRequest request) =>
      request.title.origin is AniListOrigin;

  /// Says that a source above is to be picked, or why there is none, unless that
  /// is up still. Where a finger pressed, the sources come into view, which may
  /// be many episodes away; with a remote or a keyboard the focus stays where it
  /// is.
  void _sayWhereSourcesAre() {
    final now = clock.now();
    if (!(_saidUntil?.isAfter(now) ?? false)) {
      final l10n = AppLocalizations.of(context)!;
      final toast = NfToast(switch (ref.read(page.directLinks)) {
        DirectLinksMissing(:final why) when ref.read(page.onlyDirectLinks) =>
          noDirectLinksText(l10n, why),
        _ =>
          noSourcesText(
                ref.read(page.sources),
                ref.read(page.finders),
                l10n,
                wantsSignIn: ref.read(wifiSignInProvider),
              ) ??
              l10n.selectSourceToPlay,
      });
      _saidUntil = now.add(toast.effectiveDuration);
      NfToasts.of(context).show(toast);
    }
    if (!FormFactor.of(context).isTv &&
        FocusManager.instance.highlightMode == FocusHighlightMode.touch) {
      findStreams();
    }
  }

  /// The page's main button: looks for the add-ons' links where nobody else has
  /// the title, else plays the film from who has it, else goes to the sources. A
  /// title that hasn't come is asked for again first, and one that no link is found
  /// by says why.
  void findOrSearch() {
    if (!ref.read(page.searchesAddons)) return _playOrFind();
    if (isStremio) return searchAddons();
    switch (ref.read(page.directLinks)) {
      case DirectLinksCard() || DirectLinksPlace():
        searchAddons();
      case DirectLinksMissing(:final why)
          when why != AniListNoSources.tmdbUnreachable:
        _sayWhereSourcesAre();
      case DirectLinksMissing() when ref.read(page.load) is TitleLoaded:
        _sayWhereSourcesAre();
        loadAgain();
      case null || DirectLinksMissing():
        loadAgain();
        searchAddons();
    }
  }

  /// Asks for the title again, as the page's Retry does.
  void loadAgain();

  /// Goes to the title's Available Sources. A press on Play that waits is no
  /// longer meant.
  void findStreams() {
    ref.read(page.press.notifier).drop();
    sourcesKey?.currentState?.focusSources();
  }

  /// Plays the film from the provider that has it, where the button says so, else
  /// goes to the title's sources. Under a finger they may be in sight already, and
  /// the page then hardly moves: so it is said that one is to be picked, or why
  /// there is none.
  void _playOrFind() {
    final TitleSourcesState(:slot, :top) = ref.read(page.sources);
    // With Play before it, it looks for the others.
    final hasPlay = ref.read(page.first)?.hasPlay ?? false;
    if (top != null && !hasPlay) {
      if (sourcesKey?.currentState?.playTop() ?? false) return;
    }
    slot == SourcesSlot.asking ||
            FormFactor.of(context).isTv ||
            FocusManager.instance.highlightMode != FocusHighlightMode.touch
        ? findStreams()
        : _sayWhereSourcesAre();
  }

  /// What stands for the title's direct links.
  TitleDirectLinks linksOf({required bool isBeside}) => TitleDirectLinks(
    page: page,
    isBeside: isBeside,
    onFilm: () => switch (ref.read(page.plan)) {
      // It isn't out yet, and somebody may have it all the same.
      PlayNothing() => openTitleLinks(),
      // The links, also of a film that is saved.
      _ =>
        ref
            .read(page.press.notifier)
            .press((plan) => openLinksOf(plan.episode)),
    },
    onEpisode: () => unawaited(_chooseEpisode()),
    onKey: () => unawaited(askForKey()),
  );

  /// Opens the links of the title as it is, a film.
  void openTitleLinks();

  /// Opens the links of [episode], or of the film for null.
  void openLinksOf(Episode? episode);

  /// Opens the form for a TMDB key. The title loads by itself once there is
  /// another one.
  ///
  /// Two OKs inside one frame would open two, and the lower one, with its field
  /// as it was, would take the new key away again.
  Future<void> askForKey() async {
    if (_panelOpen) return;
    _panelOpen = true;
    try {
      await showTmdbKeyForm(context, ref);
    } finally {
      _panelOpen = false;
    }
  }

  /// Asks for the episode whose links are wanted ([pickEpisode]), and opens them.
  /// Back from the links comes to what asked, as Back from the question does: it
  /// has the focus again before they open.
  Future<void> _chooseEpisode() async {
    if (_panelOpen) return;
    ref.read(page.press.notifier).drop();
    final opener = Opener();
    final Episode? episode;
    _panelOpen = true;
    try {
      episode = await pickEpisode(context, ref, page);
    } finally {
      _panelOpen = false;
    }
    if (!mounted) return;
    opener.focus();
    if (episode != null) {
      // The second OK on the episode isn't one on what has the focus now.
      ref.read(titleSecondPressProvider(page)).begin();
      openLinksOf(episode);
    }
    _keepFocusWithoutOpener();
  }

  /// Puts the focus on Find sources, when nothing has it: the card that opened the
  /// question has gone meanwhile, as when its system was switched off.
  void _keepFocusWithoutOpener() {
    if (!focusShows) return;
    final engine = FocusEngine.of(context);
    afterFrameFocus(() {
      if (!mounted ||
          _panelOpen ||
          stopIdOf(FocusManager.instance.primaryFocus) != null) {
        return;
      }
      ref.read(titleSecondPressProvider(page)).begin();
      engine.focusStop(page.routeKey, titleFindStreamsStop);
    }, requestFrame: true);
  }
}
