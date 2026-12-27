import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfSectionHeader;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/title/presentation/title_layouts.dart'
    show TitleLayout, TitleShape, TitleSizes;

/// The measures of the rows under a title's episodes, by the page they stand on
/// (plan 4C, Task 4C-4): its cast and its trailers. The posters of what is like
/// it are the kit's own.
enum TitleRowSizes {
  /// A page under 600 dp wide.
  narrow(circle: 72, person: 96, trailer: 200, gap: 12, between: 32),

  /// A page of one column from 600 dp.
  medium(circle: 80, person: 112, trailer: 240, gap: 16, between: 32),

  /// The page of two panes, or of a desktop.
  wide(circle: 80, person: 112, trailer: 284, gap: 16, between: 40),

  /// A TV's page (board `TV-details`).
  tv(circle: 60, person: 66, trailer: 192, gap: 12, between: 36, disc: 30);

  const TitleRowSizes({
    required this.circle,
    required this.person,
    required this.trailer,
    required this.gap,
    required this.between,
    this.disc = 40,
  });

  /// The sizes of the rows on a page laid out as [layout].
  factory TitleRowSizes.of(TitleLayout layout) => switch (layout.sizes) {
    TitleSizes.tv => tv,
    TitleSizes.narrow => narrow,
    // The story's pane of a low window is as narrow as a phone.
    TitleSizes.low => layout.shape == TitleShape.panes ? narrow : medium,
    TitleSizes.wide => layout.shape == TitleShape.column ? medium : wide,
  };

  /// How wide a person's picture is, a circle, and the cell with their name.
  final double circle, person;

  /// How wide a trailer's picture is, which is 16:9.
  final double trailer;

  /// What lies between two of a row.
  final double gap;

  /// What lies over each section.
  final double between;

  /// The disc on a trailer's picture that says it plays.
  final double disc;
}

/// A section under a title's episodes: its heading over one [row].
class TitleSection extends StatelessWidget {
  const TitleSection({
    super.key,
    required this.heading,
    required this.inset,
    required this.row,
  });

  final String heading;

  /// What the window keeps free at its sides, before the page's gutter: the row
  /// scrolls under it, and the heading stands inside it.
  final EdgeInsetsDirectional inset;

  /// The row, which has the page's gutter in itself.
  final Widget row;

  /// How high a section is with a row [rowHeight] high.
  static double heightOf(BuildContext context, double rowHeight) =>
      _headingOf(context) + context.nf.spacing.headerToCards + rowHeight;

  static double _headingOf(BuildContext context) => scaledLineHeight(
    MediaQuery.textScalerOf(context),
    context.nf.typography.titleM,
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: _headingOf(context),
        child: Padding(
          padding: inset,
          child: NfSectionHeader(title: heading, maxLines: 1),
        ),
      ),
      SizedBox(height: context.nf.spacing.headerToCards),
      row,
    ],
  );
}
