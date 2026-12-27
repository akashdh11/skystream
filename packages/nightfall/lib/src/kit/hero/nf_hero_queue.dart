import 'dart:math' as math;

import 'package:flutter/foundation.dart' show internal;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        EdgeInsetsDirectional,
        FontWeight,
        Radius,
        RoundedRectangleBorder,
        Size,
        TextOverflow;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        ClipRRect,
        Column,
        CrossAxisAlignment,
        ExcludeSemantics,
        Flexible,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        SizedBox,
        StatelessWidget,
        Text,
        ValueChanged,
        Widget;

import '../../artwork/nf_artwork.dart' show NfArtwork;
import '../../focus/focus_group.dart' show FocusGroup, FocusGroupKind;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../cards/nf_card.dart' show NfArtInkBorder;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import '../text/nf_eyebrow.dart' show NfEyebrow;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import '../text/nf_own_way.dart' show NfOwnWay;
import 'hero_picture.dart' show hasStandIn, heroPictureOf, posterAlignment;
import 'nf_hero_slide.dart' show NfHeroSlide;

/// A thumbnail's box, as the board draws it (H10): 136 × 77 dp, a 16:9
/// backdrop.
const double _thumbWidth = 136;
const double _thumbHeight = 77;

/// The most thumbnails the queue shows: the next four slides (H10).
const int _most = 4;

/// The fewest it is worth showing where there is less room.
const int _least = 2;

/// The gap between two thumbnails.
const double _between = 12;

/// What is added to the position's spaces, as a part of its size: at a
/// caption's size the font's own is 2 dp, and "1 of 7" read as "1of7" beside
/// the label's tracked capitals.
const double _wordGap = 1 / 6;

/// The gap under the heading, whose box is 4 dp higher at its foot than the
/// hero's discs in it, so a disc ends the board's 12 dp over the thumbnails; and the gap from a thumbnail to its title.
const double _gap = 8;

/// What comes next in a desktop hero (H10; plan 3S, decisions 4 and 7): the
/// heading, [label] in capitals and where the hero is, "1 of 7", and under it
/// the next slides in a row, each a thumbnail over its title. `NfHero` draws it
/// at its art's bottom end on large windows when it is given a `queueLabel`.
///
/// - **The heading:** [label], `caption` at 600 in capitals, and the position,
///   `positionLabel(current + 1, count)`, `caption` after it, both in text-1, as
///   they lie where the hero's scrim is light. [headingInset] keeps the heading's
///   end free for the hero's discs. The label stays whole: where both have no room
///   beside the discs, as over two thumbnails in large text, the position goes. The
///   dashes say it too. A screen reader hears the label alone: the slide's own name
///   says where the hero is.
/// - **The thumbnails:** the slides after [current], after the last the first,
///   [shown] at most and never [current] itself, each a 136 × 77 dp
///   `NfArtwork` of the slide's backdrop, or of its poster, cropped, where it has
///   none (`heroPictureOf`), decoded for that box, with its headers
///   and a card's corners, and the slide's title as its fallback, which a slide
///   with neither shows. The title lies under it, `label` in text-1 on one
///   line. A tap on either pages the hero to the slide through [onSelect].
///   Each is a stop `'<id>.queue.<k>'`, `k` its place from 0, in a row group
///   `'<id>.queue'`, a button named `'<semanticLabel ?? title>, <position>'`.
///   It takes the artwork ring round its picture on keyboard focus.
///
/// It shows no seconds and draws nothing on a timer (R3-11): it is drawn again
/// only when [current] or [slides] change, which in a hero is at a change's
/// start. A thumbnail whose picture is not yet loaded fades it in as it lands,
/// as any `NfArtwork` does. It doesn't scroll, so a wheel over it scrolls the
/// page.
///
/// The labels are parameters: the kit holds no strings.
class NfHeroQueue extends StatelessWidget {
  /// The queue of the hero [id] over [slides], on [current], titled [label].
  const NfHeroQueue({
    super.key,
    required this.id,
    required this.slides,
    required this.current,
    required this.label,
    required this.positionLabel,
    required this.onSelect,
    this.shown = _most,
    this.headingInset = 0,
    this.failedBackdrops = const {},
    this.onBackdropFailed,
  }) : assert(shown >= 1 && shown <= _most, 'one to four thumbnails'),
       assert(headingInset >= 0, 'an inset is a width');

  /// The hero's id: the prefix of the thumbnails' stops and of their group.
  final String id;

  /// The hero's slides, one at least.
  final List<NfHeroSlide> slides;

  /// The index of the slide that shows.
  final int current;

  /// The heading's first part, as it is written: "Up next".
  final String label;

  /// The position in the heading, and in each thumbnail's name: "1 of 7" for
  /// `number` 1 of `count` 7.
  final String Function(int number, int count) positionLabel;

  /// Called with the index of a thumbnail's slide when it is tapped or
  /// activated.
  final ValueChanged<int> onSelect;

  /// How many thumbnails there is room for, four at most, which the hero works
  /// out from its window. Fewer show when fewer slides are left.
  final int shown;

  /// How much of the heading's end stays free, in dp.
  final double headingInset;

  /// The backdrops that have failed to load, by their addresses: a slide with a
  /// poster shows that in place of one of them.
  final Set<String> failedBackdrops;

  /// Called with the address of a backdrop that has failed to load, of a slide
  /// that has a poster.
  final ValueChanged<String>? onBackdropFailed;

  /// A thumbnail's box, 136 × 77 dp, which its backdrop is decoded for.
  ///
  /// The kit's plumbing, as `NfOverlayRoute.openCount` is: the hero's
  /// eviction of a thumbnail that left reads it (Ruling 3C-62).
  @internal
  static const Size thumbnail = Size(_thumbWidth, _thumbHeight);

  /// The indexes of the slides the queue of [count] slides on [current]
  /// shows, in order: the ones after it, after the last the first, [shown] at
  /// most and never [current] itself.
  ///
  /// The kit's plumbing, as [thumbnail] is.
  @internal
  static List<int> upNext(int current, int count, int shown) => [
    for (var k = 1; k <= math.min(shown, count - 1); k++) (current + k) % count,
  ];

  /// How far the see-through panel that the hero lays under the queue reaches past
  /// it, at its sides and its foot, and over its heading, whose box is higher than
  /// its words already.
  ///
  /// The kit's plumbing, as [thumbnail] is.
  @internal
  static const double panelPast = 14, panelOver = 8;

  /// How wide the queue of [count] slides is with [shown] thumbnails at most. One
  /// alone is too narrow for the heading over it.
  ///
  /// The kit's plumbing, as [thumbnail] is.
  @internal
  static double widthFor(int count, int shown) {
    final columns = math.max(math.min(shown, count - 1), _least);
    return columns * (_thumbWidth + _between) - _between;
  }

  /// The most thumbnails a queue has, whatever the room.
  static const int most = _most;

  /// How many thumbnails fit beside each other in [width]: four at most, and
  /// none where not even two do.
  ///
  /// The kit's plumbing, as [thumbnail] is.
  @internal
  static int fitting(double width) {
    final fit = ((width + _between) / (_thumbWidth + _between)).floor();
    return fit < _least ? 0 : math.min(fit, _most);
  }

  /// How high the queue is at the text scale of [context], how high its heading
  /// is at its top, which holds a touch target, and how high the heading's one
  /// line is, in the middle of it. Worked out, and never measured.
  ///
  /// The kit's plumbing, as [thumbnail] is.
  @internal
  static ({double height, double heading, double line}) heightsOf(
    BuildContext context,
  ) {
    final tokens = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    final line = scaledLineHeight(scaler, tokens.typography.caption);
    final title = scaledLineHeight(scaler, tokens.typography.label);
    final heading = math.max(tokens.sizes.touchTarget, line);
    return (
      height: heading + _gap + _thumbHeight + _gap + title,
      heading: heading,
      line: line,
    );
  }

  @override
  Widget build(BuildContext context) {
    assert(slides.isNotEmpty, 'a queue has one slide at least');
    assert(
      current >= 0 && current < slides.length,
      'current is one of the slides',
    );
    final tokens = context.nf;
    final next = upNext(current, slides.length, shown);
    final width = widthFor(slides.length, shown);
    final position = positionLabel(current + 1, slides.length);
    final caption = tokens.typography.caption;
    final style = caption.copyWith(
      fontWeight: FontWeight.w600,
      color: tokens.colors.text1,
      wordSpacing:
          _wordGap * MediaQuery.textScalerOf(context).scale(caption.fontSize!),
    );
    final both =
        NfEyebrow.leastWidthOf(context, label) +
        _gap +
        nfLabelWidthOf(context, position, style);
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: heightsOf(context).heading,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: headingInset),
              child: Row(
                spacing: _gap,
                children: [
                  Flexible(child: NfEyebrow(label)),
                  // For the eye: the slide's own name says it.
                  if (both <= width - headingInset)
                    ExcludeSemantics(
                      child: Text(
                        position,
                        maxLines: 1,
                        softWrap: false,
                        style: style,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (next.isNotEmpty) ...[
            const SizedBox(height: _gap),
            FocusGroup(
              id: '$id.queue',
              kind: FocusGroupKind.row,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: _between,
                children: [
                  for (final (k, slide) in next.indexed)
                    _thumbnail(context, k, slide),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The [k]th thumbnail, of the slide at [slide], over its title.
  Widget _thumbnail(BuildContext context, int k, int slide) {
    final tokens = context.nf;
    final shown = slides[slide];
    final picture = heroPictureOf(shown, failed: failedBackdrops);
    final radius = tokens.radii.card;
    final corners = BorderRadius.all(Radius.circular(radius));
    final shape = RoundedRectangleBorder(borderRadius: corners);
    // Made here and not in the control's builder, so that focus and a pointer
    // build none of it.
    final drawn = ClipRRect(
      borderRadius: corners,
      child: NfArtwork(
        url: picture.url,
        kind: picture.kind,
        width: _thumbWidth,
        height: _thumbHeight,
        alignment: posterAlignment,
        headers: picture.headers,
        onFailed: hasStandIn(shown, picture) && onBackdropFailed != null
            ? () => onBackdropFailed!(picture.url)
            : null,
        // A slide with no picture at all shows its title, where the kit's bare
        // surface would vanish into the art's own.
        fallbackTitle: shown.title,
      ),
    );
    final way = NfOwnWay.ofName(context, shown.title);
    // For the eye: the control's name says it.
    final title = ExcludeSemantics(
      child: NfLettersFeet(
        child: Text(
          shown.title,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          textDirection: way.textDirection,
          textAlign: way.textAlign,
          style: tokens.typography.label.copyWith(color: tokens.colors.text1),
          strutStyle: lineStrut(tokens.typography.label),
        ),
      ),
    );
    return NfInteractive(
      kind: NfInteractionKind.artwork,
      stopId: '$id.queue.$k',
      onTap: () => onSelect(slide),
      semanticLabel:
          '${shown.semanticLabel ?? shown.title}, '
          '${positionLabel(slide + 1, slides.length)}',
      shape: shape,
      // The ink fills the picture, as a card's does, and not the title.
      inkShape: NfArtInkBorder(artHeight: _thumbHeight, radius: radius),
      builder: (context, state) => SizedBox(
        width: _thumbWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: _gap,
          children: [
            NfFocusRing(
              visible: state.artworkRing,
              shape: shape,
              placement: NfRingPlacement.artwork,
              child: drawn,
            ),
            title,
          ],
        ),
      ),
    );
  }
}
