import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show RenderSliver, RenderSliverMultiBoxAdaptor;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, NfContext, afterFrameFocus;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/widgets/focus_follow.dart'
    show focusShowsIn, stopIdOf;
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/scroll_place.dart';
import 'package:skystream/features/title/presentation/settled_sliver_list.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How wide a card is at the least before another goes beside it, and the gap
/// between two, across and down (4C-R6). A wider window has more of them, not
/// larger ones.
const double _leastWidth = 360;
const double _gap = 12;

/// How many cards a season that loads shows the places of: whole rows of no more
/// than these, or one row of a page that has more in a line.
const int _mostSkeletons = 6;

/// How the cards lie in a room of some width: by the room there is, never by
/// the device.
typedef _Grid = ({int columns, double margin, Size picture});

/// The grid for [room], whose page has a gutter of [gutter]. A card's own inset
/// lies in the gutter, so its picture stands under the page's other parts.
_Grid _gridOf(double room, double gutter) {
  final margin = gutter - kEpisodeCardInset;
  final width = room - 2 * margin;
  final columns = math.max(1, ((width + _gap) / (_leastWidth + _gap)).floor());
  return (
    columns: columns,
    margin: margin,
    // A page wide enough for three has room for the larger picture.
    picture: columns < 3 ? const Size(128, 72) : const Size(160, 90),
  );
}

/// The row at [index], of [count] cards in all.
Widget _rowOf(int index, int count, _Grid grid, Widget Function(int) cardAt) {
  final first = index * grid.columns;
  return Padding(
    padding: EdgeInsetsDirectional.only(top: index > 0 ? _gap : 0),
    child: grid.columns == 1
        ? cardAt(first)
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: [
              for (var at = first; at < first + grid.columns; at++)
                Expanded(child: at < count ? cardAt(at) : const SizedBox()),
            ],
          ),
  );
}

/// The episodes that a title page shows, off a TV, as cards in rows or in a
/// grid, a sliver of the page (plan 4C, Task 4C-2).
///
/// As many cards stand side by side as have [_leastWidth] each. A row is as
/// high as its highest card, and only the rows in view and near it are built.
/// When the window changes and with it the columns, the first episode in view
/// stays where it is. When the cards move to another scroll, as from under a
/// title's story to beside it, it does so there, and so that a card with the
/// focus is in view. What stays at a scroll's top, as a page's header, covers
/// what is under it: that isn't in view.
///
/// A card is built again only when its look or its place has changed: a place that
/// the player writes every few seconds draws one card.
class EpisodeCards extends StatefulWidget {
  const EpisodeCards({
    super.key,
    required this.looks,
    required this.stops,
    required this.onPlay,
    this.onOptions,
    this.endOf,
  });

  /// The episodes, in the order they are shown in.
  final List<EpisodeLook> looks;

  /// The focus stop of each.
  final List<String> stops;

  final ValueChanged<Episode> onPlay;

  /// Opens an episode's menu ([EpisodeCard.onOptions]), or null for none.
  final EpisodeOptions? onOptions;

  /// What stands at the end of each title ([EpisodeCard.end]), or null for
  /// nothing.
  final EpisodeEnd? endOf;

  @override
  State<EpisodeCards> createState() => _EpisodeCardsState();
}

class _EpisodeCardsState extends State<EpisodeCards> {
  final _list = GlobalKey();

  final _built = BuiltEpisodeCards();

  /// What was built last, for which grid. A scroll asks for it again in every
  /// frame, and gets the very same widget.
  _Grid? _grid;
  Widget? _sliver;

  /// The episode that [_putBack] put back last, how much of its row was over the
  /// view's top, and how far the rows were scrolled then: 0 where the page ends
  /// before it can bring them to its top. The scroll itself was [at] then.
  ({int episode, double above, double scrolled, (ScrollPosition, double) at})?
  _kept;

  /// What the rows scroll in, whether they have just come there from another,
  /// and how much of its top is covered.
  ScrollableState? _scrollable;
  bool _hasMoved = false;

  /// The stop that had the focus as the rows came there. Its card isn't built
  /// there yet when it lies further down, and loses the focus by it.
  String? _focused;
  double _covered = 0;

  @override
  void didUpdateWidget(EpisodeCards old) {
    super.didUpdateWidget(old);
    _sliver = null;
    if (!identical(old.looks, widget.looks)) _built.keep(widget.stops);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrollable = Scrollable.maybeOf(context);
    _hasMoved = _scrollable != null && !identical(scrollable, _scrollable);
    if (_hasMoved) {
      _focused = focusShowsIn<_EpisodeCardsState>(this)
          ? stopIdOf(FocusManager.instance.primaryFocus)
          : null;
    }
    _scrollable = scrollable;
    _sliver = null;
  }

  @override
  Widget build(BuildContext context) {
    final gutter = context.nf.spacing.gutter;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final grid = _gridOf(constraints.crossAxisExtent, gutter);
        final before = _grid;
        if (before != null && (_hasMoved || before.columns != grid.columns)) {
          _keepPlace(before.columns);
        }
        if (this.context.findRenderObject() case final RenderSliver sliver) {
          _covered = coveredOver(sliver);
        }
        if (_sliver case final sliver? when grid == before) return sliver;
        _grid = grid;
        final count = widget.looks.length;
        return _sliver = SliverPadding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: grid.margin),
          sliver: SettledSliverList.builder(
            key: _list,
            itemCount: (count / grid.columns).ceil(),
            itemBuilder: (context, row) =>
                _rowOf(row, count, grid, (at) => _cardAt(at, grid)),
          ),
        );
      },
    );
  }

  Widget _cardAt(int index, _Grid grid) {
    final look = widget.looks[index];
    return _built.cardOf(
      look,
      stop: widget.stops[index],
      order: index,
      picture: grid.picture,
      onPlay: () => widget.onPlay(look.episode),
      onOptions: widget.onOptions == null
          ? null
          : (at) => widget.onOptions?.call(look, at),
      end: widget.endOf?.call(look, widget.stops[index]),
    );
  }

  RenderSliverMultiBoxAdaptor? get _rows =>
      _list.currentContext?.findRenderObject() as RenderSliverMultiBoxAdaptor?;

  /// Notes the first episode in view while the rows still lie as they did, in
  /// [columns] columns, and once they lie anew scrolls it back to its place: in
  /// another scroll, to the top of that. Nothing to do while the first row is in
  /// view: it stays, unless the focus would be out of view then.
  ///
  /// Until somebody scrolls, that is the episode noted before. The first of its
  /// row is another one in each width, and a window that is dragged through a
  /// few of them would move up a little with each.
  void _keepPlace(int columns) {
    final rows = _rows;
    final hasMoved = _hasMoved;
    _hasMoved = false;
    if (rows == null) return;
    final offset = rows.constraints.scrollOffset;
    if (_kept case final kept?
        when offset > 0
            ? (kept.scrolled - offset).abs() < 1
            : kept.at.$1.pixels == kept.at.$2) {
      _putBack(
        kept.episode,
        hasMoved ? 0 : kept.above,
        hasMoved: hasMoved,
        tries: 3,
      );
      return;
    }
    if (offset <= 0) {
      if (hasMoved) _putBack(null, 0, hasMoved: true, tries: 3);
      return;
    }
    final scrolled = offset + _covered;
    (int, double)? first;
    for (var row = rows.firstChild; row != null; row = rows.childAfter(row)) {
      final at = rows.childScrollOffset(row);
      if (at == null || at > scrolled) break;
      first = (rows.indexOf(row), scrolled - at);
    }
    final (row, above) = first ?? (0, 0.0);
    _putBack(row * columns, hasMoved ? 0 : above, hasMoved: hasMoved, tries: 3);
  }

  /// Scrolls so that [above] of [episode]'s row is over the view's top, or, when
  /// the rows have come from another scroll ([hasMoved]) and an episode with the
  /// focus would be out of view, so that it is the first there, with the focus.
  /// With no [episode] it is for the focus alone. A row that isn't built yet is
  /// guessed at first, and found by the next of [tries].
  void _putBack(
    int? episode,
    double above, {
    required bool hasMoved,
    required int tries,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final rows = mounted ? _rows : null;
      final position = mounted ? Scrollable.maybeOf(context)?.position : null;
      final grid = _grid;
      if (rows == null || position == null || grid == null) return;
      final built = <int, double>{
        for (var row = rows.firstChild; row != null; row = rows.childAfter(row))
          rows.indexOf(row): rows.childScrollOffset(row) ?? 0,
      };
      if (built.isEmpty) return;
      final stop = hasMoved ? _focused : null;
      final focused = stop == null ? -1 : widget.stops.indexOf(stop);
      if (episode == null && focused < 0) return;
      final MapEntry(key: last, value: offset) = built.entries.last;
      final height = last == 0 ? 0.0 : offset / last;
      double placeOf(int row) => built[row] ?? height * row;
      final before = rows.constraints.precedingScrollExtent - _covered;
      var kept = episode ?? 0;
      var over = above;
      var target = before + placeOf(kept ~/ grid.columns) + over;
      // With the first row in view, what is over the rows stays there too.
      if (kept < grid.columns && over == 0) {
        target = math.min(target, position.pixels);
      }
      if (focused >= 0) {
        final top = before + placeOf(focused ~/ grid.columns);
        final view = position.viewportDimension - _covered;
        final from = episode == null ? position.pixels : target;
        if (top < from || top + height > from + view) {
          (kept, over, target) = (focused, 0, top);
        } else if (episode == null) {
          return;
        }
      }
      position.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
      _kept = (
        episode: kept,
        above: over,
        scrolled: position.pixels - before - _covered,
        at: (position, position.pixels),
      );
      if (!built.containsKey(kept ~/ grid.columns) && tries > 1) {
        _putBack(episode, above, hasMoved: hasMoved, tries: tries - 1);
      } else if (focused >= 0) {
        _giveFocusBack(stop!);
      }
    });
  }

  /// Puts the focus back on [stop], when it lost it as the rows came here.
  void _giveFocusBack(String stop) {
    bool hasIt() => stopIdOf(FocusManager.instance.primaryFocus) == stop;
    if (hasIt()) return;
    final engine = FocusEngine.of(context);
    final routeKey = FocusMemory.routeKeyOf(context);
    afterFrameFocus(() {
      if (mounted && !hasIt()) engine.focusStop(routeKey, stop);
    }, requestFrame: true);
  }
}

/// Opens the menu of the episode that looks so, where a pointer asked for it, or
/// null by a key.
typedef EpisodeOptions = void Function(EpisodeLook look, Offset? at);

/// What stands at the end of the title of the episode that looks so, whose card
/// is the stop [stop] ([EpisodeCard.end]).
typedef EpisodeEnd = Widget Function(EpisodeLook look, String stop);

/// The cards of some episodes that were built, by their stops. An episode that
/// looks as it did gets the very same widget again, so a scroll, or a place that
/// the player writes every few seconds, builds no card that doesn't change.
class BuiltEpisodeCards {
  final _built = <String, EpisodeCard>{};

  /// Lets go of every card whose stop isn't one of [stops].
  void keep(Iterable<String> stops) {
    final kept = stops.toSet();
    _built.removeWhere((stop, _) => !kept.contains(stop));
  }

  /// The card of [look], as [EpisodeCard] has it.
  Widget cardOf(
    EpisodeLook look, {
    required String stop,
    required int order,
    required Size picture,
    required VoidCallback? onPlay,
    void Function(Offset? at)? onOptions,
    Widget? end,
    bool isLevel = false,
  }) {
    final before = _built[stop];
    if (before != null &&
        identical(before.look, look) &&
        before.order == order &&
        before.picture == picture &&
        (before.end == null) == (end == null)) {
      return before;
    }
    return _built[stop] = EpisodeCard(
      look: look,
      picture: picture,
      stopId: stop,
      order: order,
      onPlay: onPlay,
      onOptions: onOptions,
      end: end,
      isLevel: isLevel,
    );
  }
}

/// Where the cards of a season that loads will be: still grey places of their
/// size, as a sliver, no more than the view needs. The first says what loads, as
/// it shows, and nothing in it is a stop.
class EpisodeSkeletons extends StatelessWidget {
  const EpisodeSkeletons({super.key});

  @override
  Widget build(BuildContext context) {
    final gutter = context.nf.spacing.gutter;
    final loading = AppLocalizations.of(context)!.loading;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final grid = _gridOf(constraints.crossAxisExtent, gutter);
        return SliverPadding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: grid.margin),
          sliver: SliverList.builder(
            itemCount: math.max(1, _mostSkeletons ~/ grid.columns),
            itemBuilder: (context, index) {
              final row = _rowOf(
                index,
                math.max(_mostSkeletons, grid.columns),
                grid,
                (_) => EpisodePlace(picture: grid.picture),
              );
              if (index > 0) return row;
              return Semantics(
                key: const ValueKey<String>('title-season-loading'),
                container: true,
                liveRegion: true,
                label: loading,
                child: row,
              );
            },
          ),
        );
      },
    );
  }
}
