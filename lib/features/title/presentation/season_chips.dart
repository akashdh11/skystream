import 'dart:math' as math;

import 'package:collection/collection.dart' show IterableDoubleExtension;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        NfChip,
        NfContext,
        NfSeasonTile,
        NfSkeleton,
        RevealPolicy,
        ScrollReveal,
        kNoListCount,
        reduceMotionOf,
        tvPx;

/// The stop id of [season]'s chip, or of its tile.
String seasonStop(int season) => 'title-season-$season';

/// A chip for each of a series' [seasons], in one row that scrolls along itself,
/// [season]'s selected (plan 4C, Task 4C-3). A tap shows that season
/// ([onSelect]).
///
/// The row is as wide as the page, and has its gutter in itself. The selected
/// chip is all in view from the start, and comes into view when another one is
/// selected. Only the chips near the view are built: a series can have sixty.
///
/// The row is the focus group `title-seasons`, and each chip the stop
/// `title-season-<n>`. The focus comes to the selected one, wherever in the row it
/// was before: as it leaves, the selected one is brought back into view.
class SeasonChips extends StatelessWidget {
  const SeasonChips({
    super.key,
    required this.seasons,
    required this.season,
    required this.onSelect,
    this.gutter,
  });

  /// The number of each season and what its chip says, in their order
  /// (`seasonTextsOf`).
  final Map<int, String> seasons;

  /// The season shown.
  final int season;

  final ValueChanged<int> onSelect;

  /// What the row keeps clear at its ends, or null for the page's gutter.
  final double? gutter;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final isTv = FormFactor.of(context).isTv;
    final gutter = this.gutter ?? tokens.spacing.gutter;
    final labels = seasons.values.toList(growable: false);
    final letter =
        MediaQuery.textScalerOf(context)
            .scale(tokens.typography.label.fontSize!) *
        0.55;
    return _SeasonRow(
      numbers: seasons.keys.toList(growable: false),
      season: season,
      gutter: gutter,
      height: NfChip.heightOf(context),
      // A TV keeps its chips apart so that the focused one's growth never
      // touches the next.
      gap: isTv ? tvPx(24) : tokens.spacing.s8,
      // A focused chip of a TV grows past the row.
      clip: isTv ? Clip.none : Clip.hardEdge,
      // By how many letters it has: how wide it is, is only known once it is
      // built.
      widthOf: (index) =>
          labels[index].length * letter + 2 * tokens.sizes.chipPadding,
      itemOf: (index, number, room) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: math.max(0, room - 2 * gutter)),
        child: Center(
          widthFactor: 1,
          child: NfChip(
            label: labels[index],
            selected: number == season,
            filled: true,
            onSelected: (_) => onSelect(number),
            stopId: seasonStop(number),
            order: index,
          ),
        ),
      ),
    );
  }
}

/// What a season's tile shows: its name, how many episodes it has in words, and
/// its poster's address.
typedef SeasonLook = ({String name, String? count, String? posterUrl});

/// A poster for each of a series' [seasons] in place of its chip, the open one
/// with a check (plan 4D, 4D-R10). In everything else the row is that of
/// [SeasonChips], with the same stops.
class SeasonTiles extends StatelessWidget {
  const SeasonTiles({
    super.key,
    required this.seasons,
    required this.season,
    required this.onSelect,
  });

  /// The number of each season and how it looks, in their order.
  final Map<int, SeasonLook> seasons;

  /// The season shown.
  final int season;

  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final looks = seasons.values.toList(growable: false);
    final width = NfSeasonTile.widthOf(context);
    return _SeasonRow(
      numbers: seasons.keys.toList(growable: false),
      season: season,
      gutter: context.nf.spacing.gutter,
      height: NfSeasonTile.heightOf(context),
      gap: context.nf.spacing.s12,
      // The ring of a keyboard's focus lies round the poster, past the row.
      clip: Clip.none,
      widthOf: (_) => width,
      itemOf: (index, number, _) {
        final (:name, :count, :posterUrl) = looks[index];
        return NfSeasonTile(
          name: name,
          count: count,
          posterUrl: posterUrl,
          selected: number == season,
          onTap: () => onSelect(number),
          stopId: seasonStop(number),
          order: index,
        );
      },
    );
  }
}

/// Where [SeasonTiles] will be: still grey places of their size, and no stop.
class SeasonTilePlaces extends StatelessWidget {
  const SeasonTilePlaces({super.key});

  /// More than any window that has them is wide.
  static const int _most = 12;

  @override
  Widget build(BuildContext context) {
    final spacing = context.nf.spacing;
    final width = NfSeasonTile.widthOf(context);
    return SizedBox(
      height: NfSeasonTile.heightOf(context),
      child: ExcludeSemantics(
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsetsDirectional.symmetric(horizontal: spacing.gutter),
          itemCount: _most,
          separatorBuilder: (_, _) => SizedBox(width: spacing.s12),
          itemBuilder: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: spacing.s8,
            children: [
              // A poster is half as high again as it is wide.
              NfSkeleton.box(width: width, height: width * 1.5),
              NfSkeleton.text(width: width * .7),
            ],
          ),
        ),
      ),
    );
  }
}

/// The row of a series' seasons, whatever stands for one.
class _SeasonRow extends StatefulWidget {
  const _SeasonRow({
    required this.numbers,
    required this.season,
    required this.gutter,
    required this.height,
    required this.gap,
    required this.clip,
    required this.widthOf,
    required this.itemOf,
  });

  /// The seasons in their order, and the one that is selected.
  final List<int> numbers;
  final int season;

  final double gutter, height, gap;
  final Clip clip;

  /// How wide the item at an index is, about.
  final double Function(int index) widthOf;

  /// The item at an index, a season's, in a row as wide as `room`.
  final Widget Function(int index, int number, double room) itemOf;

  @override
  State<_SeasonRow> createState() => _SeasonRowState();
}

class _SeasonRowState extends State<_SeasonRow> {
  final _items = <int, GlobalKey>{};
  ScrollController? _scroll;

  int get _selected => widget.numbers.indexOf(widget.season);

  @override
  void initState() {
    super.initState();
    _reveal(animate: false, tries: 3);
  }

  @override
  void didUpdateWidget(_SeasonRow old) {
    super.didUpdateWidget(old);
    if (old.season != widget.season) {
      _reveal(animate: !reduceMotionOf(context), tries: 3);
    }
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  /// How far the row has to scroll, about, for the selected item to stand in the
  /// middle. Where it is is only known once it is built. The row is [room] wide.
  double _guess(double room) {
    final selected = _selected;
    if (selected <= 0) return 0;
    final widths = [
      for (var index = 0; index < widget.numbers.length; index++)
        widget.widthOf(index) + widget.gap,
    ];
    final before = widths.take(selected).sum;
    return math.max(
      0,
      math.min(before - (room - widths[selected]) / 2, widths.sum - room),
    );
  }

  /// Brings the selected item into view, a gutter from the row's ends. One that
  /// isn't built yet is guessed at first, and found by the next of [tries].
  void _reveal({required bool animate, required int tries}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final scroll = _scroll;
      if (!mounted || scroll == null || !scroll.hasClients) return;
      final item = _items[widget.season]?.currentContext;
      if (item != null) {
        return ScrollReveal.reveal(
          item,
          RevealPolicy.nearPageStart(widget.gutter),
          animate: animate,
        );
      }
      final last = widget.numbers.length - 1;
      if (tries == 1 || last < 1) return;
      final ScrollPosition(:minScrollExtent, :maxScrollExtent) =
          scroll.position;
      scroll.jumpTo(
        (maxScrollExtent * _selected / last).clamp(
          minScrollExtent,
          maxScrollExtent,
        ),
      );
      _reveal(animate: false, tries: tries - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final _SeasonRow(:numbers, :season, :gutter, :gap) = widget;
    final row = FocusGroup(
      id: 'title-seasons',
      kind: FocusGroupKind.chips,
      order: 0,
      entry: FocusEntry.first,
      entryStopId: seasonStop(season),
      child: SizedBox(
        height: widget.height,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView.builder(
            controller: _scroll ??= ScrollController(
              initialScrollOffset: _guess(constraints.maxWidth),
            ),
            scrollDirection: Axis.horizontal,
            clipBehavior: widget.clip,
            padding: EdgeInsetsDirectional.symmetric(horizontal: gutter),
            itemCount: numbers.length,
            semanticChildCount: kNoListCount,
            itemBuilder: (_, index) => Padding(
              padding: EdgeInsetsDirectional.only(
                end: index == numbers.length - 1 ? 0 : gap,
              ),
              child: KeyedSubtree(
                key: _items.putIfAbsent(numbers[index], GlobalKey.new),
                child: widget.itemOf(
                  index,
                  numbers[index],
                  constraints.maxWidth,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (isIn) {
        if (!isIn) _reveal(animate: false, tries: 3);
      },
      child: row,
    );
  }
}
