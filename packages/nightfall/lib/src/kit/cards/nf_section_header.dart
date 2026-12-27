import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show VoidCallback, clampDouble, immutable;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        EdgeInsetsDirectional,
        StadiumBorder,
        TextBaseline,
        TextDirection,
        TextOverflow,
        TextWidthBasis;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxHitTestResult,
        ChildLayoutHelper,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        Offset,
        PaintingContext,
        RenderBox,
        RenderBoxContainerDefaultsMixin,
        RenderObject,
        Size;
import 'package:flutter/widgets.dart'
    show
        Align,
        BuildContext,
        Directionality,
        ExcludeSemantics,
        Flexible,
        Icon,
        IconData,
        MainAxisSize,
        MediaQuery,
        MergeSemantics,
        MultiChildRenderObjectWidget,
        Padding,
        Row,
        Semantics,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../controls/nf_button.dart' show NfButton, NfButtonSize, NfButtonStyle;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import '../text/nf_own_way.dart' show NfOwnWay;
import 'nf_card_badge.dart' show NfCardBadge, NfCardBadgeTone;

/// The key of the heading that opens its section's page, the control as a whole:
/// the part that tests find it by, tap it, and read its size.
const ValueKey<String> _opensKey = ValueKey<String>('nf.viewAll');

/// The key of the arrow behind such a heading.
const ValueKey<String> _arrowKey = ValueKey<String>('nf.arrow');

/// How far a text button's label lies from the end of the button: the 12 dp
/// of padding that `NfButton` gives a text button off a TV (Kit-Controls-1, 1C
/// Ruling 65). The header takes it off its end padding, so that the label itself
/// ends on the gutter, as the board draws "Clear all" (CARD-06).
const double _textButtonReach = 12;

/// The least share of the room that a header's title and its action share
/// that the title keeps, if it needs that much: 40 % (1C Ruling 81).
const double _titleLeast = 0.4;

/// The most of that room that the title keeps, however long it is: 60 % (1C
/// Ruling 81).
const double _titleMost = 0.6;

/// How far the ink and the focus ring of a heading that opens a page reach past
/// its words at the start: 12 dp, into the gutter, so that the words themselves
/// start on it as every heading's do.
const double _opensReach = 12;

/// How far they reach past its arrow's box at the end, whose glyph holds as much
/// room again.
const double _opensReachEnd = 6;

/// The gap between a heading and its arrow: 2 dp, to which the glyph adds the
/// room it holds.
const double _arrowGap = 2;

/// How large the arrow is, in ems of the title: 20 dp on a phone and 24 on a
/// tablet and a desktop.
const double _arrowEms = 1.2;

/// A line break in a title, with the white space round it. A heading of one line
/// draws it as a space: the lines after it would not be drawn, but would still
/// push the arrow away from the words, as a paragraph is as wide as its widest
/// line, drawn or not.
final RegExp _titleBreak = RegExp(r'\s*[\n\r\u2028\u2029]\s*');

/// The gap between a header's title and its badge, and before its note: 8 dp,
/// and on a TV the board's 12 px, 6 dp (plan 3I, SR1).
const double _tagGap = 8;

/// How many of its ems a title of one line keeps before a header's badge goes:
/// four (Ruling 3G-73), an em being the title's font size at the text scale.
/// That is 68 dp at 1× on a phone, and 60 on a TV. In large text it keeps its
/// whole line (plan 7C, R5). The note goes as soon as the title would be cut.
const double _titleFloorEms = 4;

/// The text scale that a title of one line is drawn at the least, where large
/// text leaves its row no room for the line: 140 %, where large text begins
/// (`NfTypography.isLarge`).
const double _leastScale = 1.4;

/// A thing that a person can do from a header or an empty state: a [label], what
/// happens when they choose it, and, for a button, a glyph.
///
/// It carries only what the kit's components need to draw the action as a
/// button (CARD-06, FB-EMPTY-STATE) or to name it ([NfSectionHeader.opens]), and
/// holds no string of its own: the label is a parameter because the kit holds no
/// strings.
@immutable
class NfAction {
  /// An action that says [label] and calls [onPressed] when it is chosen.
  const NfAction({
    required this.label,
    required this.onPressed,
    this.icon,
    this.stopId,
    this.order,
  });

  /// What the action says.
  final String label;

  /// Called when the action is chosen.
  final VoidCallback onPressed;

  /// A line icon ahead of the label on a button, or null for none. A heading that
  /// opens a page draws its own arrow and ignores it.
  final IconData? icon;

  /// The id of the `FocusStop` that the action's button or heading registers, or
  /// null to register none.
  ///
  /// Every D-pad target is a stop (1D Ruling 21), and the stop's id is the
  /// caller's, so that the screen can steer to it: a rail passes
  /// `'<rail id>.viewAll'` (1C Ruling 17).
  final String? stopId;

  /// The place of a heading's stop in the group round it (`FocusStop.order`), or
  /// null, the default, for the one it gets as it registers. A button ignores it.
  final int? order;
}

/// The title of a section or a rail, which may open the section's own page
/// (CARD-06, KC-VIEWALL), or have one action at its end.
///
/// ## Look
///
/// The [title] is the type ramp's `titleM`, 600, in text-1: 17 dp on a phone, 20
/// on a tablet and a desktop, and 15 on a TV (30 px). The title is a heading to
/// a screen reader. It wraps when it must, or, given [maxLines], is cut with an
/// ellipsis past its last line.
///
/// The header sits on the page gutter: it takes `NfSpacing.gutter` at each
/// side, as the rail it heads does (the cards of a rail start on the gutter).
/// The gap below it, down to the cards, is the rail's.
///
/// ## The row
///
/// A header fills its row, with or without an action, and the title is at the
/// start of it, wherever the row is: a `Column` that centres what it holds
/// leaves the title on the gutter, on a phone and on every TV rail, where the
/// header is a title alone (1C Ruling 78). The action is at the end of the row.
///
/// The title and the action share the room that the row has beside the 12 dp
/// between them. The action is as wide as its label, up to what the title
/// leaves it, and a label that is too long is cut with an ellipsis. The title
/// keeps its one line, but never more than 60 % of the room, and never less
/// than its longest word or 40 % of the room, whichever is more (1C Ruling 81):
/// so a long title wraps before a label is cut, since a wrapped title loses
/// nothing and a cut "Clear all" does, and a title that is short is not wrapped
/// by a label that fits beside it. Without [maxLines] the title wraps and is
/// never cut. Where the width has no bound, the header is as wide as its parts.
///
/// With [maxLines] the title takes that many lines at most, and past the last
/// it is cut with an ellipsis: a rail's title is one line (`NfRail` passes 1),
/// so that layout fixes a rail's height before its data (plan 3E, Ruling
/// 3E-10, a change to 1C Ruling 81 for rails alone). It shares the room by the
/// same rule, but its longest word sets no floor, since an ellipsis may cut a
/// word: a long title keeps 40 % of the room against a label that would take
/// the rest, and the label is cut no sooner than it would be beside a title
/// that wraps. A screen reader hears the title whole, cut or not.
///
/// ## Large text
///
/// From 140 % text on (`NfTypography.isLarge`) a title with [maxLines] isn't cut
/// for what stands beside it, as a phone's row holds little more than its two
/// words then (plan 7C, R5): the [tag] and the [note] go before it loses a
/// letter.
///
/// A title of one line that is still longer than its room, as "Trending TV Shows"
/// at 200 % on a phone 390 dp wide, is drawn smaller, as large as its room, but no
/// smaller than at 140 %; and beside a text button, whose label stays, as
/// "Continue watching" beside "Clear all". Only a title that is longer even so
/// ends in an ellipsis. The row's height stays as it is.
///
/// ## Tag and note
///
/// A header may carry a [tag] and a [note] after its title (Ruling 3G-12; plan
/// 3I, SR1): Search heads each section with its provider, its system and its
/// count, "Nimbus SKYSTREAM 8 results". The title comes first, so that the
/// names of a page's sections line up at its edge.
///
/// - The tag is an `NfCardBadge` of it, outlined and in capitals through
///   `nfCaps` (R3-63), 8 dp after the title, and 6 on a TV, the board's 12 px.
/// - The note is the type ramp's `label` in text-3, on one line, the same gap
///   after the badge, or after the title where there is none.
/// - The badge and the note are drawn whole or not at all, and the title has
///   the room they leave, cut with an ellipsis where it needs more (Ruling
///   3G-71).
/// - The note goes as soon as a title of one line would be cut for it. The
///   badge goes where the title keeps less than its floor beside it: its whole
///   width, or four of its ems if that is less (Ruling 3G-73), 68 dp at 1× on
///   a phone and 60 on a TV, and in large text its whole width. Before a title
///   that wraps loses its longest word, as it keeps it beside an action, the
///   note goes and then the badge. A part that goes is neither laid out nor
///   drawn, and its gap goes with it.
/// - The badge lies in the middle of the title's first line, and the note on
///   the title's first baseline, as text beside text does (Ruling 3G-72). The
///   badge's box and the note's line are no taller than the title's line at
///   every text scale from 0.5× to 2×, the scales `NfTextScaling` keeps to
///   (3G-10a N1), so a header whose title is one line, as a rail's is, is
///   as high with them as without, and `NfRail.heightOf` holds for a rail
///   that has them. A title that wraps has the less room beside them, and may
///   take another line.
/// - The three keep their order from the start of the row: right to left the
///   title is at the right, and the badge and then the note at its left.
///
/// The parts share the row with an action as the title alone does. A screen
/// reader hears them as one heading, the title, the tag and the note in that
/// order, "Nimbus, SkyStream, 8 results", whether the row draws them all or
/// not: the tag as it is written, since the badge's capitals are for the eye.
///
/// ## A page of its own
///
/// A section that has one is opened by its heading ([opens]): off a TV the whole
/// of it, the title, the tag and the note, is the button, with a small arrow right
/// behind it, "Trending movies ›". No other button says it.
///
/// - **The arrow** is text-2, and text-1 under a pointer. It grows with the text,
///   to 140 % at the most, and points the other way in right-to-left. The words
///   stand where they do without it, and give it its room where they are long.
/// - **The target** is 48 dp high where the header's place has the room, and as
///   wide as the heading, at least 48 dp. A press lays its ink on a pill round
///   the heading, `NfSizes.railHeading` high, which reaches 12 dp into the gutter,
///   and keyboard focus rings the pill. No layer comes with a pointer: the arrow
///   shows it.
/// - **A screen reader** hears one heading that is a button too, by what it says
///   and what it does, "Trending movies, View all" ([NfAction.label]), the tag
///   and the note between them.
/// - **On a TV** the heading is plain text: the row's end tile, `NfRail`'s, opens
///   the page (KC-VIEWALL).
/// - **To come** ([keepsArrow]): the words leave the arrow its room, so that
///   nothing moves as it comes. A rail's does with its cards (`NfRailFrame`).
///
/// ## The action
///
/// Any other [action] is a small text button at the end of the row (`NfButton`,
/// text, S), off a TV: the "Clear all" of Continue watching. Its label ends on the
/// gutter, and its own padding reaches into it. It is named by its label. On a TV
/// it is the row's end tile too.
///
/// The `stopId` of either becomes the heading's or the button's `FocusStop`.
///
/// The text is styled in full, with explicit colours, because text outside an
/// [NfInteractive] takes the app's fallback style where no `Material` sits above
/// it, as in an overlay (1C Ruling 62). An overlay gives its content the theme's
/// text style (1C-17).
class NfSectionHeader extends StatelessWidget {
  /// A header that says [title], with [tag] and then [note] after it, and
  /// [opens] the section's page or offers [action], if there is one.
  const NfSectionHeader({
    super.key,
    required this.title,
    this.tag,
    this.note,
    this.opens,
    this.keepsArrow = false,
    this.action,
    this.maxLines,
  }) : assert(maxLines == null || maxLines > 0),
       assert(
         opens == null || action == null,
         'a header opens a page or has an action, never both',
       ),
       assert(
         opens == null || maxLines == 1,
         'a heading that opens a page is one line high',
       ),
       // Not `isNotEmpty`, which a const constructor may not read.
       assert(tag != '', "a header's tag is null for none, never empty"),
       assert(note != '', "a header's note is null for none, never empty");

  /// What the header says. It is a parameter because the kit holds no strings.
  final String title;

  /// The source the section comes from, "SkyStream", drawn as an outlined
  /// badge in capitals after the title, or null, the default, for none (Ruling
  /// 3G-12). It is never empty: null says there is none (3G-10a review's
  /// Minor 3, which Ruling 3G-74 folded into a fix round; Ruling 3G-76(2)
  /// accepted its assert). It is a parameter because the kit holds no
  /// strings. See "Tag and note".
  final String? tag;

  /// A word on the section after its title, "8 results", in text-3, or null,
  /// the default, for none (Ruling 3G-12). It is never empty: null says there
  /// is none (3G-10a review's Minor 3, which Ruling 3G-74 folded into a fix
  /// round; Ruling 3G-76(2) accepted its assert). It is a parameter because
  /// the kit holds no strings. See "Tag and note".
  final String? note;

  /// The most lines the title takes, past which it is cut with an ellipsis,
  /// or null, the default, for as many as it needs: it wraps and is never cut
  /// (1C Ruling 81). A rail passes 1 (plan 3E, Ruling 3E-10). See "The row".
  final int? maxLines;

  /// What opens the section's own page, its label "View all", or null, the
  /// default, for a section without one, whose heading is no button. See "A page
  /// of its own".
  final NfAction? opens;

  /// Whether the words leave an arrow that is still to come its room.
  final bool keepsArrow;

  /// The action at the end of the row, or null for none. A TV shows none.
  final NfAction? action;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final gutter = tokens.spacing.gutter;
    final tv = tokens.device == DeviceClass.tv;
    final arrowed = !tv && (opens != null || keepsArrow);
    final title = maxLines == 1
        ? this.title.replaceAll(_titleBreak, ' ')
        : this.title;
    final tag = this.tag;
    final note = this.note;
    final scaler = MediaQuery.textScalerOf(context);
    // See "Large text".
    final keepsTitle = maxLines != null && tokens.typography.isLarge(scaler);
    final em = tokens.typography.titleM.fontSize!;
    final least = keepsTitle && maxLines == 1
        ? math.min(1.0, _leastScale * em / scaler.scale(em))
        : 1.0;
    final way = NfOwnWay.ofName(context, title);
    final said = NfLettersFeet(
      child: Text(
        title,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        // As wide as what is drawn, so that the arrow stands right behind a
        // "…" too. Beside an action the title has a box of its own width, in
        // which it lies at the start.
        textWidthBasis: maxLines == 1 && arrowed
            ? TextWidthBasis.longestLine
            : null,
        textDirection: way.textDirection,
        textAlign: way.textAlign,
        style: tokens.typography.titleM.copyWith(color: colors.text1),
        strutStyle: lineStrut(tokens.typography.titleM),
      ),
    );
    final text = least < 1 ? NfFitLine(least: least, child: said) : said;
    final parted = tag != null || note != null;
    final words = !parted
        ? text
        : _TitleRow(
            tagged: tag != null,
            noted: note != null,
            gap: tv ? tvPx(12) : _tagGap,
            // A title cut with an ellipsis may cut a word too.
            wordFloor: maxLines == null,
            line: scaledLineHeight(scaler, tokens.typography.titleM),
            em: keepsTitle ? double.infinity : scaler.scale(em),
            children: [
              text,
              if (tag != null)
                NfCardBadge(label: tag, tone: NfCardBadgeTone.outlined),
              if (note != null)
                NfLettersFeet(
                  child: Text(
                    note,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.label.copyWith(
                      color: colors.text3,
                    ),
                    strutStyle: lineStrut(tokens.typography.label),
                  ),
                ),
            ],
          );
    // A TV's header is plain text: the rail's end tile is the action there.
    final arrow = _arrowEms * math.min(scaler.scale(em), _leastScale * em);
    if (opens case final opens? when !tv) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: gutter - _opensReach,
          end: gutter - _opensReachEnd,
        ),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          heightFactor: 1,
          child: _OpeningHeading(
            opens,
            name: [title, ?tag, ?note, opens.label].join(', '),
            arrow: arrow,
            words: words,
          ),
        ),
      );
    }
    // A screen reader hears the whole title, as a paragraph names its node by
    // all its text however much of it is drawn. With a tag or a note it hears
    // one heading of the title, the tag and the note, in that order (Ruling
    // 3G-12), whether the row draws them or not (Ruling 3G-71), and what the
    // row draws is for the eye, the badge's capitals among it.
    final heading = Semantics(
      container: true,
      header: true,
      headingLevel: 2,
      label: parted ? [title, ?tag, ?note].join(', ') : null,
      child: parted ? ExcludeSemantics(child: words) : words,
    );
    final action = tv ? null : this.action;
    if (action == null) {
      return Padding(
        padding: EdgeInsetsDirectional.only(
          start: gutter,
          end: gutter + (arrowed ? _arrowGap + arrow : 0),
        ),
        // As wide as its row, and as high as the title: without the `Align` a
        // header that has a title alone would be as wide as the title, and a
        // `Column` would centre it.
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          heightFactor: 1,
          child: heading,
        ),
      );
    }
    final titleWidth = keepsTitle
        ? nfLabelWidthOf(context, title, tokens.typography.titleM, isName: true)
        : null;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: gutter,
        end: gutter - _textButtonReach,
      ),
      child: _HeaderRow(
        gap: tokens.spacing.s12,
        // What the button draws whatever its label: its padding.
        actionLeast: 2 * _textButtonReach,
        // A title cut with an ellipsis may cut a word too.
        wordFloor: maxLines == null,
        titleWidths: titleWidth == null
            ? null
            : (whole: titleWidth, smallest: titleWidth * least),
        children: [
          heading,
          NfButton(
            label: action.label,
            onPressed: action.onPressed,
            style: NfButtonStyle.text,
            size: NfButtonSize.s,
            icon: action.icon,
            stopId: action.stopId,
          ),
        ],
      ),
    );
  }
}

/// A heading that opens its section's page ([NfSectionHeader.opens]): its [words]
/// and a small arrow right behind them, one button and one heading [name]d by all
/// of it.
///
/// It is an [NfInteractive] of the artwork kind, as a card is, for what it shows:
/// a press's ink, and neither a layer nor a ring of its own. The arrow shows a
/// pointer, and the pill round the heading keyboard focus.
class _OpeningHeading extends StatelessWidget {
  const _OpeningHeading(
    this.opens, {
    required this.name,
    required this.arrow,
    required this.words,
  });

  final NfAction opens;

  /// What a screen reader hears.
  final String name;

  /// How large the arrow is.
  final double arrow;

  /// The title, with the tag and the note where the row has room for them.
  final Widget words;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final height = math.max(
      tokens.sizes.railHeading,
      scaledLineHeight(
        MediaQuery.textScalerOf(context),
        tokens.typography.titleM,
      ),
    );
    return MergeSemantics(
      child: Semantics(
        container: true,
        header: true,
        headingLevel: 2,
        child: NfInteractive(
          key: _opensKey,
          kind: NfInteractionKind.artwork,
          onTap: opens.onPressed,
          stopId: opens.stopId,
          order: opens.order,
          semanticLabel: name,
          shape: NfTouchTarget.shape(
            tokens,
            const StadiumBorder(),
            height,
            onDesktop: true,
          ),
          builder: (context, state) => NfTouchTarget.wrap(
            tokens,
            height: height,
            onDesktop: true,
            surface: NfFocusRing(
              visible: state.keyboardFocus,
              shape: const StadiumBorder(),
              placement: NfRingPlacement.outside,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: _opensReach,
                  end: _opensReachEnd,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: _arrowGap,
                  children: [
                    Flexible(child: ExcludeSemantics(child: words)),
                    Icon(
                      NfIcons.chevronForward,
                      key: _arrowKey,
                      size: arrow,
                      color: state.hovered
                          ? tokens.colors.text1
                          : tokens.colors.text2,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The row of a header that has an action: the title at the start of the row and
/// the action at the end of it, [gap] apart, and the row as wide as the room it is
/// given (1C Ruling 78).
///
/// The action is as wide as its label, and a label that is too long is cut. The
/// title has the rest of the room, all of it, so that it starts at the start of
/// the row and its `Text` is as wide as the room it can use. How much each of
/// them has of the room (the row less the [gap]) is the title's to keep: its one
/// line, but no more than 60 % of the room, and no less than its longest word
/// or 40 % of the room, whichever is more (1C Ruling 81); a title that is cut
/// with an ellipsis has no [wordFloor], and keeps no less than 40 %. A long
/// label never leaves the title a sliver, a short title is never wrapped by a
/// label that fits beside it, and a long title wraps, or is cut, before a label
/// is cut. The action has what the title does not keep.
///
/// A `Row` could not do it. Its `Expanded` title gives the action a slot of
/// unbounded width, and any slot that bounds the action gives the title a share
/// of the room that is fixed whatever it needs. So this lays out the action
/// first, at the width that the title leaves it, and then the title in what
/// remains. It answers the sizes that its parents ask of it, as a `Row` does,
/// and is as wide as its contents where its width has no bound.
///
/// With [titleWidths], in large text, the action, whose label can't go, has its
/// whole width where the title fits beside it at its smallest; else the two share
/// the room as in ordinary text.
///
/// It lays out exactly two children, the title and then the action, and the
/// title lies at the start: on the left in left-to-right, on the right in
/// right-to-left.
class _HeaderRow extends MultiChildRenderObjectWidget {
  const _HeaderRow({
    required this.gap,
    required this.actionLeast,
    required this.wordFloor,
    required this.titleWidths,
    required super.children,
  }) : assert(children.length == 2);

  /// The space between the title and the action.
  final double gap;

  /// The least the action is given, where the row has that much: what it
  /// draws whatever its label, so that in a row too narrow for the rule a cut
  /// label is all there is to give, and nothing overflows.
  final double actionLeast;

  /// Whether the title keeps its longest word at the least: a title that wraps
  /// does, and one cut with an ellipsis, which may cut a word, does not.
  final bool wordFloor;

  /// How wide the title is on its line, without a tag and a note, and at its
  /// smallest; null where the two share the room.
  final _TitleWidths? titleWidths;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHeaderRow(
    gap: gap,
    actionLeast: actionLeast,
    wordFloor: wordFloor,
    titleWidths: titleWidths,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(BuildContext context, _RenderHeaderRow renderObject) {
    renderObject
      ..gap = gap
      ..actionLeast = actionLeast
      ..wordFloor = wordFloor
      ..titleWidths = titleWidths
      ..textDirection = Directionality.of(context);
  }
}

/// A title's width on its line, whole and at the smallest it is drawn.
typedef _TitleWidths = ({double whole, double smallest});

class _HeaderRowParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderHeaderRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _HeaderRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _HeaderRowParentData> {
  _RenderHeaderRow({
    required this._gap,
    required this._actionLeast,
    required this._wordFloor,
    required this._titleWidths,
    required this._textDirection,
  });

  double _gap;
  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  double _actionLeast;
  set actionLeast(double value) {
    if (_actionLeast == value) return;
    _actionLeast = value;
    markNeedsLayout();
  }

  bool _wordFloor;
  set wordFloor(bool value) {
    if (_wordFloor == value) return;
    _wordFloor = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HeaderRowParentData) {
      child.parentData = _HeaderRowParentData();
    }
  }

  _TitleWidths? _titleWidths;
  set titleWidths(_TitleWidths? value) {
    if (_titleWidths == value) return;
    _titleWidths = value;
    markNeedsLayout();
  }

  RenderBox get _title => firstChild!;
  RenderBox get _action => childAfter(firstChild!)!;

  /// The most of [room] that the action may take: what the title does not keep
  /// of it. The title keeps its one line, at most [_titleMost] of the room and
  /// at least its longest word or [_titleLeast] of the room, whichever is more
  /// (1C Ruling 81), or with no [_wordFloor] at least [_titleLeast] of it. The
  /// action has at least [_actionLeast], where there is that much: a row under
  /// about 160 dp has no room for the rule.
  ///
  /// With [_titleWidths] it is all of the action where the title fits beside it at
  /// its smallest, or the share above.
  double _actionRoom(double room) {
    if (_titleWidths case final title?) {
      final whole = _action.getMaxIntrinsicWidth(double.infinity);
      if (title.whole + whole <= room) return room - title.whole;
      if (title.smallest + whole <= room) return whole;
    }
    final line = _title.getMaxIntrinsicWidth(double.infinity);
    final word = _wordFloor
        ? _title.getMinIntrinsicWidth(double.infinity)
        : 0.0;
    final keep = math.min(
      line,
      math.min(room * _titleMost, math.max(word, room * _titleLeast)),
    );
    return clampDouble(room - keep, math.min(_actionLeast, room), room);
  }

  /// How wide the action is in [room]: its label's width, or all it may take.
  double _actionWidth(double room) => math.min(
    _action.getMaxIntrinsicWidth(double.infinity),
    _actionRoom(room),
  );

  @override
  double computeMinIntrinsicWidth(double height) =>
      _title.getMinIntrinsicWidth(height) +
      _gap +
      _action.getMinIntrinsicWidth(height);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _title.getMaxIntrinsicWidth(height) +
      _gap +
      _action.getMaxIntrinsicWidth(height);

  double _intrinsicHeight(
    double width,
    double Function(RenderBox child, double width) heightOf,
  ) {
    if (!width.isFinite) {
      return math.max(
        heightOf(_title, double.infinity),
        heightOf(_action, double.infinity),
      );
    }
    final room = math.max(0.0, width - _gap);
    final action = _actionWidth(room);
    return math.max(heightOf(_title, room - action), heightOf(_action, action));
  }

  @override
  double computeMinIntrinsicHeight(double width) => _intrinsicHeight(
    width,
    (child, width) => child.getMinIntrinsicHeight(width),
  );

  @override
  double computeMaxIntrinsicHeight(double width) => _intrinsicHeight(
    width,
    (child, width) => child.getMaxIntrinsicHeight(width),
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _solve(constraints, ChildLayoutHelper.dryLayoutChild).size;

  @override
  void performLayout() {
    final solved = _solve(constraints, ChildLayoutHelper.layoutChild);
    size = solved.size;
    (_title.parentData! as _HeaderRowParentData).offset = solved.title;
    (_action.parentData! as _HeaderRowParentData).offset = solved.action;
  }

  /// Sizes the row and places its title and its action for [constraints],
  /// laying them out with [layoutChild] (or asking for the size they would
  /// have).
  ({Size size, Offset title, Offset action}) _solve(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints constraints) layoutChild,
  ) {
    final bounded = constraints.hasBoundedWidth;
    final room = bounded
        ? math.max(0.0, constraints.maxWidth - _gap)
        : double.infinity;
    final action = layoutChild(
      _action,
      BoxConstraints(
        maxWidth: bounded ? _actionRoom(room) : double.infinity,
        maxHeight: constraints.maxHeight,
      ),
    );
    // The title has all that the action leaves, so that it starts at the start
    // of the row and its `Text` is as wide as the room it can use.
    final title = layoutChild(
      _title,
      bounded
          ? BoxConstraints(
              minWidth: room - action.width,
              maxWidth: room - action.width,
              maxHeight: constraints.maxHeight,
            )
          : BoxConstraints(maxHeight: constraints.maxHeight),
    );
    // The title has all that the action leaves, so the parts are as wide as the
    // room and the gap together: as wide as the row, where it has a bound.
    final size = constraints.constrain(
      Size(
        title.width + _gap + action.width,
        math.max(title.height, action.height),
      ),
    );
    final rtl = _textDirection == TextDirection.rtl;
    return (
      size: size,
      title: Offset(
        rtl ? size.width - title.width : 0,
        (size.height - title.height) / 2,
      ),
      action: Offset(
        rtl ? 0 : size.width - action.width,
        (size.height - action.height) / 2,
      ),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

/// The title of a header that has a tag or a note (Ruling 3G-12): the title,
/// the tag's badge and the note, in that order from the start of the row,
/// [gap] apart.
///
/// The badge and the note are drawn whole or not at all, and the title has
/// the room they leave, cut where it needs more (Ruling 3G-71). Before them
/// the title keeps a floor: with a [wordFloor], a title that wraps, its
/// longest word, as it keeps it beside an action (1C Ruling 81), since a
/// wrapped title loses nothing until a word breaks; without, a title cut with
/// an ellipsis, its whole width or four [em]s, whichever is less (Ruling
/// 3G-73). Where the badge, the gaps, the floor and the note don't all fit,
/// the note goes, and where the badge, its gap and the floor still don't, the
/// badge goes too. One planner, `_plan`, says which parts show in a room, for
/// layout and for the row's intrinsic sizes alike. A part that goes is
/// neither laid out, painted nor hit, and its gap goes with it. Each part
/// that shows is as wide as it draws, so the badge lies right after the title,
/// whose `Text` is as wide as its words or the room it has, and the row is as
/// wide as its parts where the room is wider.
///
/// The badge lies in the middle of the title's first line, [line] high, or of
/// the title's box where the text engine set it shorter, and the note on the
/// title's first baseline (Ruling 3G-72). Neither is taller than that line,
/// so the row is as high as the title. The badge and the note are laid out as
/// high as they need: one that were taller would make the row taller, not be
/// squeezed into it, and a box that holds the header would show it.
///
/// A `Row` could not do it: it draws every part it holds, so it could not let
/// the note and the badge go for the room the title needs, and its parts
/// share one alignment, so it could not set the badge in the middle of the
/// title's first line and the note on its baseline.
///
/// It lays out the title, the badge, where [tagged], and the note, where
/// [noted], in that order from the start: from the left in left-to-right, from
/// the right in right-to-left.
class _TitleRow extends MultiChildRenderObjectWidget {
  const _TitleRow({
    required this.tagged,
    required this.noted,
    required this.gap,
    required this.wordFloor,
    required this.line,
    required this.em,
    required super.children,
  }) : assert(children.length == 1 + (tagged ? 1 : 0) + (noted ? 1 : 0));

  /// Whether the child after the title is the tag's badge.
  final bool tagged;

  /// Whether the last child is the note.
  final bool noted;

  /// The space before the badge and before the note.
  final double gap;

  /// Whether the title's floor is its longest word: a title that wraps keeps
  /// it, and one cut with an ellipsis, which may cut a word, keeps its whole
  /// width or four [em]s instead.
  final bool wordFloor;

  /// How high the title's first line is: its style's line at the text scale,
  /// in whole dp (`scaledLineHeight`).
  final double line;

  /// The title's em: its style's font size at the text scale. Four of them
  /// are a one-line title's floor (Ruling 3G-73). Without an end where the title
  /// keeps its whole line, in large text.
  final double em;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTitleRow(
    tagged: tagged,
    noted: noted,
    gap: gap,
    wordFloor: wordFloor,
    line: line,
    em: em,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(BuildContext context, _RenderTitleRow renderObject) {
    renderObject
      ..tagged = tagged
      ..noted = noted
      ..gap = gap
      ..wordFloor = wordFloor
      ..line = line
      ..em = em
      ..textDirection = Directionality.of(context);
  }
}

class _TitleRowParentData extends ContainerBoxParentData<RenderBox> {}

/// A part of a header's row beside its title: where its top lies from the
/// title's top, and how high it is.
typedef _Beside = ({double top, double height});

class _RenderTitleRow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _TitleRowParentData> {
  _RenderTitleRow({
    required this._tagged,
    required this._noted,
    required this._gap,
    required this._wordFloor,
    required this._line,
    required this._em,
    required this._textDirection,
  });

  bool _tagged;
  set tagged(bool value) {
    if (_tagged == value) return;
    _tagged = value;
    markNeedsLayout();
  }

  bool _noted;
  set noted(bool value) {
    if (_noted == value) return;
    _noted = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  bool _wordFloor;
  set wordFloor(bool value) {
    if (_wordFloor == value) return;
    _wordFloor = value;
    markNeedsLayout();
  }

  double _line;
  set line(double value) {
    if (_line == value) return;
    _line = value;
    markNeedsLayout();
  }

  double _em;
  set em(double value) {
    if (_em == value) return;
    _em = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  /// Whether the badge showed at the last layout, and so was laid out.
  bool _tagShows = false;

  /// Whether the note showed at the last layout, and so was laid out.
  bool _noteShows = false;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TitleRowParentData) {
      child.parentData = _TitleRowParentData();
    }
  }

  RenderBox get _title => firstChild!;
  RenderBox? get _tag => _tagged ? childAfter(firstChild!) : null;
  RenderBox? get _note => _noted ? lastChild : null;

  /// The parts the last layout laid out, from the start: the title, and the
  /// badge and the note where they showed. They alone are painted and hit,
  /// since a part that went keeps the place it had before, if any.
  List<RenderBox> get _shown => [
    _title,
    if (_tagShows) ?_tag,
    if (_noteShows) ?_note,
  ];

  /// A part's whole width, as it draws where it shows.
  static double _wholeWidth(RenderBox child) =>
      child.getMaxIntrinsicWidth(double.infinity);

  /// What the title keeps of the room before the badge has any (Rulings 3G-71
  /// and 3G-73): with a [_wordFloor] its longest word, and without, its whole
  /// width or four of its ems, whichever is less.
  double get _titleFloor => _wordFloor
      ? _title.getMinIntrinsicWidth(double.infinity)
      : math.min(_wholeWidth(_title), _titleFloorEms * _em);

  /// Which parts show in [room], and how wide each is by [widthOf]: the
  /// badge's and the note's widths where they show and null where they go,
  /// and the title's room, all that the parts that show and their gaps leave.
  /// Layout and the intrinsic sizes alike ask it, so the cut order of Ruling
  /// 3G-71 lives here alone.
  ///
  /// The note goes, whole, where the title's line, or with a [_wordFloor] its
  /// longest word, the badge, the note and the gaps don't all fit; then the
  /// badge, whole, where the title's floor ([_titleFloor]), its gap and it
  /// still don't. The title is cut in what is left.
  /// In a room with no bound every part shows.
  ({double title, double? tag, double? note}) _plan(
    double room,
    double Function(RenderBox child) widthOf,
  ) {
    final tag = _tag;
    final note = _note;
    // Each part's width is asked for, shown or not: a box whose parent has
    // asked for its sizes tells the parent when it changes, so a part that
    // went and then changed lays the row out again.
    final tagWidth = tag == null ? null : widthOf(tag);
    final noteWidth = note == null ? null : widthOf(note);
    final tagRoom = tagWidth == null ? 0.0 : _gap + tagWidth;
    final noteRoom = noteWidth == null ? 0.0 : _gap + noteWidth;
    final floor = _titleFloor;
    final uncut = _wordFloor ? floor : _wholeWidth(_title);
    final noteShows = noteWidth != null && tagRoom + uncut + noteRoom <= room;
    final tagShows = tagWidth != null && (noteShows || tagRoom + floor <= room);
    return (
      title: room - (tagShows ? tagRoom : 0) - (noteShows ? noteRoom : 0),
      tag: tagShows ? tagWidth : null,
      note: noteShows ? noteWidth : null,
    );
  }

  /// Where a part [height] high lies below the top of a title [title] high:
  /// in the middle of the title's first line, [_line], or of its box where
  /// the text engine set the title shorter.
  double _middle(double title, double height) =>
      (math.min(_line, title) - height) / 2;

  /// Where the parts' top lies from the title's top, none or above it, and
  /// how high the parts are together, for a title [title] high and the
  /// [parts] that show beside it.
  ({double top, double height}) _extent(double title, Iterable<_Beside> parts) {
    var top = 0.0;
    var bottom = title;
    for (final part in parts) {
      top = math.min(top, part.top);
      bottom = math.max(bottom, part.top + part.height);
    }
    return (top: top, height: bottom - top);
  }

  /// The sum of the parts' widths by [widthOf], and their gaps, in a room
  /// with no bound, where every part shows ([_plan]).
  double _across(double Function(RenderBox child) widthOf) {
    final plan = _plan(double.infinity, widthOf);
    final tag = plan.tag;
    final note = plan.note;
    return widthOf(_title) +
        (tag == null ? 0.0 : _gap + tag) +
        (note == null ? 0.0 : _gap + note);
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _across((child) => child.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _across((child) => child.getMaxIntrinsicWidth(height));

  /// How high the row is in [width], each part's height by [heightOf] at the
  /// width the row gives it: the parts that show in [width] ([_plan]) as wide
  /// as they draw, and the title in the room they leave, placed as layout
  /// places them.
  double _intrinsicHeight(
    double width,
    double Function(RenderBox child, double width) heightOf,
  ) {
    final plan = _plan(width, _wholeWidth);
    final titleWidth = math.max(0.0, plan.title);
    final title = heightOf(_title, titleWidth);
    final tag = plan.tag == null ? null : _tag;
    final note = plan.note == null ? null : _note;
    final beside = <_Beside>[];
    if (tag != null) {
      final height = heightOf(tag, width);
      beside.add((top: _middle(title, height), height: height));
    }
    if (note != null) {
      final height = heightOf(note, width);
      final titleBaseline =
          _title.getDryBaseline(
            BoxConstraints(maxWidth: titleWidth),
            TextBaseline.alphabetic,
          ) ??
          title;
      final noteBaseline =
          note.getDryBaseline(
            BoxConstraints(maxWidth: width),
            TextBaseline.alphabetic,
          ) ??
          height;
      beside.add((top: titleBaseline - noteBaseline, height: height));
    }
    return _extent(title, beside).height;
  }

  @override
  double computeMinIntrinsicHeight(double width) => _intrinsicHeight(
    width,
    (child, width) => child.getMinIntrinsicHeight(width),
  );

  @override
  double computeMaxIntrinsicHeight(double width) => _intrinsicHeight(
    width,
    (child, width) => child.getMaxIntrinsicHeight(width),
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) => _solve(
    constraints,
    ChildLayoutHelper.dryLayoutChild,
    ChildLayoutHelper.getDryBaseline,
  ).size;

  @override
  void performLayout() {
    final solved = _solve(
      constraints,
      ChildLayoutHelper.layoutChild,
      ChildLayoutHelper.getBaseline,
    );
    size = solved.size;
    _tagShows = solved.tag != null;
    _noteShows = solved.note != null;
    (_title.parentData! as _TitleRowParentData).offset = solved.title;
    if ((_tag, solved.tag) case (final tag?, final at?)) {
      (tag.parentData! as _TitleRowParentData).offset = at;
    }
    if ((_note, solved.note) case (final note?, final at?)) {
      (note.parentData! as _TitleRowParentData).offset = at;
    }
  }

  /// Sizes the row and places its parts for [constraints], laying them out
  /// with [layoutChild] (or asking for the size they would have), and reading
  /// the title's and the note's first baselines with [baselineOf]: the parts
  /// that show in the room ([_plan]), each as wide as it draws, and the title
  /// in the room they leave. A part that goes has no place, and is not laid
  /// out.
  ({Size size, Offset title, Offset? tag, Offset? note}) _solve(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints constraints) layoutChild,
    double? Function(
      RenderBox child,
      BoxConstraints constraints,
      TextBaseline baseline,
    )
    baselineOf,
  ) {
    final room = constraints.maxWidth;
    final plan = _plan(room, _wholeWidth);
    final tag = plan.tag == null ? null : _tag;
    final note = plan.note == null ? null : _note;
    // The title is laid out as a header's title alone is, in the room the
    // parts leave it.
    final titleConstraints = BoxConstraints(
      maxWidth: math.max(0.0, plan.title),
      maxHeight: constraints.maxHeight,
    );
    final titleSize = layoutChild(_title, titleConstraints);
    // The badge and the note as wide as they draw, which the plan made room
    // for, and as high as they need.
    final besides = BoxConstraints(maxWidth: room);
    final tagSize = tag == null ? null : layoutChild(tag, besides);
    final noteSize = note == null ? null : layoutChild(note, besides);
    // Each one's top from the title's: the badge in the middle of the title's
    // first line, and the note on its first baseline.
    final tagTop = tagSize == null
        ? 0.0
        : _middle(titleSize.height, tagSize.height);
    final noteTop = switch ((note, noteSize)) {
      (final note?, final size?) =>
        (baselineOf(_title, titleConstraints, TextBaseline.alphabetic) ??
                titleSize.height) -
            (baselineOf(note, besides, TextBaseline.alphabetic) ?? size.height),
      _ => 0.0,
    };
    final extent = _extent(titleSize.height, [
      if (tagSize != null) (top: tagTop, height: tagSize.height),
      if (noteSize != null) (top: noteTop, height: noteSize.height),
    ]);
    final size = constraints.constrain(
      Size(
        titleSize.width +
            (tagSize == null ? 0.0 : _gap + tagSize.width) +
            (noteSize == null ? 0.0 : _gap + noteSize.width),
        extent.height,
      ),
    );
    // The parts in the middle of a row that is taller than they are, and the
    // title's top below theirs where a part reaches above it.
    final titleTop = (size.height - extent.height) / 2 - extent.top;
    final rtl = _textDirection == TextDirection.rtl;
    // How far from the start the next part begins.
    var start = 0.0;
    Offset place(Size part, double top) {
      final at = Offset(rtl ? size.width - start - part.width : start, top);
      start += part.width + _gap;
      return at;
    }

    final titleAt = place(titleSize, titleTop);
    final tagAt = tagSize == null ? null : place(tagSize, titleTop + tagTop);
    final noteAt = noteSize == null
        ? null
        : place(noteSize, titleTop + noteTop);
    return (size: size, title: titleAt, tag: tagAt, note: noteAt);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in _shown.reversed) {
      final hit = result.addWithPaintOffset(
        offset: (child.parentData! as _TitleRowParentData).offset,
        position: position,
        hitTest: (result, transformed) =>
            child.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in _shown) {
      context.paintChild(
        child,
        (child.parentData! as _TitleRowParentData).offset + offset,
      );
    }
  }
}
