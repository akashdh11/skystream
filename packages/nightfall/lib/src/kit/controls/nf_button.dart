import 'dart:math' as math;
import 'dart:ui' show Color, Offset;

import 'package:flutter/foundation.dart' show VoidCallback, immutable;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxDecoration,
        EdgeInsets,
        EdgeInsetsDirectional,
        RoundedRectangleBorder,
        StadiumBorder,
        TextAlign,
        TextOverflow,
        TextStyle;
import 'package:flutter/widgets.dart'
    show
        Alignment,
        BoxConstraints,
        BuildContext,
        Center,
        ConstrainedBox,
        CustomPaint,
        DecoratedBox,
        ExcludeSemantics,
        Flexible,
        FocusNode,
        FontWeight,
        Icon,
        IconData,
        IconTheme,
        MainAxisAlignment,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        SizedBox,
        Stack,
        StatelessWidget,
        Text,
        ValueKey,
        Visibility,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_states.dart' show NfStates;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../feedback/nf_download_ring.dart' show NfDownloadRing, NfRing;
import '../feedback/nf_ring_painter.dart' show NfRingPainter;
import '../feedback/nf_spinner.dart' show NfSpinner, NfSpinnerSize;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import 'nf_art_ground.dart' show NfArtGround;
import 'nf_count_badge.dart' show NfCountBadge;
import 'nf_middle.dart' show NfMiddle;

/// The key of the box that paints a button's fill: the part that the kit's test
/// probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The key of the padding round a button's content, which the tests read.
const ValueKey<String> _paddingKey = ValueKey<String>('nf.padding');

/// The key of the ring in a button with a progress, which the tests read.
const ValueKey<String> _progressKey = ValueKey<String>('nf.button.progress');

/// How much less padding the side of a button that has the icon takes
/// (KC-BUTTONS, Anatomy): 4 dp, and 3 dp on a TV (the board's 6 px).
const double _iconSideLess = 4;

/// The padding at each end of a text button off a TV (Kit-Controls-1): 12 dp,
/// whatever its size (1C Ruling 65).
const double _textReach = 12;

/// What a button looks like (KC-BUTTONS, Kinds).
enum NfButtonStyle {
  /// The screen's one primary action: a `#F5F5F5` pill with black text (Play,
  /// Resume, Install, Save). The accent never fills a button. On a TV it rests
  /// tonal, because white means focus there.
  filled,

  /// Every secondary action: a `#232323` pill with `#F5F5F5` text. It is the
  /// default.
  tonal,

  /// No fill, `#F5F5F5` text: dialogs and toolbars. A TV has no text buttons,
  /// so there one rests tonal.
  text,
}

/// How tall a button or an icon button is (KC-BUTTONS, KC-ICONBUTTONS).
///
/// The heights are those of `NfSizes.buttonL`, `buttonM` and `buttonS`: 48, 40
/// and 32 on a phone; 52, 40 and 32 on a tablet and a desktop; and 36, 30 and
/// 24 dp on a TV. They are the height of what is drawn: on a phone and a
/// tablet an S or M button sits in a 48 dp tap target (`NfButton`, 1C Ruling
/// 66).
enum NfButtonSize {
  /// Small: an inline action of a row, such as Retry or Update.
  s,

  /// Medium: dialogs, toolbars, sheets and the actions of Settings. It is the
  /// default.
  m,

  /// Large: the primary row of the hero and of Details, and an empty state's
  /// call to action.
  l,
}

/// How far what a button goes on with has come: a ring round its icon, and how much is
/// left after its label, "Resume S1 E3  36 min left" ([NfButton], "Progress").
@immutable
final class NfButtonProgress {
  /// A ring that is full to [value], and [left] after the label, if there is room.
  const NfButtonProgress({required this.value, this.left});

  /// How far it is, between 0 and 1.
  final double value;

  /// How much is left, in words, or null for the ring alone. The kit holds no strings.
  final String? left;

  static TextStyle _styleOf(NfTokens tokens) =>
      tokens.typography.label.copyWith(fontWeight: FontWeight.w500);

  @override
  bool operator ==(Object other) =>
      other is NfButtonProgress && other.value == value && other.left == left;

  @override
  int get hashCode => Object.hash(value, left);
}

/// What a button with a [NfButtonProgress] measures: the drawing of 29 December 2026.
final class _RingSizes {
  const _RingSizes._({
    required this.ring,
    required this.stroke,
    required this.gap,
    required this.end,
  });

  /// On a TV when [tv]. A phone has the least room.
  factory _RingSizes.of(NfTokens tokens, {required bool tv}) => tv
      ? _RingSizes._(
          ring: tvPx(48),
          stroke: tvPx(4),
          gap: tvPx(16),
          end: tvPx(36),
        )
      : tokens.device == DeviceClass.phone
      ? const _RingSizes._(ring: 28, stroke: 2.5, gap: 8, end: 13)
      : const _RingSizes._(ring: 30, stroke: 2.5, gap: 10, end: 20);

  final double ring;
  final double stroke;

  /// Between the ring and the label, and between that and the words.
  final double gap;

  /// The least room after all of it.
  final double end;

  /// The icon's size in the ring.
  double get icon => ring * 4 / 7;

  /// The least room at the ring's side in a button of [height]: as large as over and
  /// under it: the ring and the button's round end have one middle.
  double startIn(double height) => (height - ring) / 2;

  /// How wide a button of [height] is with a label of [label] and [progress].
  double widthWith(
    BuildContext context,
    NfButtonProgress progress, {
    required double label,
    required double height,
  }) =>
      startIn(height) +
      ring +
      gap +
      label +
      switch (progress.left) {
        final left? =>
          gap +
              nfLabelWidthOf(
                context,
                left,
                NfButtonProgress._styleOf(context.nf),
              ),
        null => 0,
      } +
      end;

  /// How much of the ring is drawn full at [value]: what has begun is a dot at the
  /// least, and only what is done closes it.
  double shareOf(double value) => value >= 1
      ? 1
      : value.clamp(.01, 1 - 2 * stroke / (math.pi * (ring - stroke)));
}

/// The button of Nightfall (KC-BUTTONS; IX-08, IX-09, IX-12, IX-13).
///
/// A pill, as high as its [size] says, with a label of one line and, when
/// there is an [icon], that icon ahead of it. The label is the 600-weight
/// `buttonL`, `buttonM` or `buttonS` of the type ramp, and is never in capitals.
/// Its radius is half its height. On a phone and a tablet an S or M button lies
/// in a 48 dp tap target (see "Tap target").
///
/// ## Look
///
/// The button draws its rest fill and nothing else. [NfInteractive] paints the
/// hover, focus and pressed layers and the ripple above it, in the colour of
/// the content, so a layer shows over the fill (1C Ruling 58): a filled button
/// is white, so its layer is black (`NfColors.onWhite1`).
///
/// - [NfButtonStyle.filled]: `#F5F5F5` with black content.
/// - [NfButtonStyle.tonal]: `#232323` with `#F5F5F5` content.
/// - [NfButtonStyle.text]: no fill, `#F5F5F5` content.
/// - [danger]: the content turns `#FF8A8A`, and a tonal button's fill turns red
///   at 14 % (`NfColors.dangerTonal`). A filled button keeps its white fill and
///   its content turns `#B3261E`, as a destructive label does on white, never a
///   red fill.
/// - Disabled ([onPressed] null): the fill is white at 12 % (none for a text
///   button off a TV) and the content white at 38 %. The D-pad and Tab skip it.
///
/// ## On a TV
///
/// White means focus there, so every button rests tonal, a text button
/// included, and a [danger] one rests red at 14 %. A disabled one is white at
/// 12 % whatever its style. A focused one fills white
/// with black content, `#B3261E` for [danger], and grows ×1.1 with no ring. OK
/// held settles it to ×1.0 and `#DDDDDD` (IX-09, IX-12). It grows 5 % of its
/// width at each side, but no more than the 8 dp of `NfSizes.tvControlReach`, so one
/// over 160 dp wide grows by less than ×1.1 and any clears a neighbour the 12 dp of
/// `NfSpacing.tvControlGap` away (IX-13).
///
/// ## Busy
///
/// While [busy] an extra-small `NfSpinner`, in the colour of the label, takes
/// the icon's place, so the button keeps its width. It takes no tap but keeps
/// focus, so a remote's focus does not move when work starts. The caller says
/// what is going on in [label].
///
/// A button with no icon has no place to put the spinner, and one beside the
/// label would widen the button. So there the spinner stands in the middle,
/// where the label was, and the label stays in the layout, hidden, to hold the
/// width and the name a screen reader reads.
///
/// A spinner asks for a frame for as long as it turns. A page that draws none
/// at rest passes [spins] false: the busy button then holds still, its label
/// and its icon dimmed as a disabled one's (38 %), at the width it had, and
/// the page says what goes on beside it. It takes no tap and keeps focus as
/// any busy button does.
///
/// ## Count
///
/// A [count] says how many of something the button stands for: Explore's
/// Filters counts the filters in force (Ruling 3F-15; SRCH-20).
///
/// - Off a TV it is an `NfCountBadge`, `NfSizes.chipGap` after the label, the
///   accent under black digits. On a filled button's white the accent would
///   vanish, so the badge is drawn for white there, black under text-1, as on
///   a focused TV face (1C Ruling 100). The label gives way first: the badge
///   is never cut. A disabled button draws its badge as at rest, at full
///   strength beside the dimmed label.
/// - On a TV the label reads on, " · " and the count, one line in the
///   label's own style and colour: "Filters · 3". No badge is drawn, and a
///   disabled button's count dims with its label.
///
/// The kit composes no words, so the screen says what the count counts in
/// [semanticLabel], "Filters, 3 active", and the label and the count are then
/// for the eye alone. Without one, the label and the count name the button,
/// the count heard after the label, as a tab's is. A count of 0 is drawn: a
/// screen that shows no count at 0 passes null.
///
/// ## Progress
///
/// A [progress] says how far what the button goes on with has come (the owner, 29
/// December 2026): a ring round the [icon], as thick as a line, and after the label how
/// much is left in `label` at 500, where there is room for it. Both are in the content's
/// colour, the words a little quieter on white, so they turn with a TV's focus. The ring
/// fills clockwise from twelve o'clock, also where people read right to left. What has
/// begun shows at least as a dot, and only what was seen to its end closes the ring.
///
/// Ring, label and words stand together, evenly apart, and in the middle of a button that
/// is wider than they are. In one that is as wide as they are the ring keeps to the round
/// end, as far from its side as from over and under it.
///
/// [widthOf] says how wide the button is with a [progress], and who builds the button
/// gives it words that fit. It draws no layer of its own and never moves. A screen
/// reader gets it in [semanticLabel].
///
/// ## Layout
///
/// The padding at each end of the label is that of Kit-Controls-1 (1C Ruling
/// 65). L is half its height: 24 dp, 26 on a tablet and a desktop, and 18 on a
/// TV. M is 18 (TV 14) and S is 14 (TV 11). The side of the icon takes 4 dp
/// less (TV 3). A text button takes 12 dp off a TV, where it is drawn tonal and
/// takes the padding of its size.
///
/// The label is one line in a [Flexible] with an ellipsis, so a long label is
/// cut and never overflows (1C Ruling 25). In large text it is drawn smaller
/// first, down to its size at 100 % ([NfFitLine.label]; plan 7C, R5). A button
/// given a tight width, as in a column that stretches, fills it and keeps its
/// content in the middle.
///
/// An L with more [labelLines] breaks a label that its width has no room for
/// instead, and is as many lines higher, its corners as round as before: an empty
/// state's, whose buttons have the page's width at the most (plan 7C, Task 3).
/// With a label that fits it is the button it would be without.
///
/// [widthOf] gives the width before the button is laid out, for a page that
/// works out how high its parts are from the room the button leaves.
///
/// ## Tap target
///
/// On a phone and a tablet an S or M button keeps a 48 dp tap target (1C
/// Rulings 66 and 73): [NfTouchTarget] inside the [NfInteractive] gives it a
/// layout height of 48, with the 40 or 32 dp surface in the middle of it. The ink
/// well fills the whole box, so the 48 dp is a real tap target and the
/// semantics node is 48 dp high, which the platform guidelines measure; the
/// state layer, the ripple and the focus ring follow the surface
/// (`NfSurfaceBorder`). A desktop keeps 40 and 32, because its pointer needs no
/// help, and a TV has no tap target. L is 48 dp or more already. The target is
/// never a hit-test expansion alone: it would fail the guidelines, which read
/// the semantics node, and a parent that is tight would lose the taps.
///
/// A label of two letters, such as "OK", makes a surface under 48 dp wide, so
/// the surface is at least 48 dp wide, and as wide as its box.
///
/// The button keeps its own height wherever it is put: a host under 48 dp gives
/// it a box as tall as the host allows, and never squashes the surface. An S in
/// a row of 32 dp keeps its 32 dp pill and has a 32 dp target. A host that wants
/// the 48 dp target gives it 48 dp of height on a phone and a tablet.
///
/// A button is one button to a screen reader, named by its label and its
/// [count], or by [semanticLabel] when it has one.
class NfButton extends StatelessWidget {
  /// A button that says [label] and calls [onPressed] when it is pressed.
  const NfButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = NfButtonStyle.tonal,
    this.size = NfButtonSize.m,
    this.icon,
    this.ring,
    this.danger = false,
    this.busy = false,
    this.spins = true,
    this.focusNode,
    this.autofocus = false,
    this.focusableWhenOff = false,
    this.stopId,
    this.order,
    this.semanticLabel,
    this.toggled,
    this.count,
    this.progress,
    this.onOptions,
    this.onWhite = false,
    this.labelLines = 1,
  }) : assert(count == null || count >= 0, 'a count is never negative'),
       assert(
         progress == null || semanticLabel != null,
         'a screen reader hears how far it is with the name',
       ),
       assert(progress == null || count == null, 'one thing after the label'),
       assert(
         progress == null ||
             icon != null && ring == null && size == NfButtonSize.l,
         'a large button has the room for a ring round its icon',
       ),
       assert(labelLines > 0, 'a label has a line'),
       assert(
         labelLines == 1 || size == NfButtonSize.l,
         'only an L, which is a tap target by itself, grows with its label',
       ),
       assert(ring == null || icon != null, 'a ring goes round an icon');

  /// What the button says. It is a parameter because the kit holds no strings.
  final String label;

  /// Called when the button is tapped, clicked or activated by a key. Null
  /// disables the button.
  final VoidCallback? onPressed;

  /// What the button looks like.
  final NfButtonStyle style;

  /// How tall the button is.
  final NfButtonSize size;

  /// A line icon ahead of the label, or null for none.
  final IconData? icon;

  /// What is drawn round [icon], which is then an [NfDownloadRing]'s of the
  /// icon's size, or null for nothing.
  final NfRing? ring;

  /// Whether the button is destructive (IX-12).
  final bool danger;

  /// Whether the button is waiting for work to end: a spinner shows and a tap
  /// does nothing.
  final bool busy;

  /// Whether a [busy] button turns a spinner. False holds it still, its label
  /// dimmed, for a page that draws no frame at rest (see "Busy").
  final bool spins;

  /// The focus node of the button, or null for one of its own.
  final FocusNode? focusNode;

  /// Whether the button takes focus when it first builds.
  final bool autofocus;

  /// Whether the button keeps the focus when it is disabled, and takes it: for
  /// one that a press turns off. The focus would go to the button beside it, and
  /// the second of two quick presses with it.
  final bool focusableWhenOff;

  /// The id of the button's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a row that builds its buttons lazily:
  /// its index, so a button built again after the row scrolls back keeps its
  /// place among the stops (1C Ruling 152).
  final int? order;

  /// What a screen reader calls the button, in place of its [label], or null
  /// for the label: a "Resume" that says what it resumes, from the screen's own
  /// strings. The drawn label is then for the eye alone, so the name is read
  /// once (1C Ruling 152).
  final String? semanticLabel;

  /// Whether what the button switches is on, which a screen reader says after
  /// its name, or null, the default, for a button that switches nothing: the
  /// hero's Bookmark.
  final bool? toggled;

  /// What the button counts, 0 or more, or null for no count: Explore's
  /// active filters. Off a TV it is an `NfCountBadge` after the label, and on
  /// a TV the label reads on, " · " and the count (see "Count"). The screen
  /// says what it counts in [semanticLabel].
  final int? count;

  /// How far what the button goes on with has come, or null for none ("Progress").
  final NfButtonProgress? progress;

  /// Called when options are asked for on the button, as
  /// `NfInteractive.onOptions` is, busy or not: for one that stands in a row
  /// with options, which are the same there. Null, the default, for none.
  /// Whether it is null stays the same for the button's life.
  final void Function(Offset? at)? onOptions;

  /// Whether the button lies on the white fill of a focused TV row, where it
  /// rests black at 8 % with black content: the TV's dark pill would be the
  /// strongest thing there.
  final bool onWhite;

  /// How many lines the [label] may take: one, the default, or for an L more
  /// ("Layout").
  final int labelLines;

  /// How high a button of [size] is, how big its icon is and how its label is
  /// set.
  static (double height, double glyph, TextStyle label) _measures(
    NfTokens tokens,
    NfButtonSize size,
  ) {
    final sizes = tokens.sizes, type = tokens.typography;
    return switch (size) {
      NfButtonSize.s => (sizes.buttonS, sizes.buttonIconS, type.buttonS),
      NfButtonSize.m => (sizes.buttonM, sizes.buttonIconM, type.buttonM),
      NfButtonSize.l => (sizes.buttonL, sizes.buttonIconL, type.buttonL),
    };
  }

  /// The padding at each end of the label, from Kit-Controls-1 (1C Ruling 65),
  /// on a TV when [tv].
  static double _reach(
    NfButtonStyle style,
    NfButtonSize size,
    double height, {
    required bool tv,
  }) {
    // A TV draws a text button tonal, so there it takes its size's.
    if (style == NfButtonStyle.text && !tv) return _textReach;
    return switch (size) {
      NfButtonSize.l => height / 2,
      NfButtonSize.m => tv ? tvPx(28) : 18,
      NfButtonSize.s => tv ? tvPx(22) : 14,
    };
  }

  /// How wide a button that says [label] lies in [context], given the room,
  /// with an [icon] ahead of it or none, and its [count] after it, off a TV, or its
  /// [progress]: the width it lays out to. A bar or a row that shows its labels only
  /// where they fit reads it before it builds them.
  ///
  /// The label is measured as the button's `Text` sets it, so this makes
  /// [context] depend on the text scale, bold text and the spacing overrides,
  /// on the theme and on whether the device is a TV.
  static double widthOf(
    BuildContext context,
    String label, {
    NfButtonStyle style = NfButtonStyle.tonal,
    NfButtonSize size = NfButtonSize.m,
    bool icon = false,
    int? count,
    NfButtonProgress? progress,
  }) {
    assert(
      count == null || !InputModality.televisionOf(context),
      'on a TV the count is a part of the label',
    );
    final tokens = context.nf;
    // The sign of a TV that the face reads, its interaction state's.
    final tv = InputModality.televisionOf(context);
    final (height, glyph, labelStyle) = _measures(tokens, size);
    final words = nfLabelWidthOf(context, label, labelStyle);
    if (progress != null) {
      return _RingSizes.of(
        tokens,
        tv: tv,
      ).widthWith(context, progress, label: words, height: height);
    }
    final reach = _reach(style, size, height, tv: tv);
    final text =
        words +
        (count == null
            ? 0
            : tokens.sizes.chipGap + NfCountBadge.widthOf(context, count));
    // Added up as the face lays itself out: the padding's two ends, then its
    // row. An `Icon` grows with the text scale where the icon theme says so.
    final width = icon
        ? (reach - (tv ? tvPx(6) : _iconSideLess) + reach) +
              ((IconTheme.of(context).applyTextScaling ?? false
                      ? MediaQuery.textScalerOf(context).scale(glyph)
                      : glyph) +
                  (tv ? tvPx(12) : tokens.spacing.s8) +
                  text)
        : 2 * reach + text;
    return NfTouchTarget.applies(tokens, height)
        ? math.max(width, tokens.sizes.touchTarget)
        : width;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    return NfInteractive(
      kind: NfInteractionKind.control,
      // A busy button takes no tap but stays enabled: a disabled one would lose
      // focus, and a TV's focus must stay where the work began.
      onTap: busy ? null : onPressed,
      onOptions: onOptions,
      enabled: onPressed != null || focusableWhenOff,
      off: onPressed == null && focusableWhenOff,
      focusNode: focusNode,
      autofocus: autofocus,
      stopId: stopId,
      order: order,
      semanticLabel: semanticLabel,
      toggled: toggled,
      danger: danger,
      tvReach: tokens.sizes.tvControlReach,
      // A filled button is white, so its layer is black (1C Ruling 58).
      layerColor: style == NfButtonStyle.filled ? colors.onWhite1 : null,
      // The ink and the ring follow the surface inside the tap target.
      shape: NfTouchTarget.shape(
        tokens,
        labelLines == 1
            ? const StadiumBorder()
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  _measures(tokens, size).$1 / 2,
                ),
              ),
        _measures(tokens, size).$1,
      ),
      builder: _face,
    );
  }

  /// The fill and the content colour in [state], and whether the fill is white
  /// (so that the spinner takes its colours for white).
  ({Color? fill, Color content, bool onWhite}) _look(
    BuildContext context,
    NfColors c,
    NfStates s,
    NfInteractionState state,
  ) {
    final off = onPressed == null;
    if (onWhite && !state.tvFocus && (state.disabled || off)) {
      // On the white of a TV's focused row, white would be nothing at all.
      return (fill: c.veilOnWhite, content: c.onWhite3, onWhite: true);
    }
    if (state.disabled || off && !state.tvFocus) {
      return (
        // A TV draws a text button tonal, and a disabled one at 12 % like every
        // other TV button (Kit-Controls-1).
        fill: style == NfButtonStyle.text && !state.television
            ? null
            : c.text1.withValues(alpha: s.disabledContainer),
        content: c.text1.withValues(alpha: s.disabledContent),
        onWhite: false,
      );
    }
    if (state.tvFocus) {
      return (
        fill: state.tvFill(c),
        content: off ? c.onWhite3 : state.tvContent(c, danger: danger),
        onWhite: true,
      );
    }
    if (onWhite) {
      return (
        fill: c.veilOnWhite,
        content: danger ? c.dangerOnWhite : c.onWhite1,
        onWhite: true,
      );
    }
    if (state.television) {
      return (
        fill: danger ? c.dangerTonal : NfArtGround.greyIn(context, c.surface4),
        content: danger ? c.dangerText : c.text1,
        onWhite: false,
      );
    }
    return switch (style) {
      NfButtonStyle.filled => (
        fill: c.text1,
        content: danger ? c.dangerOnWhite : c.onWhite1,
        onWhite: true,
      ),
      NfButtonStyle.tonal => (
        fill: danger ? c.dangerTonal : NfArtGround.greyIn(context, c.surface4),
        content: danger ? c.dangerText : c.text1,
        onWhite: false,
      ),
      NfButtonStyle.text => (
        fill: null,
        content: danger ? c.dangerText : c.text1,
        onWhite: false,
      ),
    };
  }

  /// The [icon] in the ring that says how far [progress] is, in [ink].
  Widget _inRing(
    NfTokens tokens,
    NfButtonProgress progress,
    _RingSizes sizes,
    Color ink,
  ) => SizedBox.square(
    key: _progressKey,
    dimension: sizes.ring,
    child: CustomPaint(
      painter: NfRingPainter(
        progress: sizes.shareOf(progress.value),
        stroke: sizes.stroke,
        track: ink.withValues(alpha: ink.a * tokens.colors.barTrack.a),
        arc: ink,
      ),
      child: Center(
        child: Icon(
          icon,
          size: sizes.icon,
          color: ink,
          applyTextScaling: false,
        ),
      ),
    ),
  );

  /// The words after the label that say how much is [left], in [ink]. Their line is the
  /// label's, whose text is in [labelStyle], though they are smaller: one of their own
  /// would set them up to 1.5 dp higher than the label.
  static Widget _leftIn(
    NfTokens tokens,
    String left,
    Color ink,
    TextStyle labelStyle,
  ) => ExcludeSemantics(
    child: Text(
      left,
      maxLines: 1,
      softWrap: false,
      style: NfButtonProgress._styleOf(tokens).copyWith(
        color: ink == tokens.colors.onWhite1 ? tokens.colors.onWhite2 : ink,
      ),
      strutStyle: lineStrut(labelStyle),
    ),
  );

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final (height, glyph, labelStyle) = _measures(tokens, size);
    var look = _look(context, tokens.colors, tokens.states, state);
    // Busy and still: the content dims where it stands, on the fill it has.
    if (busy && !spins) {
      look = (
        fill: look.fill,
        content: look.content.withValues(alpha: tokens.states.disabledContent),
        onWhite: look.onWhite,
      );
    }
    // One sign of a TV for the whole button, the one its look reads: the
    // state's (1C Ruling 158).
    final tv = state.television;
    // The gap between the icon and the label (KC-BUTTONS, Anatomy): 8 dp, and on
    // a TV the board's 12 px, which is 6 dp. A ring has its own.
    final progress = this.progress;
    final ringed = progress == null ? null : _RingSizes.of(tokens, tv: tv);
    final gap = ringed?.gap ?? (tv ? tvPx(12) : tokens.spacing.s8);
    final reach = _reach(style, size, height, tv: tv);
    final less = tv ? tvPx(6) : _iconSideLess;
    final padding = icon == null
        ? EdgeInsetsDirectional.symmetric(horizontal: reach)
        : EdgeInsetsDirectional.only(start: reach - less, end: reach);
    final spinner = busy && spins
        ? NfSpinner(
            size: NfSpinnerSize.xs,
            color: look.content,
            onWhite: look.onWhite,
          )
        : null;
    final leading = icon == null
        ? null
        : progress != null && ringed != null
        ? _inRing(tokens, progress, ringed, look.content)
        : spinner != null
        ? SizedBox.square(
            dimension: glyph,
            child: Center(child: spinner),
          )
        : ring != null
        ? NfDownloadRing(
            icon: icon!,
            ring: ring!,
            size: glyph,
            onWhite: look.onWhite,
            color: look.content,
          )
        : Icon(icon, size: glyph, color: look.content);
    final count = this.count;
    Widget words = Text(
      // On a TV the count reads on in the label's own line (SRCH-20).
      count != null && tv ? '$label · $count' : label,
      maxLines: labelLines,
      softWrap: labelLines > 1,
      overflow: TextOverflow.ellipsis,
      textAlign: labelLines > 1 ? TextAlign.center : null,
      style: labelStyle.copyWith(color: look.content),
      // On several lines Kannada's letters would touch: there each line is as
      // high as they are.
      strutStyle: labelLines == 1 ? lineStrut(labelStyle) : null,
    );
    if (labelLines == 1) {
      // In large text a label that is longer than its room is drawn smaller, down
      // to its size at 100 %, and only then cut.
      words = NfFitLine.label(context, labelStyle, words);
    } else {
      // What a line leaves of the height stays round two. It lies round the
      // words alone: an icon higher than a line would add to it.
      final line = scaledLineHeight(
        MediaQuery.textScalerOf(context),
        labelStyle,
      );
      words = Padding(
        padding: EdgeInsets.symmetric(
          vertical: math.max(0, (height - line) / 2),
        ),
        child: words,
      );
    }
    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading != null) ...[leading, SizedBox(width: gap)],
        Flexible(
          // With a name of its own the button is read by it, and the label
          // would say a second one. The box is there either way, so a name that
          // comes or goes keeps the content's state.
          child: ExcludeSemantics(
            excluding: semanticLabel != null,
            child: words,
          ),
        ),
        if (count != null && !tv) ...[
          SizedBox(width: tokens.sizes.chipGap),
          // Heard after the label, unless the button has a name of its own,
          // which says what it counts. On a filled button's white the accent
          // would vanish, so the badge is drawn for white (1C Ruling 100).
          ExcludeSemantics(
            excluding: semanticLabel != null,
            child: NfCountBadge(count: count, onWhite: look.onWhite),
          ),
        ],
        if (progress?.left case final left?) ...[
          SizedBox(width: gap),
          _leftIn(tokens, left, look.content, labelStyle),
        ],
      ],
    );
    if (spinner != null && icon == null) {
      content = Stack(
        alignment: Alignment.center,
        children: [
          Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            maintainSemantics: true,
            child: content,
          ),
          spinner,
        ],
      );
    }
    final surface = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: look.fill,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: ringed != null
          ? NfMiddle(
              start: ringed.startIn(height),
              end: ringed.end,
              child: content,
            )
          : Padding(key: _paddingKey, padding: padding, child: content),
    );
    if (labelLines > 1) {
      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: surface,
      );
    }
    // On a phone and a tablet an S or M button lies in a 48 dp tap target.
    return NfTouchTarget.wrap(tokens, height: height, surface: surface);
  }
}
