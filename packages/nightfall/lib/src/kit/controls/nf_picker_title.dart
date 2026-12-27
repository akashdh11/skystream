import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxDecoration,
        EdgeInsets,
        RoundedRectangleBorder,
        TextOverflow,
        TextScaler,
        TextWidthBasis;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        ExcludeSemantics,
        Flexible,
        Icon,
        IconData,
        IconTheme,
        LayoutBuilder,
        MainAxisAlignment,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_states.dart' show NfStates;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../text/nf_eyebrow.dart' show NfEyebrow;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_label_width.dart'
    show nfLabelWidthOf, nfTextLinesOf, nfWordScalerOf;
import '../text/nf_own_way.dart' show NfOwnWay;

/// The key of the box round the words, which paints a TV's fill: the part that
/// the kit's test probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The room above and below the words, inside the box: 4 dp.
const double _above = 4;

/// The title of a page that a press opens a picker from (plan 3S, decision 10):
/// on a phone, Explore's source, "Movies & Shows", under a small "EXPLORE", with
/// a chevron that says there is a choice. Where a header has room for a pill,
/// `NfPickerPill` says the same.
///
/// Two lines: the [eyebrow], the kit's small line in capitals; and under it the
/// [icon], the [title] in the type ramp's `titleM` and the chevron, `s8` apart,
/// the glyphs at `NfSizes.buttonIconM`. All of it is text-1, so that a page may
/// lay it on the shade over a picture.
///
/// Where the room is too narrow for the line, the [icon] goes first, then large
/// text is drawn smaller, down to its size at 100 %, and then an ellipsis cuts
/// the title. The chevron always shows, and a screen reader hears
/// the title whole.
///
/// In large text the title may have more [lines], as many as [linesOf] says its
/// longest title needs in the room it has (plan 7C, R5), and the chevron stands
/// after the longest of them. A title that needs fewer stands in the middle of
/// that height.
///
/// ## Its box
///
/// The words are drawn with no box. The control's own is [heightOf] high, 48 dp
/// at the least, and reaches [reach], 8 dp, past the words at both ends, so the
/// ink and the focus ring have room round them. A page that wants the words on
/// its line places the control [reach] before it.
///
/// Off a TV [NfInteractive] paints the hover, focus and pressed layers in the
/// box, with corners of `NfRadii.card`, and rings it on keyboard focus. On a TV
/// it is a control: focused, it fills white with black words and grows ×1.1.
/// Disabled ([onPressed] null), the words are white at 38 %.
///
/// A screen reader hears one button named by [semanticLabel], or by [title]
/// alone: the small line is for the eye.
class NfPickerTitle extends StatelessWidget {
  /// The title [title], which calls [onPressed] when it is pressed.
  const NfPickerTitle({
    super.key,
    required this.title,
    required this.onPressed,
    this.eyebrow,
    this.icon,
    this.semanticLabel,
    this.stopId,
    this.order,
    this.autofocus = false,
    this.lines = 1,
  }) : assert(lines >= 1 && lines <= mostLines);

  /// The most lines a title has: "Movies & Shows" needs three in Kannada at
  /// 200 % on a phone 360 dp wide.
  static const int mostLines = 3;

  /// How far the control reaches past its words at both ends.
  static const double reach = 8;

  /// What is picked: "Movies & Shows". It is a parameter because the kit holds
  /// no strings.
  final String title;

  /// Called when the title is tapped, clicked or activated by a key: the screen
  /// opens its picker. Null disables it.
  final VoidCallback? onPressed;

  /// The small line above the title, the page's name in the case of its
  /// language, or null for none.
  final String? eyebrow;

  /// The glyph before the title, or null for none: what kind of thing is picked.
  final IconData? icon;

  /// What a screen reader calls the control, in place of its [title], or null
  /// for the title: "Explore source: Movies & Shows".
  final String? semanticLabel;

  /// The id of the control's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group (1C Ruling 152).
  final int? order;

  /// Whether the control takes focus when it first builds.
  final bool autofocus;

  /// How many lines the title may have, [mostLines] at most. The control is that
  /// much higher, whatever its title needs.
  final int lines;

  /// How many [lines] the control needs on the page of [context], [room] wide, for
  /// the longest of [titles]: one, but in large text (`NfTypography.isLarge`) as
  /// many, up to [mostLines], as they take beside the chevron.
  static int linesOf(
    BuildContext context,
    Iterable<String> titles, {
    required double room,
  }) {
    final type = context.nf.typography;
    if (!type.isLarge(MediaQuery.textScalerOf(context))) return 1;
    final (:glyph, :gap) = _glyphOf(context);
    final line = room - 2 * reach - gap - glyph;
    return titles
        .map(
          (title) => nfTextLinesOf(
            context,
            title,
            type.titleM,
            width: line,
            isName: true,
          ),
        )
        .fold(1, math.max)
        .clamp(1, mostLines);
  }

  /// How wide the glyphs are in [context], and the gap beside them. An `Icon`
  /// grows with the text where the icon theme says so.
  static ({double glyph, double gap}) _glyphOf(BuildContext context) {
    final tokens = context.nf;
    final size = tokens.sizes.buttonIconM;
    return (
      glyph: IconTheme.of(context).applyTextScaling ?? false
          ? MediaQuery.textScalerOf(context).scale(size)
          : size,
      gap: tokens.spacing.s8,
    );
  }

  /// How high the control is on the page of [context], with a small line above
  /// the title or, with [eyebrow] false, without, and with [lines] for the title:
  /// its lines at the text scale and the room round them, and at least the 48 dp
  /// of a tap target. A header that holds its place reads it.
  static double heightOf(
    BuildContext context, {
    bool eyebrow = true,
    int lines = 1,
  }) {
    final tokens = context.nf;
    final type = tokens.typography;
    final scaler = MediaQuery.textScalerOf(context);
    return math.max(
      tokens.sizes.touchTarget,
      (eyebrow ? scaledLineHeight(scaler, type.caption) : 0) +
          lines * scaledLineHeight(scaler, type.titleM) +
          2 * _above,
    );
  }

  /// How far down the control its words end: a page that lays it on a picture keeps
  /// that dark down to there (`NfHero.wordsAboveFoot`).
  static double wordsFootOf(
    BuildContext context, {
    bool eyebrow = true,
    int lines = 1,
  }) {
    final type = context.nf.typography;
    final scaler = MediaQuery.textScalerOf(context);
    final words =
        (eyebrow ? scaledLineHeight(scaler, type.caption) : 0) +
        lines * scaledLineHeight(scaler, type.titleM);
    return (heightOf(context, eyebrow: eyebrow, lines: lines) + words) / 2;
  }

  @override
  Widget build(BuildContext context) => NfInteractive(
    kind: NfInteractionKind.control,
    onTap: onPressed,
    enabled: onPressed != null,
    autofocus: autofocus,
    stopId: stopId,
    order: order,
    semanticLabel: semanticLabel ?? title,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(context.nf.radii.card),
    ),
    builder: _face,
  );

  /// The fill and the colour of the words in [state].
  static ({Color? fill, Color content}) _look(
    NfColors c,
    NfStates s,
    NfInteractionState state,
  ) {
    if (state.disabled) {
      return (
        fill: null,
        content: c.text1.withValues(alpha: s.disabledContent),
      );
    }
    if (state.tvFocus) {
      return (fill: state.tvFill(c), content: state.tvContent(c));
    }
    return (fill: null, content: c.text1);
  }

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final look = _look(tokens.colors, tokens.states, state);
    final eyebrow = this.eyebrow;
    return SizedBox(
      height: heightOf(context, eyebrow: eyebrow != null, lines: lines),
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(
          color: look.fill,
          borderRadius: BorderRadius.circular(tokens.radii.card),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: reach),
          // The control is named as a whole, so its words would say a second
          // name.
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null) NfEyebrow(eyebrow, color: look.content),
                LayoutBuilder(
                  builder: (context, box) =>
                      _line(context, look.content, box.maxWidth),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The glyph, the title and the chevron in [color], in a room [room] wide.
  Widget _line(BuildContext context, Color color, double room) {
    final tokens = context.nf;
    final icon = this.icon;
    final size = tokens.sizes.buttonIconM;
    final style = tokens.typography.titleM;
    final (:glyph, :gap) = _glyphOf(context);
    final whole =
        icon != null &&
        2 * (glyph + gap) +
                nfLabelWidthOf(context, title, style, isName: true) <=
            room;
    final way = NfOwnWay.ofName(context, title);
    // A word that is longer than the line, or a title that has one line and is
    // longer than that, is set smaller in large text, down to 100 %.
    Widget text([TextScaler? scaler]) => Text(
      title,
      maxLines: lines,
      softWrap: lines > 1,
      overflow: TextOverflow.ellipsis,
      textDirection: way.textDirection,
      textAlign: way.textAlign,
      style: style.copyWith(color: color),
      textScaler: scaler,
      // As high as [heightOf] says, in every script, and no wider than its
      // words, so that the chevron stands beside them.
      strutStyle: lines > 1 ? lineStrut(style) : null,
      textWidthBasis: lines > 1 ? TextWidthBasis.longestLine : null,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (whole) ...[
          Icon(icon, size: size, color: color),
          SizedBox(width: gap),
        ],
        Flexible(
          child: lines > 1
              ? text(
                  nfWordScalerOf(
                    context,
                    [(title, style)],
                    width: room - gap - glyph,
                    least: 1,
                    isName: true,
                  ),
                )
              : NfFitLine.label(context, style, text()),
        ),
        SizedBox(width: gap),
        Icon(NfIcons.chevronDown, size: size, color: color),
      ],
    );
  }
}
