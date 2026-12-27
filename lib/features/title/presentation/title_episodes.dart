import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, RenderSliver;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, FormFactor, afterFrameFocus;
import 'package:sky_core/sky_core.dart' show Episode, StremioTitle;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/playback/filler_marks.dart'
    show skipFillerSetting;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopIdOf;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/title_marks.dart'
    show EpisodesMarked;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_season_posters.dart';
import 'package:skystream/features/title/application/title_shelf.dart'
    show TitleShelf, TitleShelfState;
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/presentation/download_control.dart'
    show EpisodeDownload;
import 'package:skystream/features/title/presentation/episode_list.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/episode_menu.dart';
import 'package:skystream/features/title/presentation/episode_tools.dart';
import 'package:skystream/features/title/presentation/episode_section.dart'
    show EpisodeOptions;
import 'package:skystream/features/title/presentation/season_chips.dart';
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_words.dart'
    show seasonTextsOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Asks [season], the one shown, again, after it failed to load
/// (`TitleShelf.retrySeason`), from its Retry on the route of [routeKey]: the
/// page's, or that of an overlay over it which shows the same season.
///
/// The Retry goes as the season loads, so when it was pressed with focus
/// ([hasFocus]), by OK on a TV or a keyboard's Enter, focus goes first to
/// [season]'s chip, by the focus engine, where it stays as the rows land: focus is
/// never lost round a Retry (Ruling 3K-16, as the grid page keeps it round its
/// Retries). A series of one season has no chips, and it goes to the order's
/// button, which comes as the season loads.
void retrySeasonOf(
  BuildContext context,
  WidgetRef ref,
  TitlePageKey page,
  int season, {
  required Object routeKey,
  required bool hasFocus,
}) {
  final engine = FocusEngine.of(context);
  if (hasFocus && !engine.focusStop(routeKey, seasonStop(season))) {
    final second = ref.read(titleSecondPressProvider(page));
    afterFrameFocus(() {
      if (!context.mounted) return;
      second.begin();
      engine.focusStop(routeKey, titleOrderStop);
    }, requestFrame: true);
  }
  ref.read(page.shelf.notifier).retrySeason();
}

/// A series' seasons, the open one chosen: chips, or in one column of a page the
/// posters of a TMDB series ([seasonPostersOf]).
class TitleSeasonChips extends ConsumerWidget {
  const TitleSeasonChips({
    super.key,
    required this.page,
    this.mayHavePosters = false,
    this.gutter,
    this.second,
  });

  final TitlePageKey page;

  /// Whether they stand in one column with the rest of the page.
  final bool mayHavePosters;

  /// What the chips keep clear at their row's ends, or null for the page's
  /// gutter.
  final double? gutter;

  /// What says that a press is the second of two, which picks no season, or null
  /// where every press counts.
  final SecondPress? second;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final of = ref.watch(
      page.shelf.select(
        (shelf) =>
            shelf == null ? null : (all: shelf.seasons, open: shelf.season),
      ),
    );
    if (of == null) return const SizedBox.shrink();
    final title = ref.watch(
      page.load.select((load) => load is TitleLoaded ? load.title : null),
    );
    final l10n = AppLocalizations.of(context)!;
    final names = seasonTextsOf(
      of.all,
      l10n,
      sent: title?.item.seasonNames ?? const [],
      facts: title?.facts?.seasons ?? const [],
    );
    void select(int season) {
      if (second?.isResting ?? false) return;
      ref.read(page.shelf.notifier).selectSeason(season);
    }

    final posters = mayHavePosters
        ? seasonPostersOf(page.target, title, of.all)
        : null;
    if (posters == null) {
      return SeasonChips(
        seasons: names,
        season: of.open,
        onSelect: select,
        gutter: gutter,
      );
    }
    return SeasonTiles(
      seasons: {
        for (final MapEntry(key: number, value: name) in names.entries)
          number: (
            name: name,
            count: switch (posters[number]?.episodeCount) {
              final count? when count > 0 => l10n.episodeCountOnly(count),
              _ => null,
            },
            posterUrl: posterOf(posters[number]),
          ),
      },
      season: of.open,
      onSelect: select,
    );
  }
}

/// A series' episodes, or a film's or a live channel's sources, as its page has
/// them open ([EpisodeList]). It alone is built again as something else is open,
/// a season lands or fails, or an episode stands otherwise with the person.
class TitleEpisodes extends ConsumerStatefulWidget {
  const TitleEpisodes({
    super.key,
    required this.page,
    required this.waits,
    required this.onPlay,
    required this.onOptions,
    required this.onUndo,
    required this.onSelect,
    required this.selectionBar,
    required this.onRetry,
  });

  final TitlePageKey page;

  /// What an episode waits for, or null.
  final ValueListenable<EpisodeWait?> waits;

  final ValueChanged<Episode> onPlay;

  /// Opens an episode's menu.
  final EpisodeOptions onOptions;

  /// Takes the last marks back.
  final VoidCallback onUndo;

  /// Begins to select episodes, and ends it.
  final VoidCallback onSelect;

  /// On a TV, what stands in the tools' place while episodes are selected.
  final Widget? selectionBar;

  /// Asks the season it is given again.
  final ValueChanged<int> onRetry;

  @override
  ConsumerState<TitleEpisodes> createState() => _TitleEpisodesState();
}

class _TitleEpisodesState extends ConsumerState<TitleEpisodes> {
  /// How the episodes shown look.
  final _kept = KeptEpisodeLooks();

  List<EpisodeLook> _looksOf(TitleShelfState shelf) {
    final l10n = AppLocalizations.of(context)!;
    return _kept.of(
      shelf,
      watched: ref.watch(widget.page.watch),
      plan: ref.watch(widget.page.plan),
      l10n: l10n,
      scores: ref.watch(widget.page.scores),
      fillers: ref.watch(widget.page.fillers),
      names: ref.watch(widget.page.names),
      waits: widget.waits.value ?? _openingIn(widget.page, l10n),
      ticked: ref.watch(widget.page.selecting),
    );
  }

  /// The episode that was pressed while its saved file is looked for, or while
  /// its title's own add-on is asked for its links.
  EpisodeWait? _openingIn(TitlePageKey page, AppLocalizations l10n) {
    final opening =
        ref.watch(page.opensEpisode) ??
        (page.target is StremioTitle
            ? ref.watch(page.own.select((own) => own.opening))
            : null);
    return opening == null
        ? null
        : (episode: opening, words: l10n.titleOpening);
  }

  /// Whether the person has chosen what shows: another season, range, kind or
  /// order.
  bool _hasChosen = false;

  /// The keys that had gone down when the page came back from under another, until
  /// the focus has followed what was played there ([_followTo]), or null.
  int? _cameBack;

  /// Says when the page is covered and when that has gone. It is heard and not
  /// depended on, which would build the episodes again at each.
  ValueListenable<TickerModeData>? _awake;
  bool _isAwake = true;

  /// Hears another shelf before it is built, so that a scroll to its top is in
  /// the same frame. It rests while the page is covered, unlike one of
  /// `ref.listen`, which would have the stores read for as long as the player
  /// saves.
  ProviderSubscription<TitleShelfState?>? _shelves;

  void _hearShelves() {
    _shelves?.close();
    _shelves = ref.listenManual(widget.page.shelf, _onShelf);
    if (!_isAwake) _shelves!.pause();
  }

  @override
  void initState() {
    super.initState();
    _hearShelves();
    widget.waits.addListener(_onWait);
  }

  void _onWait() => setState(() {});

  @override
  void didUpdateWidget(TitleEpisodes old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _hearShelves();
    if (old.waits != widget.waits) {
      old.waits.removeListener(_onWait);
      widget.waits.addListener(_onWait);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _hearAwake();
  }

  @override
  void activate() {
    super.activate();
    _hearAwake();
  }

  @override
  void dispose() {
    _awake?.removeListener(_noteAwake);
    widget.waits.removeListener(_onWait);
    super.dispose();
  }

  void _hearAwake() {
    final awake = TickerMode.getValuesNotifier(context);
    if (identical(awake, _awake)) return;
    _awake?.removeListener(_noteAwake);
    _awake = awake..addListener(_noteAwake);
    _noteAwake();
  }

  void _noteAwake() {
    final isAwake = _awake!.value.enabled;
    if (isAwake == _isAwake) return;
    _isAwake = isAwake;
    if (!isAwake) return _shelves?.pause();
    _cameBack = FocusEngine.of(context).keyDowns;
    _shelves?.resume();
  }

  /// What was played last, when this was built last.
  Episode? _played;

  /// Notes what was played last. On a TV the focus follows the player to an
  /// episode that it went on to by itself, once the frame is built.
  void _notePlayed(Episode? now, {required bool isTv}) {
    final was = _played;
    _played = now;
    if (!isTv || _cameBack == null || now == null || identical(was, now)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _followTo(now));
  }

  /// Puts the focus on [played], when it is on another episode shown here and
  /// nobody has pressed a key since the page came back.
  void _followTo(Episode played) {
    final cameBack = _cameBack;
    _cameBack = null;
    if (!mounted) return;
    final engine = FocusEngine.of(context);
    final shelf = ref.read(widget.page.shelf);
    if (shelf == null || engine.keyDowns != cameBack) return;
    final at = shelf.episodes.indexWhere((it) => identical(it, played));
    final stops = episodeStops(shelf.season, shelf.episodes);
    final focused = stopIdOf(FocusManager.instance.primaryFocus);
    if (at < 0 || focused == stops[at] || !stops.contains(focused)) return;
    FocusMemory.of(context)
        .remember(widget.page.routeKey, 'title-episodes', stops[at], order: at);
    engine.requestEntry('title-episodes');
  }

  /// Another season, range or kind is read from its first episode, whoever
  /// chose it. One that has only arrived, or the same ones the other way round,
  /// moves nothing.
  ///
  /// Whatever had the focus among the episodes before is forgotten then, and with
  /// another order too.
  void _onShelf(TitleShelfState? was, TitleShelfState? now) {
    if (was == null || now == null) return;
    _keepPlace(was, now);
    if (was.season != now.season ||
        was.shown.open != now.shown.open ||
        was.shown.kind != now.shown.kind ||
        was.shown.ascending != now.shown.ascending) {
      _hasChosen |= was.shown.count > 0;
      FocusMemory.of(context)
          .forgetGroup(widget.page.routeKey, 'title-episodes');
    }
    final isHere = [was, now].every((it) => it.shown.count > 0);
    final isOther =
        was.season != now.season ||
        isHere &&
            (was.shown.open != now.shown.open ||
                was.shown.kind != now.shown.kind);
    if (!isOther) return;
    final scheduler = SchedulerBinding.instance;
    scheduler.schedulerPhase == SchedulerPhase.idle
        ? _toTop()
        : scheduler.addPostFrameCallback((_) => _toTop());
  }

  /// The same season can have another list, as when a title comes in the place of what
  /// was saved of it. The focus goes with the episode that has it, which stands
  /// elsewhere now.
  void _keepPlace(TitleShelfState was, TitleShelfState now) {
    if (was.season != now.season ||
        was.shown.ascending != now.shown.ascending ||
        !focusShowsIn<_TitleEpisodesState>(this)) {
      return;
    }
    final had = stopIdOf(FocusManager.instance.primaryFocus);
    if (had == null) return;
    final from = episodeStops(was.season, was.episodes).indexOf(had);
    final to = episodeStops(now.season, now.episodes).indexOf(had);
    if (from < 0 || to < 0 || from == to) return;
    afterFrameFocus(() {
      if (!mounted) return;
      FocusMemory.of(context)
          .remember(widget.page.routeKey, 'title-episodes', had, order: to);
      FocusEngine.of(context).requestEntry('title-episodes');
    }, requestFrame: true);
  }

  /// Scrolls back up to the head of the episodes, when it is past it.
  void _toTop() {
    if (!mounted) return;
    final top = context.findRenderObject();
    final position = Scrollable.maybeOf(context)?.position;
    if (top is! RenderSliver || position == null) return;
    // Right under the page's bar, which covers what scrolls there.
    final above = RenderAbstractViewport.of(top)
        .getOffsetToReveal(top, 0)
        .offset;
    if (position.pixels > above) position.jumpTo(above);
  }

  /// Opens the next range. With the keys, the focus goes to its first episode:
  /// the button under the last one says something else now, or has gone.
  void _openNext() {
    final page = widget.page;
    _shelf.openNext();
    final shelf = ref.read(page.shelf);
    if (shelf == null || shelf.episodes.isEmpty) return;
    if (!focusShowsIn<_TitleEpisodesState>(this)) return;
    final engine = FocusEngine.of(context);
    // The button may have gone with the last range, and the focus then went to
    // the episode in its place: this comes after that.
    afterFrameFocus(() {
      if (!mounted) return;
      FocusMemory.of(context).remember(
        page.routeKey,
        'title-episodes',
        episodeStops(shelf.season, shelf.episodes).first,
        order: 0,
      );
      engine.requestEntry('title-episodes');
    }, requestFrame: true);
  }

  /// The stop that [_noteEntry] had the grid's memory hold, or null.
  String? _noted;

  /// Has a TV's grid entered on [entry] also while its row isn't built: the
  /// engine brings in a stop that is remembered with its place, and no other.
  /// Nothing any more once the focus has been on an episode.
  void _noteEntry(List<String> stops, String? entry) {
    final memory = FocusMemory.of(context);
    final routeKey = widget.page.routeKey;
    final held = memory.lastStop(routeKey, 'title-episodes');
    if (held != null && held != _noted) return;
    if (stops.contains(stopIdOf(FocusManager.instance.primaryFocus))) {
      _noted = null;
      return;
    }
    final at = entry == null ? -1 : stops.indexOf(entry);
    if (at >= 0) {
      memory.remember(routeKey, 'title-episodes', entry!, order: at);
    } else if (held != null) {
      memory.forgetGroup(routeKey, 'title-episodes');
    }
    _noted = at < 0 ? null : entry;
  }

  /// The stop of the episode that Play plays, or null when it doesn't show.
  String? _entryStopOf(TitleShelfState shelf, List<EpisodeLook> looks) {
    final at = looks.indexWhere((look) => look.isPlays);
    return at < 0 ? null : episodeStops(shelf.season, shelf.episodes)[at];
  }

  TitleShelf get _shelf => ref.read(widget.page.shelf.notifier);

  /// The tools that were built last, and what they show: of the marks no more
  /// than that the last can be taken back.
  EpisodeTools? _tools;

  EpisodeTools _toolsOf(
    TitleShelfState shelf,
    EpisodesMarked? marked, {
    required bool isSelecting,
    required bool? skipsFillers,
  }) {
    final built = _tools;
    final l10n = AppLocalizations.of(context)!;
    final undo = marked == null
        ? null
        : l10n.titleUndoMarks(markedTextOf(marked, l10n));
    if (built != null &&
        built.shelf == shelf.shown &&
        built.isLoading == shelf.loading &&
        built.failure == shelf.failed &&
        built.isSelecting == isSelecting &&
        built.skipsFillers == skipsFillers &&
        built.undo == undo) {
      return built;
    }
    return _tools = EpisodeTools(
      shelf: shelf.shown,
      isLoading: shelf.loading,
      failure: shelf.failed,
      onRange: (index) => _shelf.openRange(index),
      onKind: (kind) => _shelf.selectKind(kind),
      onTurn: () => _shelf.turn(),
      undo: undo,
      onUndo: () => widget.onUndo(),
      isSelecting: isSelecting,
      onSelect: () => widget.onSelect(),
      skipsFillers: skipsFillers,
      onSkipFillers: _skipFillers,
      second: ref.read(titleSecondPressProvider(widget.page)),
    );
  }

  /// Keeps it for every anime, as the row in Settings does.
  Future<void> _skipFillers(bool skips) async {
    try {
      await skipFillerSetting.save(ref.read, skips);
    } on Object catch (error) {
      // The switch goes back as the menu opens the next time.
      talker.warning(
        'Title page: a switch was not kept (${error.runtimeType})',
      );
    }
  }

  /// The list that was built last, and what it shows. A mark or a plan that
  /// changes no word gives the very same one, and builds nothing again.
  Widget? _list;
  (
    TitleShelfState,
    List<EpisodeLook>,
    bool,
    EpisodesMarked?,
    bool,
    bool?,
    bool,
  )?
  _listOf;

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final shelf = ref.watch(page.shelf);
    if (shelf == null) return const SliverToBoxAdapter();
    final looks = _looksOf(shelf);
    final isTv = FormFactor.of(context).isTv;
    _notePlayed(ref.watch(page.watch)?.lastPlayed, isTv: isTv);
    final marked = ref.watch(page.marks);
    final isSelecting = ref.watch(page.selecting) != null;
    // From the first card on, or a title would break anew as the control comes.
    final hasDownloads = ref.watch(page.saves.select((it) => it != null));
    // Whether the next episode passes them, on a title that has some.
    final skipsFillers = ref.watch(page.fillers).isEmpty
        ? null
        : ref.watch(skipFillerSetting.current);
    final of = (
      shelf,
      looks,
      isTv,
      marked,
      isSelecting,
      skipsFillers,
      hasDownloads,
    );
    final built = _list;
    if (built != null && _listOf == of) return built;
    _listOf = of;
    final isSeries = shelf.kind == TitleKind.series;
    final entry = _hasChosen ? null : _entryStopOf(shelf, looks);
    if (isTv && isSeries && looks.isNotEmpty) {
      _noteEntry(episodeStops(shelf.season, shelf.episodes), entry);
    }
    return _list = EpisodeList(
      season: shelf.season,
      looks: looks,
      next: shelf.shown.next,
      onNext: _openNext,
      television: isTv,
      sources: !isSeries,
      entryStop: entry,
      tools: !isSeries
          ? null
          : isSelecting && widget.selectionBar != null
          ? widget.selectionBar
          : _toolsOf(
              shelf,
              marked,
              isSelecting: isSelecting,
              skipsFillers: skipsFillers,
            ),
      onPlay: (episode) => widget.onPlay(episode),
      onOptions: isSeries ? (look, at) => widget.onOptions(look, at) : null,
      endOf: isSeries && hasDownloads
          ? (look, stop) => EpisodeDownload(
              page: page,
              look: look,
              stop: stop,
              onOptions: (at) => widget.onOptions(look, at),
            )
          : null,
      loading: shelf.loading,
      failure: shelf.failed,
      onRetry: () => widget.onRetry(shelf.season),
    );
  }
}
