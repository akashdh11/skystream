import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderSliverPadding;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEngineController,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfContext,
        NfIcons,
        afterFrameFocus,
        tvPx;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/l10n/extension_failure_text.dart'
    show extensionFailureText;
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShows, stopIdOf;
import 'package:skystream/features/title/application/title_checks.dart'
    show checkEndedAt;
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_shelf.dart'
    show TitleShelf, TitleShelfState;
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_list.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/episode_section.dart'
    show BuiltEpisodeCards;
import 'package:skystream/features/title/presentation/episode_tools.dart';
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;
import 'package:skystream/features/title/presentation/second_press.dart';
import 'package:skystream/features/title/presentation/title_episodes.dart'
    show TitleSeasonChips, retrySeasonOf;
import 'package:skystream/features/title/presentation/title_panel.dart';
import 'package:skystream/features/title/presentation/title_states.dart'
    show TitleOffer, mayWantSignIn, titleNoticeOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// With less height than this, for a text of the usual size, the seasons and the
/// tools scroll away with the episodes: a phone on its side, or a large text.
const double _roomy = 360;

/// How many rows a season that loads shows the places of, at the most.
const int _mostPlaces = 6;

/// The stop of the row of the episode whose stop on the page is [stop]. It has
/// another name, so that the page under it never takes it for its own.
String pickedEpisodeStop(String stop) => 'pick-$stop';

/// Asks which episode of [page]'s series is meant, and completes with it, or with
/// null when it is closed without an answer (plan 4D, 4D-R11).
///
/// It stands where every list of the page does ([showTitlePanel]).
///
/// **It shows the page's own shelf,** and has nothing of its own: the season, the
/// range and the order that are picked here are picked on the page. A person who
/// opened another season there finds that one here.
///
/// **It opens on the episode that Play plays,** in the middle of the list, or on
/// the first where that one isn't among those that show; and so does a season or
/// a range that is picked in it. While the title or the season loads there are
/// still rows, and when it failed the reason and a Retry.
///
/// An episode that isn't out says when it is, and can't be pressed.
///
/// ## Focus
///
/// The rows are the group `title-picker-episodes`, each [pickedEpisodeStop]. They
/// have the focus as it opens, or as they come, unless the person has moved it
/// meanwhile; a Retry that comes has it in the same way. Up from the first goes to
/// the chosen season's chip (TVN-21), and Down from there past the tools back to
/// the rows.
///
/// For [SecondPress.rest] after it opened nothing in it takes a press: the second
/// of two quick ones was meant for the button. The same holds after each time the
/// focus is put on another control.
Future<Episode?> pickEpisode(
  BuildContext context,
  WidgetRef ref,
  TitlePageKey page,
) {
  ref.read(titleSecondPressProvider(page)).begin();
  final title = AppLocalizations.of(context)!.titleSelectEpisode;
  final name = switch (ref.read(page.load).name ?? page.target.name) {
    final name? => inOwnDirection(context, name),
    null => null,
  };
  return showTitlePanel<Episode>(
    context,
    title: title,
    subtitle: name,
    builder: (place) => _EpisodePicker(page: page, place: place),
  );
}

class _EpisodePicker extends ConsumerStatefulWidget {
  const _EpisodePicker({required this.page, required this.place});

  final TitlePageKey page;
  final TitlePanelPlace place;

  @override
  ConsumerState<_EpisodePicker> createState() => _EpisodePickerState();
}

class _EpisodePickerState extends ConsumerState<_EpisodePicker> {
  /// The seasons and the tools, which scroll with the rows where room is short.
  final _head = GlobalKey();

  final _kept = KeptEpisodeLooks();

  /// The stop of the row that the list opens on, or null while there is none.
  String? _entry;

  FocusEngineController? _engine;
  Object? _routeKey;
  ModalRoute<Object?>? _route;

  /// How many keys had gone down as the person last asked for a season here, by
  /// opening this, by a chip or by Retry.
  int _keys = 0;

  /// Whether the rows are to have the focus as they come: not after a chip was
  /// pressed, which keeps it.
  bool _givesRowsFocus = true;

  /// Whether an episode has been picked.
  bool _isDone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _routeKey = FocusMemory.routeKeyOf(context);
    if (_engine == null) {
      _engine = FocusEngine.of(context);
      _keys = _engine!.keyDowns;
    }
  }

  TitleShelf get _shelf => ref.read(widget.page.shelf.notifier);

  SecondPress get _second => ref.read(titleSecondPressProvider(widget.page));

  /// Closes with [episode], once, and only while this is on top: a second press
  /// in the same frame would close what is under it.
  void _pick(Episode episode) {
    if (_isDone || !(_route?.isCurrent ?? true) || _second.isResting) {
      return;
    }
    _isDone = true;
    Navigator.of(context).pop(episode);
  }

  /// Asks for the season again, here and on the page.
  void _retry(int season) {
    if (_second.isResting) return;
    _second.begin();
    _asked(givesRowsFocus: true);
    retrySeasonOf(
      context,
      ref,
      widget.page,
      season,
      routeKey: _routeKey!,
      hasFocus:
          focusShows &&
          stopIdOf(FocusManager.instance.primaryFocus) == seasonRetryStop,
    );
  }

  void _asked({required bool givesRowsFocus}) {
    _keys = _engine!.keyDowns;
    _givesRowsFocus = givesRowsFocus;
  }

  /// Hears what the page's shelf shows next: its rows or its Retry have the focus
  /// as they come.
  void _onShelf(TitleShelfState? was, TitleShelfState? now) {
    if (now == null) return;
    if (was != null && was.season != now.season) _asked(givesRowsFocus: false);
    if (now.failed != null) {
      if (was?.failed == null) _focusSoon(() => seasonRetryStop);
    } else if (now.episodes.isNotEmpty && (was?.episodes ?? const []).isEmpty) {
      _focusSoon(() => _entry, isMeant: _givesRowsFocus);
    }
  }

  /// Whether [stop] is where the focus is while the rows load, unless the person
  /// moves it: on the season, or on the order where there is only one.
  bool _isWaitingOn(String stop) {
    final shelf = ref.read(widget.page.shelf);
    return shelf != null &&
        stop ==
            (shelf.seasons.length >= 2
                ? seasonStop(shelf.season)
                : titleOrderStop);
  }

  /// Puts the focus on the stop that [stopOf] names, once it is built: unless
  /// that isn't meant or the person has moved it meanwhile, and then too when
  /// nothing has it. A second OK, which did nothing, has moved nothing.
  void _focusSoon(String? Function() stopOf, {bool isMeant = true}) {
    if (!focusShows) return;
    final engine = _engine!;
    afterFrameFocus(() {
      if (!mounted || _isDone || !engine.isShown(_route)) return;
      final at = stopIdOf(FocusManager.instance.primaryFocus);
      if (at != null &&
          !(isMeant && (engine.keyDowns == _keys || _isWaitingOn(at)))) {
        return;
      }
      if (stopOf() case final stop? when engine.focusStop(_routeKey!, stop)) {
        // A press on its way was meant for what had the focus.
        _second.begin();
      }
    }, requestFrame: true);
  }

  /// What the words keep clear at the sides, which the lists scroll into.
  double get _gutter => widget.place.paddingOf(context.nf.sizes).start;

  @override
  Widget build(BuildContext context) {
    final page = widget.page, gutter = _gutter;
    final foot = widget.place.footIn(context);
    ref
      ..listen<TitleShelfState?>(page.shelf, _onShelf)
      ..listen(page.load, (was, now) {
        final l10n = AppLocalizations.of(context)!;
        final hasFailed = titleNoticeOf(now, page.target, l10n) != null;
        if (hasFailed) _focusSoon(() => seasonRetryStop);
      });
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final shelf = ref.watch(page.shelf);
    final load = ref.watch(page.load);
    final check = ref.watch(
      page.checks.select((it) => checkEndedAt(load, it.rows)),
    );
    final notice = titleNoticeOf(load, page.target, l10n);
    final looks = shelf == null
        ? const <EpisodeLook>[]
        : _kept.of(
            shelf,
            watched: ref.watch(page.watch),
            plan: ref.watch(page.plan),
            l10n: l10n,
            scores: ref.watch(page.scores),
            fillers: ref.watch(page.fillers),
            names: ref.watch(page.names),
          );
    final stops = shelf == null
        ? const <String>[]
        : [
            for (final stop in episodeStops(shelf.season, shelf.episodes))
              pickedEpisodeStop(stop),
          ];
    final which = shelf == null
        ? null
        : (shelf.season, shelf.shown.open, shelf.shown.kind);
    final startsAt = math.max(0, looks.indexWhere((look) => look.isPlays));
    _entry = looks.isEmpty ? null : stops[startsAt];
    final head = shelf == null
        ? null
        : KeyedSubtree(key: _head, child: _headOf(shelf));
    // What stands where the rows will be, or null for them.
    final said = shelf == null && notice != null
        ? SeasonFailed(
            why: notice.text,
            isUnder: true,
            mayWantSignIn: mayWantSignIn(load, check),
            onRetry: notice.offers.contains(TitleOffer.retry)
                ? () {
                    if (_second.isResting) return;
                    _asked(givesRowsFocus: true);
                    ref.read(page.load.notifier).retry();
                  }
                : null,
          )
        : shelf == null || shelf.loading
        ? null
        : switch (shelf.failed) {
            final failure? => SeasonFailed(
              why: extensionFailureText(l10n, failure),
              isUnder: true,
              mayWantSignIn: SeasonFailed.maySignInHelp(failure),
              onRetry: () => _retry(shelf.season),
            ),
            null when looks.isEmpty => Text(
              l10n.noEpisodesFound,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.text2,
              ),
            ),
            null => null,
          };
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, room) {
        final size = tokens.typography.body.fontSize!;
        final isRoomy =
            room.maxHeight - foot >= _roomy * scaler.scale(size) / size;
        Widget rowsIn(Size view) => _Rows(
          // Another season, range or kind opens anew.
          key: ValueKey((which, looks.isEmpty)),
          looks: looks,
          stops: stops,
          startsAt: startsAt,
          view: view,
          gutter: gutter,
          foot: foot,
          head: isRoomy ? null : head,
          said: said == null
              ? null
              : Semantics(
                  container: true,
                  // A season's heading says it itself.
                  liveRegion: shelf == null,
                  child: Padding(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: gutter,
                      vertical: spacing.s8,
                    ),
                    child: said,
                  ),
                ),
          onPick: _pick,
        );
        return FocusGroup(
          id: 'title-picker',
          kind: FocusGroupKind.list,
          entry: FocusEntry.first,
          entryStopId: _entry,
          child: isRoomy
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?head,
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, rest) => rowsIn(rest.biggest),
                      ),
                    ),
                  ],
                )
              : rowsIn(room.biggest),
        );
      },
    );
  }

  /// The seasons, when there are some to choose from, and which of the open one's
  /// episodes show. The group is entered on the season, whichever way.
  Widget _headOf(TitleShelfState shelf) {
    final page = widget.page, gutter = _gutter;
    final spacing = context.nf.spacing;
    final hasSeasons = shelf.seasons.length >= 2;
    return FocusGroup(
      id: 'title-picker-head',
      kind: FocusGroupKind.list,
      order: 0,
      entry: FocusEntry.first,
      entryStopId: hasSeasons ? seasonStop(shelf.season) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasSeasons)
            Padding(
              padding: EdgeInsets.only(bottom: spacing.s8),
              child: TitleSeasonChips(
                page: page,
                gutter: gutter,
                second: _second,
              ),
            ),
          EpisodeTools(
            shelf: shelf.shown,
            isLoading: shelf.loading,
            failure: shelf.failed,
            onRange: (index) => _shelf.openRange(index),
            onKind: (kind) => _shelf.selectKind(kind),
            onTurn: () {
              // There is nothing to see turn yet, and with one season the focus
              // waits here for the rows.
              if (!(ref.read(page.shelf)?.loading ?? true)) _shelf.turn();
            },
            second: _second,
            guardsTouch: true,
            gutter: gutter,
          ),
        ],
      ),
    );
  }
}

/// The rows of the episodes, one height for all, so that the list opens on any of
/// them and builds only those near the view. While they load, their places; and
/// [said] where there are none.
class _Rows extends StatefulWidget {
  const _Rows({
    super.key,
    required this.looks,
    required this.stops,
    required this.startsAt,
    required this.view,
    required this.gutter,
    required this.foot,
    required this.head,
    required this.said,
    required this.onPick,
  });

  final List<EpisodeLook> looks;
  final List<String> stops;

  /// The row that it opens on, in the middle.
  final int startsAt;

  /// The room that it has.
  final Size view;
  final double gutter;

  /// The room under the last row.
  final double foot;

  /// What scrolls away over the rows, or null.
  final Widget? head;
  final Widget? said;

  final ValueChanged<Episode> onPick;

  @override
  State<_Rows> createState() => _RowsState();
}

class _RowsState extends State<_Rows> {
  final _built = BuiltEpisodeCards();
  ScrollController? _scroll;

  /// How high a card is, and what that was measured for.
  double _height = 0;
  Object? _heightOf;

  @override
  void didUpdateWidget(_Rows old) {
    super.didUpdateWidget(old);
    if (!identical(old.looks, widget.looks)) _built.keep(widget.stops);
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  /// Scrolls past what stands over the rows, too: how high that is, is known once
  /// it is laid out. [start] is how far the rows alone would be scrolled.
  void _passHead(double start) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final scroll = _scroll;
      if (!mounted || scroll == null || !scroll.hasClients) return;
      final list = _list.currentContext?.findRenderObject();
      if (list is! RenderSliverPadding) return;
      final over = list.constraints.precedingScrollExtent;
      scroll.jumpTo((start + over).clamp(0, scroll.position.maxScrollExtent));
    });
  }

  final _list = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final _Rows(
      :looks,
      :stops,
      :startsAt,
      :view,
      :gutter,
      :foot,
      :head,
      :said,
    ) = widget;
    final isTv = context.nf.device == DeviceClass.tv;
    // On a TV that of the page's own cards.
    final picture = isTv ? Size(tvPx(208), tvPx(116)) : const Size(128, 72);
    final gap = isTv ? tvPx(12) : 8.0;
    // A card's own inset lies in the gutter, so its picture stands under the
    // title.
    final margin = gutter - (isTv ? tvPx(12) : kEpisodeCardInset);
    final of = (looks, view.width, MediaQuery.textScalerOf(context), isTv);
    if (_heightOf != of) {
      _heightOf = of;
      final words = episodeWordsWidth(
        context,
        view.width - 2 * margin,
        picture,
        hasEnd: true,
      );
      _height = levelEpisodeCardHeight(
        context,
        looks: looks,
        picture: picture,
        factsLines: areFactsShort(context, looks, words) ? 1 : 2,
      );
    }
    final extent = _height + gap;
    if (_scroll == null) {
      final start = startsAt * extent - (view.height - foot - extent) / 2;
      final most = looks.length * extent + foot - view.height;
      _scroll = ScrollController(
        initialScrollOffset: math.max(0, math.min(start, most)),
      );
      if (head != null && startsAt > 0) _passHead(start);
    }
    return CustomScrollView(
      controller: _scroll,
      primary: false,
      slivers: [
        if (head != null) SliverToBoxAdapter(child: head),
        FocusGroup(
          id: 'title-picker-episodes',
          kind: FocusGroupKind.list,
          order: 1,
          entryStopId: looks.isEmpty ? null : stops[startsAt],
          child: said != null
              ? SliverToBoxAdapter(child: said)
              : SliverPadding(
                  key: _list,
                  // The ring of the first row's focus reaches past it.
                  padding: EdgeInsetsDirectional.fromSTEB(
                    margin,
                    context.nf.spacing.s4,
                    margin,
                    foot,
                  ),
                  sliver: SliverFixedExtentList.builder(
                    itemExtent: extent,
                    itemCount: looks.isEmpty ? _mostPlaces : looks.length,
                    itemBuilder: (context, index) => Padding(
                      padding: EdgeInsetsDirectional.only(bottom: gap),
                      child: looks.isEmpty
                          ? _placeAt(index, picture)
                          : _rowAt(index, picture, isTv: isTv),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _placeAt(int index, Size picture) {
    final place = EpisodePlace(picture: picture);
    if (index > 0) return place;
    return Semantics(
      key: const ValueKey<String>('title-picker-loading'),
      container: true,
      liveRegion: true,
      label: AppLocalizations.of(context)!.loading,
      child: place,
    );
  }

  Widget _rowAt(int index, Size picture, {required bool isTv}) {
    final look = widget.looks[index];
    return _built.cardOf(
      look,
      stop: widget.stops[index],
      order: index,
      picture: picture,
      onPlay: look.isOut ? () => widget.onPick(look.episode) : null,
      isLevel: true,
      end: look.isOut ? _Chevron(isTv: isTv) : null,
    );
  }
}

/// Says that a row leads on. The press is the row's.
class _Chevron extends StatelessWidget {
  const _Chevron({required this.isTv});

  final bool isTv;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Padding(
      // On the title's line.
      padding: isTv
          ? EdgeInsets.zero
          : const EdgeInsetsDirectional.all(kEpisodeCardInset),
      child: Icon(
        NfIcons.chevronForward,
        size: isTv ? tvPx(32) : 20,
        color: context.nf.colors.text3,
      ),
    ),
  );
}
