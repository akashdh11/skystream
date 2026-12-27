/// U3, Search on a TV (plan 3T, Appendix A's U3): its geometry in native dp,
/// board px ÷ 2 (Ruling 3T-2), named once here, and its layout, [SearchU3].
///
/// For a left-to-right 960 × 540 dp TV, the keyboard column starts at the
/// shell's start inset and the TV gutter, 88 dp, and is [kU3ColumnWidth]
/// wide; the results column's content starts [kU3ColumnGap] past it, at
/// 400 dp. The band, the field and the pills, has its top [kU3BandTop] under
/// the view's top inset and is [kU3BandHeight] high. Right to left mirrors
/// it, start for left.
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEntry, FocusGroup, FocusGroupKind, NfContext, tvPx;
import 'package:skystream/common/widgets/scaled_line_height.dart';

/// The results column's group on a TV (Ruling 3T-8): the results, and only
/// them, so its memory is the card or the tile they last focused, which a
/// tab return reads (`FocusMemory.lastStop`), as the list's kept place does.
const String searchColumnGroup = 'search-column';

/// The keyboard column's width, `tvPx(552)`, 276 dp: the field's on a TV, and
/// the letter grid's.
final double kU3ColumnWidth = tvPx(552);

/// The gap between the keyboard column and the results column, `tvPx(72)`,
/// 36 dp: in the band, between the field and the pills.
final double kU3ColumnGap = tvPx(72);

/// The band's top under the view's top inset, `tvPx(48)`, 24 dp.
final double kU3BandTop = tvPx(48);

/// The band's height, `tvPx(88)`, 44 dp: a tall pill's.
final double kU3BandHeight = tvPx(88);

/// U3 (AA:172): the band over a keyboard column that never scrolls and a
/// results column, the only part that scrolls, padded and clipped as
/// Ruling 3T-2 says. Its children are built in that order: the band's,
/// the grid's and the caption's, then the results', then the panel's.
///
/// It is laid out in the page's content box, which the screen gives it: from
/// the shell's start inset, `s`, to the end inset, and from the view's top
/// inset to its bottom inset. With `g` the TV's gutter (48 dp), on a
/// left-to-right 960 × 540 dp TV, where `s` is 40 dp:
/// - **The band** is [kU3BandTop] (24 dp) under the box's top and
///   [kU3BandHeight] (44 dp) high, `g` in from either side: the [bar] in it
///   at its start, centred on its height, so its field starts at `s + g`
///   (88 dp). A bar that larger text makes taller takes its own height, as
///   the kit's controls take the line their label needs; a TV takes no text
///   scale (`NfTextScaling`), so there the band is 44 dp.
/// - **The keyboard column** starts at `s + g`, [kU3ColumnWidth] (276 dp)
///   wide, under the band by the TV's control gap (12 dp): the [grid], then
///   the [caption] 12 dp under it, on a line one line of the TV's caption
///   type high (14 dp) and as wide as the column, in text-3. The line is
///   kept whether the caption shows or not. Nothing in the column scrolls.
/// - **The results column**, [results], is the box from `s`, its body from
///   the grid's top to the box's bottom, laid out with a start padding of
///   [kU3ColumnWidth] and [kU3ColumnGap] (312 dp, so its padded edge is at
///   352 dp) and a bottom one of 24 dp. The kit's gutter, which a rail, the
///   chips' band, the summary and a section's header take themselves, then
///   puts their content at 400 dp.
/// - **Its clip:** the column is clipped `g`, [kU3ColumnWidth] and 16 dp (340
///   dp) into its box, 380 dp on the screen, by a `ClipRect` of
///   `Clip.hardEdge` whose clipper reads the direction: a rect clip, never a
///   saveLayer. A rail scrolled along then slides under the gap between the
///   columns, and never draws under a key or its ×1.1 growth, the widest of
///   which is the Search key's, 13.8 dp. The clip takes hits as it takes
///   paint, so a key under the column's box takes its pointer.
/// - **The panel**, [panel], while the screen gives one, is laid in the
///   results column's place, padded and clipped as the results are, over
///   them.
///
/// ## Focus (Ruling 3T-8)
///
/// The results are one group, [searchColumnGroup], a
/// [FocusGroupKind.panel]: inside it a press moves by the boxes, and at each
/// of its edges [onColumnEdge] is asked, with the press's side of the
/// screen. It is entered on the child nearest the press that enters it
/// ([FocusEntry.nearest]), as the engine's Down from a pill does, on to the
/// first band, while the results' entry rule leaves that press to it. The
/// panel lies outside that group, so the group's memory is the results'
/// alone; the screen gives the panel's group the same `onEdge`, so one rule
/// decides for both.
///
/// Right to left mirrors it all, start for left: the keyboard column on the
/// right. The grid keeps its own left-to-right `Directionality` (Ruling
/// 3T-3).
///
/// Its extents are fixed: the band, the grid and the caption's line keep
/// their size from the first build, whatever the field holds, the caption
/// shown or not, and whatever the results show.
///
/// Off a TV the screen builds none of it.
///
/// Explore's own search is laid out in it too (plan 3S, Task 3S-12), with its
/// field alone in the band and nothing said under the grid.
class SearchU3 extends StatelessWidget {
  /// U3's layout of [bar], [grid], [caption] and [results], with [panel] over
  /// the results while the screen gives one, and the results' group's edges
  /// [onColumnEdge]'s.
  const SearchU3({
    super.key,
    required this.bar,
    required this.grid,
    required this.caption,
    required this.results,
    required this.onColumnEdge,
    this.panel,
  });

  /// The band's row: the field at the keyboard column's width, then the
  /// pills, as Search's bar lays them out on a TV.
  final Widget bar;

  /// The letter grid, under the band at the keyboard column's start.
  final Widget grid;

  /// The caption under the grid, on its kept line, shown or not.
  final Widget caption;

  /// The results column's body, built with the padding it is laid out in.
  final Widget Function(EdgeInsetsDirectional padding) results;

  /// What a press at an edge of the results' group does, given the press's
  /// side of the screen: true when it moved focus, else the groups around
  /// are asked (`FocusGroup.onEdge`).
  final bool Function(TraversalDirection direction) onColumnEdge;

  /// The panel, built with the padding the results are laid out in, in their
  /// place and over them, outside their group; null while none shows.
  final Widget Function(EdgeInsetsDirectional padding)? panel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final gutter = spacing.gutter;
    final gap = spacing.tvControlGap;
    final type = tokens.typography.caption;
    // The results column's padding: past the keyboard column and the gap.
    final padding = EdgeInsetsDirectional.only(
      start: kU3ColumnWidth + kU3ColumnGap,
      bottom: spacing.s24,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The band: the bar centred in it, the field at the column's start.
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            gutter,
            kU3BandTop,
            gutter,
            0,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: kU3BandHeight),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: bar,
            ),
          ),
        ),
        SizedBox(height: gap),
        Expanded(
          child: Stack(
            children: [
              // The keyboard column, which never scrolls: the grid, and the
              // caption's line under it.
              PositionedDirectional(
                start: gutter,
                top: 0,
                width: kU3ColumnWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    grid,
                    SizedBox(height: spacing.s12),
                    SizedBox(
                      width: kU3ColumnWidth,
                      height: scaledLineHeight(
                        MediaQuery.textScalerOf(context),
                        type,
                      ),
                      child: DefaultTextStyle(
                        style: type.copyWith(color: tokens.colors.text3),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child: caption,
                      ),
                    ),
                  ],
                ),
              ),
              // The results column: its box from the page's start, padded
              // past the keyboard column and the gap, and clipped short of
              // the keys. The results are its group; the panel, over them,
              // is not.
              Positioned.fill(
                child: ClipRect(
                  clipper: _ColumnClip(
                    start: gutter + kU3ColumnWidth + spacing.s16,
                    direction: Directionality.of(context),
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      FocusGroup(
                        id: searchColumnGroup,
                        kind: FocusGroupKind.panel,
                        entry: FocusEntry.nearest,
                        onEdge: onColumnEdge,
                        child: results(padding),
                      ),
                      if (panel case final panel?) panel(padding),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The results column's clip (Ruling 3T-2): its box, less its first [start]
/// dp on the start side of [direction], the keyboard column's side.
class _ColumnClip extends CustomClipper<Rect> {
  const _ColumnClip({required this.start, required this.direction});

  /// How far into the box, from its start side, the clip begins.
  final double start;

  /// The page's direction, whose start is the keyboard column's side.
  final TextDirection direction;

  @override
  Rect getClip(Size size) => switch (direction) {
    TextDirection.ltr => Rect.fromLTRB(start, 0, size.width, size.height),
    TextDirection.rtl => Rect.fromLTRB(0, 0, size.width - start, size.height),
  };

  @override
  bool shouldReclip(_ColumnClip oldClipper) =>
      oldClipper.start != start || oldClipper.direction != direction;
}
