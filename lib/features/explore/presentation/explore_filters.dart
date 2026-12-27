/// Explore's filters overlay (plan 3F, Rulings 3F-10 and 3F-11; R3-45,
/// IX-15, SRCH-19, SRCH-20): the shown mode's genre, year and rating, and
/// its language or title language, picked in a draft that applies as the
/// overlay closes.
library;

import 'dart:math' as math;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfIcons,
        NfMenuRow,
        NfSkeleton,
        NfTab,
        NfTabs,
        OverlayIntent,
        afterFrameFocus,
        kNoListCount,
        showNfAdaptive;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/metadata/explore_genres.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_header_layout.dart'
    show exploreFiltersStop;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The tabs' focus group, whose stops are `explore-filters-tabs.<tab>`.
const String _tabsGroup = 'explore-filters-tabs';

/// Clear's stop.
const String _clearStop = 'explore-filters.clear';

/// Done's stop.
const String _doneStop = 'explore-filters.done';

/// The Retry row's stop, in the Genre list while the genres have failed.
const String _retryStop = 'explore-filters.genre.retry';

/// How many rows off a TV the list's box is as high as: rows with a caption,
/// as Language's are, so every tab's list has the one box, and the overlay
/// keeps its height from tab to tab.
const int _rowsShown = 7;

/// How many skeleton rows stand in for the genres while they load.
const int _skeletonRows = 8;

/// How wide the skeleton rows' bars are, in turn, off a TV; a TV's are
/// three quarters as wide, as its type is smaller.
const List<double> _skeletonWidths = [128, 96, 112, 80, 144, 104, 88, 120];

/// The overlay's tabs, in their order, each its stop's end by its name.
enum _Tab { genre, year, rating, language }

/// The focus group of [tab]'s list, whose rows' stops are `<group>.<index>`.
String _groupOf(_Tab tab) => switch (tab) {
  _Tab.genre => 'explore-filters.genre',
  _Tab.year => 'explore-filters.year',
  _Tab.rating => 'explore-filters.rating',
  _Tab.language => 'explore-filters.language',
};

/// Opens Explore's filters over the page (Ruling 3F-11; R3-45): what
/// Filters' press does, from Explore's header.
///
/// ## Where
///
/// `showNfAdaptive` with `OverlayIntent.form`, titled Filters: a sheet on a
/// phone, the 560 dp dialog on a tablet and a desktop, and the 360 dp side
/// panel on a TV, with no blur (AA's overlay table). It brings its own lazy
/// list (`scrollable: false`). Its content is an [ExploreFiltersForm] of the
/// view Explore's controller shows as it opens.
///
/// ## Focus
///
/// The kit's overlay takes focus in, to its first stop while focus shows,
/// the tabs on their selected tab, and gives it back to what opened it at
/// the close. Focus then goes to Filters, `explore-filters`, after that
/// frame (Ruling 3F-11), wherever the overlay was opened from: while focus
/// shows, with Explore's page still the route in front, no key pressed
/// since, and not already there.
Future<void> showExploreFilters(BuildContext context, WidgetRef ref) async {
  final view = ref.read(exploreControllerProvider);
  final l10n = AppLocalizations.of(context)!;
  await showNfAdaptive<void>(
    context,
    intent: OverlayIntent.form,
    title: l10n.exploreFilters,
    scrollable: false,
    builder: (_) => ExploreFiltersForm(view: view),
  );
  if (context.mounted) _focusFilters(context);
}

/// Puts focus on Filters once the frame the overlay closed in is done,
/// after the kit's own hand-off to what opened it: only while focus shows,
/// [context]'s route is still in front, no key has gone down since the
/// close and focus isn't on Filters already.
void _focusFilters(BuildContext context) {
  final engine = FocusEngine.of(context);
  final route = ModalRoute.of(context);
  final routeKey = FocusMemory.routeKeyOf(context);
  final keys = engine.keyDowns;
  afterFrameFocus(() {
    if (!context.mounted ||
        engine.keyDowns != keys ||
        !engine.isShown(route) ||
        // A touch hides focus, and moves it nowhere.
        FocusManager.instance.highlightMode != FocusHighlightMode.traditional ||
        stopIdOf(FocusManager.instance.primaryFocus) == exploreFiltersStop) {
      return;
    }
    engine.focusStop(routeKey, exploreFiltersStop);
  });
}

/// What a tab's list holds: [count] rows [extent] high, the draft's at
/// [current], or none for null, each built by [row]; [waiting] while its rows
/// are yet to come, the genres loading or failed.
typedef _Choices = ({
  int count,
  int? current,
  double extent,
  bool waiting,
  Widget Function(BuildContext context, int index) row,
});

/// The filters overlay's content (Rulings 3F-10 and 3F-11): the tabs, the
/// shown tab's list, then Clear and Done, over a draft.
///
/// ## The draft
///
/// [view]'s filters, of the mode it shows, with its Explore language in TMDB
/// mode or its title language in Anime mode: what is applied as the overlay
/// opens. A pick changes the draft alone, and asks nothing of Explore while
/// the overlay is open, so eight rows aren't reloaded at every pick. Clear
/// empties its genre, year and rating, never a language (SRCH-19,
/// SRCH-20).
///
/// ## Closing
///
/// Every close, Done, Back, Esc, the scrim or a sheet's drag, applies the
/// draft once, through `ExploreController.applyDraft`, as the route pops: a
/// part equal to what is applied asks nothing. Done closes once, however
/// often it is pressed in a frame.
///
/// ## The tabs
///
/// `NfTabs`, `explore-filters-tabs`: Genre, Year and Rating, then Language
/// in TMDB mode or Title language in Anime mode (Ruling 3F-10). A dot marks each
/// tab where the draft has a filter, and a language that isn't the default. It
/// opens on Genre. On a TV a tab is chosen once focus has rested on it 150 ms, and OK
/// or Down chooses it and enters its list on the draft's row (IX-15, the
/// kit's); off a TV a tap or a key chooses one.
///
/// ## The lists
///
/// The shown tab's rows, in a lazy list of one extent (`NfMenuRow.heightOf`),
/// each a choice whose `selected` says whether it is the draft's, its label
/// on one line. A list starts with the draft's row at its top, or as near as
/// its end lets it be; the Genre list starts again there in the frame its
/// genres land in, unless it has moved, is held or holds focus by then.
/// - **Genre:** Any genre, then the mode's genres (`exploreGenresProvider`),
///   watched while the overlay is open; while they load, static skeleton
///   rows, heard once as loading; when they fail, one line, heard, and a
///   Retry row, which asks again. A genre is the draft's by its id.
/// - **Year:** Any year, then this year and the 49 before it.
/// - **Rating:** Any rating, then 5+ to 9+ stars.
/// - **Language,** in TMDB mode: the 43, each its English name over its own,
///   with no Any row.
/// - **Title language,** in Anime mode: English, Romaji and Native.
///
/// Off a TV the list's box is seven rows with a caption high, or what room
/// is left; on a TV it fills the panel down to the buttons.
///
/// ## Focus
///
/// Each list is a focus group of the list kind, `explore-filters.<tab>`,
/// whose rows' stops are `explore-filters.<tab>.<index>`: Up from its first
/// row leaves it for the tabs, and Down from its last reaches Clear,
/// `explore-filters.clear`, and Done, `explore-filters.done`.
class ExploreFiltersForm extends ConsumerStatefulWidget {
  /// The overlay's content over a draft of [view]'s filters and languages.
  const ExploreFiltersForm({super.key, required this.view});

  /// What Explore showed as the overlay opened.
  final ExploreViewState view;

  @override
  ConsumerState<ExploreFiltersForm> createState() => _ExploreFiltersFormState();
}

class _ExploreFiltersFormState extends ConsumerState<ExploreFiltersForm> {
  /// The draft's filters.
  late ExploreFilters _filters = widget.view.filters;

  /// The draft's Explore language, TMDB mode's.
  late String _language = widget.view.language;

  /// The draft's title language, Anime mode's.
  late AniListTitleLanguage _titleLanguage = widget.view.titleLanguage;

  /// The tab shown.
  _Tab _tab = _Tab.genre;

  /// The years the Year tab offers, from the day the overlay opened.
  late final List<int> _years = exploreYearsOf(clock.now());

  /// Each tab's list, so that a TV's entry can bring its draft's row into
  /// view.
  final Map<_Tab, GlobalKey<_ChoiceListState>> _lists = {
    for (final tab in _Tab.values) tab: GlobalKey<_ChoiceListState>(),
  };

  /// Whether the draft has been applied: it is, once.
  bool _applied = false;

  /// Whether Done has closed the overlay: it does, once.
  bool _closing = false;

  ExploreMode get _mode => widget.view.mode;

  bool get _tmdb => _mode == ExploreMode.tmdb;

  /// What a screen reader hears after [tab]'s name while the draft has a filter
  /// there, and a dot shows, or null while it has none (plan 3S, M2). The Explore
  /// language counts while it isn't the default, as its chip does; the title
  /// language is no filter, and always chosen.
  String? _dotOf(_Tab tab, AppLocalizations l10n) {
    final on = switch (tab) {
      _Tab.genre => _filters.genre != null,
      _Tab.year => _filters.year != null,
      _Tab.rating => _filters.rating != null,
      _Tab.language => _tmdb && _language != kExploreDefaultLanguage,
    };
    return on ? l10n.exploreFilterOn : null;
  }

  /// Applies the draft, once, as the overlay closes (Ruling 3F-11).
  void _apply() {
    if (_applied) return;
    _applied = true;
    ref
        .read(exploreControllerProvider.notifier)
        .applyDraft(
          _filters,
          language: _tmdb ? _language : null,
          titleLanguage: _tmdb ? null : _titleLanguage,
        );
  }

  /// Done: closes the overlay, once, and only while it is the route in
  /// front; the close applies the draft.
  void _done() {
    if (_closing || ModalRoute.isCurrentOf(context) != true) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  void _clear() => setState(() => _filters = const ExploreFilters());

  void _pickGenre(ExploreGenre? genre) =>
      setState(() => _filters = _filters.withGenre(genre));

  void _pickYear(int? year) =>
      setState(() => _filters = _filters.withYear(year));

  void _pickRating(int? rating) =>
      setState(() => _filters = _filters.withRating(rating));

  void _pickLanguage(String code) => setState(() => _language = code);

  void _pickTitleLanguage(AniListTitleLanguage language) =>
      setState(() => _titleLanguage = language);

  /// On a TV, OK or Down on a tab has chosen it (IX-15): focus goes into its
  /// list, on the draft's row, once the frame has built the list; a row out
  /// of the list's view is brought into it first, and focus lands a frame
  /// later. With no row of the draft's, focus takes the list's entry. Nothing
  /// moves once a key has gone down since, or the tab has changed.
  void _enter() {
    final engine = FocusEngine.of(context);
    final routeKey = FocusMemory.routeKeyOf(context);
    final keys = engine.keyDowns;
    final tab = _tab;
    bool waited() => !mounted || engine.keyDowns != keys || _tab != tab;
    bool focusDraft() {
      final current = _currentOf(tab, ref.read(exploreGenresProvider(_mode)));
      return current != null &&
          engine.focusStop(routeKey, '${_groupOf(tab)}.$current');
    }

    afterFrameFocus(() {
      if (waited() || focusDraft()) return;
      _lists[tab]!.currentState?.reveal();
      afterFrameFocus(() {
        if (waited() || focusDraft()) return;
        engine.requestEntry(_groupOf(tab));
      }, requestFrame: true);
    }, requestFrame: true);
  }

  /// The index of the draft's row in [tab]'s list, or null when the list has
  /// none: a genre that [genres] doesn't hold, or doesn't yet.
  int? _currentOf(_Tab tab, AsyncValue<List<ExploreGenre>> genres) {
    int? after(int at) => at < 0 ? null : at + 1;
    switch (tab) {
      case _Tab.genre:
        final genre = _filters.genre;
        if (genre == null) return 0;
        if (genres.isLoading || genres.hasError) return null;
        return after(
          (genres.value ?? const []).indexWhere((item) => item.id == genre.id),
        );
      case _Tab.year:
        final year = _filters.year;
        return year == null ? 0 : after(_years.indexOf(year));
      case _Tab.rating:
        final rating = _filters.rating;
        return rating == null ? 0 : after(kExploreRatings.indexOf(rating));
      case _Tab.language:
        final at = _tmdb
            ? kExploreLanguages.indexWhere((item) => item.code == _language)
            : AniListTitleLanguage.values.indexOf(_titleLanguage);
        return at < 0 ? null : at;
    }
  }

  /// A choice's row, at [index] of [tab]'s list: [label] on one line, with
  /// [caption] under it when given, [selected] while it is the draft's.
  Widget _choice(
    _Tab tab,
    int index,
    String label, {
    required bool selected,
    required VoidCallback onPressed,
    String? caption,
  }) => NfMenuRow(
    label: label,
    caption: caption,
    oneLine: true,
    selected: selected,
    stopId: '${_groupOf(tab)}.$index',
    order: index,
    onPressed: onPressed,
  );

  /// [tab]'s list, with [genres] for the Genre tab.
  _Choices _choicesOf(
    _Tab tab,
    AsyncValue<List<ExploreGenre>> genres,
    AppLocalizations l10n,
  ) {
    final current = _currentOf(tab, genres);
    final extent = NfMenuRow.heightOf(context);
    switch (tab) {
      case _Tab.genre:
        final draft = _filters.genre;
        Widget any() => _choice(
          tab,
          0,
          l10n.exploreAnyGenre,
          selected: draft == null,
          onPressed: () => _pickGenre(null),
        );
        if (genres.isLoading) {
          return (
            count: 1 + _skeletonRows,
            current: current,
            waiting: true,
            extent: extent,
            row: (context, index) =>
                index == 0 ? any() : _SkeletonRow(index: index - 1),
          );
        }
        if (genres.hasError) {
          return (
            count: 3,
            current: current,
            waiting: true,
            extent: extent,
            row: (context, index) => switch (index) {
              0 => any(),
              1 => const _FailedLine(),
              _ => NfMenuRow(
                label: l10n.retry,
                icon: NfIcons.refresh,
                oneLine: true,
                stopId: _retryStop,
                order: index,
                onPressed: () => ref.invalidate(exploreGenresProvider(_mode)),
              ),
            },
          );
        }
        final listed = genres.value ?? const <ExploreGenre>[];
        return (
          count: 1 + listed.length,
          current: current,
          waiting: false,
          extent: extent,
          row: (context, index) {
            if (index == 0) return any();
            final genre = listed[index - 1];
            return _choice(
              tab,
              index,
              genre.name,
              selected: genre.id == draft?.id,
              onPressed: () => _pickGenre(genre),
            );
          },
        );
      case _Tab.year:
        final draft = _filters.year;
        return (
          count: 1 + _years.length,
          current: current,
          waiting: false,
          extent: extent,
          row: (context, index) => index == 0
              ? _choice(
                  tab,
                  0,
                  l10n.exploreAnyYear,
                  selected: draft == null,
                  onPressed: () => _pickYear(null),
                )
              : _choice(
                  tab,
                  index,
                  '${_years[index - 1]}',
                  selected: _years[index - 1] == draft,
                  onPressed: () => _pickYear(_years[index - 1]),
                ),
        );
      case _Tab.rating:
        final draft = _filters.rating;
        return (
          count: 1 + kExploreRatings.length,
          current: current,
          waiting: false,
          extent: extent,
          row: (context, index) => index == 0
              ? _choice(
                  tab,
                  0,
                  l10n.exploreAnyRating,
                  selected: draft == null,
                  onPressed: () => _pickRating(null),
                )
              : _choice(
                  tab,
                  index,
                  inOwnDirection(
                    context,
                    l10n.exploreRatingAtLeast(kExploreRatings[index - 1]),
                  ),
                  selected: kExploreRatings[index - 1] == draft,
                  onPressed: () => _pickRating(kExploreRatings[index - 1]),
                ),
        );
      case _Tab.language when _tmdb:
        // The 43, each its English name over its own, with no Any row
        // (Ruling 3F-10).
        return (
          count: kExploreLanguages.length,
          current: current,
          waiting: false,
          extent: NfMenuRow.heightOf(context, caption: true),
          row: (context, index) {
            final language = kExploreLanguages[index];
            return _choice(
              tab,
              index,
              language.name,
              caption: language.nativeName,
              selected: language.code == _language,
              onPressed: () => _pickLanguage(language.code),
            );
          },
        );
      case _Tab.language:
        return (
          count: AniListTitleLanguage.values.length,
          current: current,
          waiting: false,
          extent: extent,
          row: (context, index) {
            final language = AniListTitleLanguage.values[index];
            return _choice(
              tab,
              index,
              switch (language) {
                AniListTitleLanguage.english => l10n.english,
                AniListTitleLanguage.romaji => l10n.exploreTitleRomaji,
                AniListTitleLanguage.native => l10n.exploreTitleNative,
              },
              selected: language == _titleLanguage,
              onPressed: () => _pickTitleLanguage(language),
            );
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final tv = tokens.device == DeviceClass.tv;
    // A TV keeps its controls apart, so that the focused one's growth never
    // touches the next, as an alert's are.
    final gap = tv ? spacing.tvControlGap : spacing.s8;
    // Watched while the overlay is open, whichever tab shows, so the genres
    // load once, and their requests end with the overlay.
    final genres = ref.watch(exploreGenresProvider(_mode));
    final choices = _choicesOf(_tab, genres, l10n);
    return PopScope<Object?>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _apply();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: NfTabs(
              id: _tabsGroup,
              // A narrow phone has no room for all four in every language, nor any
              // phone in large text, and each has to be readable.
              scrolls: true,
              tabs: [
                for (final (tab, label) in [
                  (_Tab.genre, l10n.exploreGenre),
                  (_Tab.year, l10n.exploreYear),
                  (_Tab.rating, l10n.exploreRating),
                  (
                    _Tab.language,
                    _tmdb ? l10n.language : l10n.exploreTitleLanguage,
                  ),
                ])
                  NfTab(
                    id: tab.name,
                    label: label,
                    dotLabel: _dotOf(tab, l10n),
                  ),
              ],
              selected: _tab.name,
              onSelected: (id) => setState(() => _tab = _Tab.values.byName(id)),
              onEnter: _enter,
            ),
          ),
          SizedBox(height: tv ? spacing.s12 : spacing.s8),
          Flexible(
            child: SizedBox(
              height: tv
                  ? double.infinity
                  : _rowsShown * NfMenuRow.heightOf(context, caption: true),
              child: _ChoiceList(
                key: _lists[_tab],
                group: _groupOf(_tab),
                count: choices.count,
                current: choices.current,
                extent: choices.extent,
                waiting: choices.waiting,
                row: choices.row,
              ),
            ),
          ),
          SizedBox(height: tv ? spacing.s16 : spacing.s24),
          Wrap(
            alignment: tv ? WrapAlignment.start : WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: gap,
            runSpacing: gap,
            children: [
              NfButton(
                label: l10n.exploreClear,
                style: NfButtonStyle.text,
                onPressed: _clear,
                stopId: _clearStop,
              ),
              NfButton(
                label: l10n.exploreDone,
                style: NfButtonStyle.filled,
                onPressed: _done,
                stopId: _doneStop,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Where a list of [count] rows of [extent] starts, in a view [height] high:
/// with the row at [current] at its top, or as near as the list's end lets
/// it be; at its top when there is no current row.
double _startOf(int? current, int count, double extent, double height) {
  if (current == null) return 0;
  return math.min(current * extent, math.max(0.0, count * extent - height));
}

/// A tab's list: [count] rows of [extent], each built by [row], in the focus
/// group [group] of the list kind, starting with the row at [current] in
/// view ([_startOf]). A list first laid out while [waiting] starts again at
/// that row in the frame its rows come in.
class _ChoiceList extends StatefulWidget {
  const _ChoiceList({
    super.key,
    required this.group,
    required this.count,
    required this.current,
    required this.extent,
    required this.waiting,
    required this.row,
  });

  final String group;

  final int count;

  final int? current;

  final double extent;

  /// Whether the rows are yet to come: the genres loading, or failed.
  final bool waiting;

  final Widget Function(BuildContext context, int index) row;

  @override
  State<_ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<_ChoiceList> {
  /// The list's scroll, made as the list is laid out, when its view's height
  /// is known, so the list starts at the draft's row.
  ScrollController? _scroll;

  /// How many times the list has started again ([didUpdateWidget]): its
  /// key, so that each start is a list of its own, with a scroll of its own.
  int _starts = 0;

  /// The scrolls of the lists it has started again from, let go with it: an
  /// old list holds its scroll till the new one is laid out, which a route
  /// over the overlay can put off past the frame.
  final _replaced = <ScrollController>[];

  @override
  void didUpdateWidget(_ChoiceList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The rows came after the list was first laid out, from its top: the
    // genres landed. A new list takes its place in this frame, starting at
    // the draft's row as an opening list does ([_startOf]), so that no frame
    // shows the rows from the top first, as a jump once they were laid out
    // would: a new list's first offset needs no layout.
    if (oldWidget.waiting && !widget.waiting && _startsAgain()) {
      final old = _scroll;
      if (old != null) _replaced.add(old);
      _scroll = null;
      _starts++;
    }
  }

  @override
  void dispose() {
    for (final scroll in _replaced) {
      scroll.dispose();
    }
    _scroll?.dispose();
    super.dispose();
  }

  /// Whether the list may start again at the draft's row as its rows come
  /// ([didUpdateWidget]): only when that row is below the top, while the list
  /// is still at its top, no hand holds it, and focus isn't in it, whose row
  /// the new list would take out of view. A pick never starts it again: its
  /// rows were there already.
  bool _startsAgain() {
    final scroll = _scroll;
    if ((widget.current ?? 0) == 0) return false;
    if (scroll == null || !scroll.hasClients) return false;
    final position = scroll.position;
    if (position.pixels != 0 || position.isScrollingNotifier.value) {
      return false;
    }
    final focused = stopIdOf(FocusManager.instance.primaryFocus);
    return focused == null || !focused.startsWith('${widget.group}.');
  }

  /// Brings the draft's row into view, at the list's top or as near as its
  /// end lets it be.
  void reveal() {
    final scroll = _scroll;
    final current = widget.current;
    if (scroll == null || !scroll.hasClients || current == null) return;
    final position = scroll.position;
    if (!position.hasContentDimensions) return;
    scroll.jumpTo(math.min(current * widget.extent, position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: widget.group,
    kind: FocusGroupKind.list,
    child: LayoutBuilder(
      builder: (context, box) => ListView.builder(
        key: ValueKey<int>(_starts),
        controller: _scroll ??= ScrollController(
          initialScrollOffset: _startOf(
            widget.current,
            widget.count,
            widget.extent,
            box.maxHeight,
          ),
          keepScrollOffset: false,
        ),
        padding: EdgeInsets.zero,
        itemExtent: widget.extent,
        itemCount: widget.count,
        semanticChildCount: kNoListCount,
        itemBuilder: widget.row,
      ),
    ),
  );
}

/// A skeleton row of the Genre list, the [index]th, while the genres load: a
/// static bar where a genre's name will be, no stop, set in by a row's own
/// inset ([NfMenuRow.insetOf]) so that it starts where a genre's name will.
/// The first is heard as loading, in a live region; the bars are for the eye
/// alone.
class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final tv = context.nf.device == DeviceClass.tv;
    final width = _skeletonWidths[index % _skeletonWidths.length];
    final bar = Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: NfMenuRow.insetOf(context),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: NfSkeleton.text(width: tv ? width * 0.75 : width),
      ),
    );
    if (index > 0) return bar;
    return Semantics(
      container: true,
      liveRegion: true,
      label: AppLocalizations.of(context)!.loading,
      child: bar,
    );
  }
}

/// The Genre list's one line while the genres have failed, heard as it
/// shows, set in by a row's own inset ([NfMenuRow.insetOf]) so that it starts
/// where the Retry row's label does, which follows it.
class _FailedLine extends StatelessWidget {
  const _FailedLine();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: NfMenuRow.insetOf(context),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            AppLocalizations.of(context)!.gridLoadFailed,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.typography.body.copyWith(color: tokens.colors.text2),
          ),
        ),
      ),
    );
  }
}
