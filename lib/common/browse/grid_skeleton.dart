/// The grey boxes of a grid whose titles are still to come: a grid page's, and
/// Search's from one provider (plan 3I, Task 3I-7c).
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfContext, NfPosterCard, NfPosterGrid, NfSkeleton;
import 'package:skystream/common/widgets/scaled_line_height.dart';

/// The gap between one row of the grid and the next: 16 dp, a TV's too (the
/// board's 32 px).
const double _rowGap = 16;

/// Two rows of static skeleton cells, where page 0's first rows will be: at
/// `NfPosterGrid.layoutOf`'s columns and sizes for the sliver's width, inside
/// the gutters, the rows 16 dp apart. Each cell is a box of the poster's 2:3,
/// or of a [landscape] card's 16:9, then the caption gap, a title bar 0.8 of
/// the cell wide and, at two caption lines, a caption bar half the cell wide,
/// each in the middle of its line, so a cell is the grid's row high. No
/// spinner (R3-70), and nothing moves.
class GridSkeleton extends StatelessWidget {
  const GridSkeleton({
    super.key,
    required this.captionLines,
    this.landscape = false,
    this.leastCell,
  });

  /// How many caption lines the grid's cards will have, 1 or 2.
  final int captionLines;

  /// The least width of a poster's cell, as the grid's (`NfPosterGrid.leastCell`).
  final double? leastCell;

  /// Whether the cards will be 16:9, not posters.
  final bool landscape;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final layout = NfPosterGrid.layoutOf(
        context,
        constraints.crossAxisExtent,
        captionLines: captionLines,
        landscape: landscape,
        leastCell: landscape ? null : leastCell,
      );
      final tokens = context.nf;
      final sizes = tokens.sizes;
      return SliverPadding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tokens.spacing.gutter,
        ),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: layout.columns,
            mainAxisExtent: layout.rowExtent,
            mainAxisSpacing: _rowGap,
            crossAxisSpacing: landscape
                ? sizes.railGapWide
                : sizes.railGapPoster,
          ),
          delegate: SliverChildListDelegate(addAutomaticKeepAlives: false, [
            for (var i = 0; i < 2 * layout.columns; i++)
              _SkeletonCell(
                width: layout.cellWidth,
                height: layout.cellWidth * (landscape ? 9 / 16 : 1.5),
                captionLines: captionLines,
              ),
          ]),
        ),
      );
    },
  );
}

/// One skeleton cell [width] wide, its art's box [height] high: see
/// [GridSkeleton].
class _SkeletonCell extends StatelessWidget {
  const _SkeletonCell({
    required this.width,
    required this.height,
    required this.captionLines,
  });

  final double width;

  final double height;

  final int captionLines;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final type = tokens.typography;
    final scaler = MediaQuery.textScalerOf(context);
    final line = scaledLineHeight(scaler, type.label);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NfSkeleton.box(width: width, height: height),
        SizedBox(height: tokens.sizes.captionGap),
        _SkeletonLine(
          height: line,
          bar: NfSkeleton.text(width: width * 0.8),
        ),
        if (captionLines == 2)
          _SkeletonLine(
            height: scaledLineHeight(scaler, type.caption),
            bar: NfSkeleton.text(width: width * 0.5, caption: true),
          ),
        // The room of a title's second line.
        SizedBox(height: (NfPosterCard.titleLinesOf(context) - 1) * line),
      ],
    );
  }
}

/// A line of a skeleton cell, [height] high: its [bar], at the start, in the
/// middle of the line.
class _SkeletonLine extends StatelessWidget {
  const _SkeletonLine({required this.height, required this.bar});

  final double height;

  final Widget bar;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Align(alignment: AlignmentDirectional.centerStart, child: bar),
  );
}
