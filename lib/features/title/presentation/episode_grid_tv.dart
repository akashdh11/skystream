import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/services.dart'
    show KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfButton,
        NfButtonStyle,
        NfContext,
        tvPx;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/features/title/presentation/episode_section.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The board's grid (`TV-details`): three cards side by side, 6 apart, each with
/// a picture of 104 by 58.
const int _columns = 3;
final double _gap = tvPx(12);
final Size _picture = Size(tvPx(208), tvPx(116));

/// How many cards a season that loads shows the places of.
const int _skeletons = 2 * _columns;

/// The cards [cardAt] gives, as the row at [index] of [count] in all, each
/// [height] high.
Widget _rowOf(
  int index,
  int count,
  double height,
  Widget Function(int) cardAt,
) {
  final first = index * _columns;
  return Padding(
    padding: EdgeInsetsDirectional.only(bottom: _gap),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _gap,
      children: [
        for (var at = first; at < first + _columns; at++)
          Expanded(child: at < count ? cardAt(at) : const SizedBox()),
      ],
    ),
  );
}

/// The episodes that a TV's title page shows, as a grid of cards, a sliver of the
/// page, and under them the button that opens the next ones (plan 4C, Task 4C-5;
/// TVN-21).
///
/// Every card is as high as the others ([levelEpisodeCardHeight]), so a row is where
/// it is computed to be: a held key never waits for one to be measured, and any of
/// them can be brought in. Only the rows in view and near it are built.
///
/// ## Focus and keys
///
/// The grid is `title-episodes`. The arrows go from card to card and stay at a
/// row's ends; a short last row takes the press on its last card. It is entered on
/// the episode that had the focus last, else on [entryStop], else on the first.
/// Up from the button goes back to the column that the focus came from.
class TvEpisodeGrid extends StatefulWidget {
  const TvEpisodeGrid({
    super.key,
    required this.looks,
    required this.stops,
    required this.onPlay,
    this.onOptions,
    this.endOf,
    this.entryStop,
    this.nextLabel,
    this.nextStop,
    this.onNext,
  });

  /// The episodes, in the order they are shown in, and the focus stop of each.
  final List<EpisodeLook> looks;
  final List<String> stops;

  final ValueChanged<Episode> onPlay;

  /// Opens an episode's menu, or null for none.
  final EpisodeOptions? onOptions;

  /// What stands at the end of each title ([EpisodeCard.end]), or null for
  /// nothing.
  final EpisodeEnd? endOf;

  /// The stop that the grid is entered on when none in it had the focus yet: the
  /// episode that Play plays. Null, or one that isn't here, for the first.
  final String? entryStop;

  /// What the button that opens the next episodes says, or null for none, its
  /// stop, and what it does.
  final String? nextLabel;
  final String? nextStop;
  final VoidCallback? onNext;

  @override
  State<TvEpisodeGrid> createState() => _TvEpisodeGridState();
}

class _TvEpisodeGridState extends State<TvEpisodeGrid> {
  final _list = GlobalKey();
  final _built = BuiltEpisodeCards();

  /// The column that the focus left the cards from, for the way back up.
  int _column = 0;

  @override
  void didUpdateWidget(TvEpisodeGrid old) {
    super.didUpdateWidget(old);
    if (!identical(old.looks, widget.looks)) _built.keep(widget.stops);
  }

  double get _height =>
      levelEpisodeCardHeight(context, looks: widget.looks, picture: _picture);

  /// Brings the row of the stop at [order] into what the page lays out.
  void _revealOrder(int order) {
    final list = _list.currentContext?.findRenderObject();
    final position = Scrollable.maybeOf(context)?.position;
    if (list is! RenderSliver || position == null) return;
    final top =
        list.constraints.precedingScrollExtent +
        (order ~/ _columns) * (_height + _gap);
    position.jumpTo(
      (top - tvPx(96)).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  /// Notes the column as the focus goes down from a card.
  KeyEventResult _onCardKey(FocusNode node, KeyEvent event) {
    if (event is! KeyUpEvent &&
        event.logicalKey == LogicalKeyboardKey.arrowDown) {
      final at = widget.stops.indexOf(
        stopIdOf(FocusManager.instance.primaryFocus) ?? '',
      );
      if (at >= 0) _column = at % _columns;
    }
    return KeyEventResult.ignored;
  }

  /// Up from the button: the last row, in the column noted, else its last card.
  KeyEventResult _onNextKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || event.logicalKey != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final stops = widget.stops;
    final last = stops.length - 1;
    final inRow = last - last % _columns + _column;
    final moved = FocusEngine.of(context).focusStop(
      FocusMemory.routeKeyOf(context),
      stops[inRow > last ? last : inRow],
    );
    return moved ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// [child] with [onKey] hearing its keys. It holds a sliver as well as a box.
  Widget _hearing(FocusOnKeyEventCallback onKey, Widget child) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: onKey,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final TvEpisodeGrid(:looks, :stops, :nextLabel) = widget;
    final spacing = context.nf.spacing;
    final height = _height;
    final sides = EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter);
    return FocusGroup(
      id: 'title-episodes',
      kind: FocusGroupKind.grid,
      order: 2,
      entry: FocusEntry.remembered,
      entryStopId: widget.entryStop ?? stops.firstOrNull,
      revealOrder: _revealOrder,
      child: SliverMainAxisGroup(
        slivers: [
          _hearing(
            _onCardKey,
            SliverPadding(
              padding: sides,
              sliver: SliverFixedExtentList.builder(
                key: _list,
                itemExtent: height + _gap,
                itemCount: (looks.length / _columns).ceil(),
                itemBuilder: (context, row) => _rowOf(
                  row,
                  looks.length,
                  height,
                  (at) => _built.cardOf(
                    looks[at],
                    stop: stops[at],
                    order: at,
                    picture: _picture,
                    onPlay: () => widget.onPlay(looks[at].episode),
                    onOptions: widget.onOptions == null
                        ? null
                        : (from) => widget.onOptions?.call(looks[at], from),
                    end: widget.endOf?.call(looks[at], stops[at]),
                  ),
                ),
              ),
            ),
          ),
          if (nextLabel != null)
            SliverPadding(
              padding: sides,
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(top: spacing.s8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _hearing(
                      _onNextKey,
                      NfButton(
                        label: nextLabel,
                        onPressed: widget.onNext,
                        style: NfButtonStyle.tonal,
                        stopId: widget.nextStop,
                        order: looks.length,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Where the cards of a season that loads will be on a TV: still grey places. The
/// first says what loads, as it shows, and nothing in it is a stop.
class TvEpisodeSkeletons extends StatelessWidget {
  const TvEpisodeSkeletons({super.key});

  @override
  Widget build(BuildContext context) {
    final height = levelEpisodeCardHeight(
      context,
      looks: const [],
      picture: _picture,
    );
    return SliverPadding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: context.nf.spacing.gutter,
      ),
      sliver: SliverToBoxAdapter(
        child: Semantics(
          key: const ValueKey<String>('title-season-loading'),
          container: true,
          liveRegion: true,
          label: AppLocalizations.of(context)!.loading,
          child: Column(
            children: [
              for (var row = 0; row < _skeletons ~/ _columns; row++)
                SizedBox(
                  height: height + _gap,
                  child: _rowOf(
                    row,
                    _skeletons,
                    height,
                    (_) => EpisodePlace(picture: _picture),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
