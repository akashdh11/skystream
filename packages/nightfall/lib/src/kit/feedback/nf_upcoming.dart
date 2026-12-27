import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxDecoration,
        EdgeInsetsDirectional,
        FontFeature,
        StrutStyle,
        TextBaseline,
        TextStyle;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        Column,
        ConstrainedBox,
        CrossAxisAlignment,
        DecoratedBox,
        ExcludeSemantics,
        Expanded,
        Icon,
        IconData,
        LayoutBuilder,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        Semantics,
        StatelessWidget,
        Text,
        ValueKey,
        Widget,
        Wrap,
        WrapAlignment;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_units.dart' show tvPx;
import '../icons/nf_icons.dart' show NfIcons;
import '../text/nf_label_width.dart' show nfLabelWidthOf;

/// The key of the box that paints the card, which the kit's test probes read
/// (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

// The sizes of the card off a TV. The TV boards draw each half as big again, in
// board px, which makes three quarters of it in dp.

/// The glyph beside a label alone, beside one with a time under it, and on one
/// line with it.
const double _glyphAlone = 22;
const double _glyphOver = 18;
const double _glyphInLine = 16;

/// The gap between the glyph and the label, and the least one between two texts
/// on a line.
const double _gap = 8;

/// The gap between the label and the time under it.
const double _under = 4;

/// How far the content lies from the top and the foot of the card, and from its
/// ends.
const double _down = 14;
const double _across = 16;

/// How high the card on one line is at the least, and how far its content lies
/// from its ends.
const double _line = 40;
const double _lineAcross = 14;

/// What is still to come (plan 4B): "Coming soon", where a title that isn't out
/// has no Play, and how long the next episode takes to air.
///
/// A card of `surface1` in a hairline, with the corners of `NfRadii.card`, as
/// wide as its parent lets it be. So it needs a width from its parent: in a
/// `Row` it stands in an `Expanded`. It is for reading: no stop, no tap.
///
/// - **A [label] alone** is `titleM` in text-1 behind a glyph of 22 dp, 14 dp
///   from the top of the card and 16 from its start.
/// - **With a [time]** the label is `label` in text-1 behind a glyph of 18 dp
///   in text-2. The time is 4 dp under it in `titleM`, text-1, and on the
///   time's line, at its end, the [date] in `caption`, text-3. Where the two
///   have no room side by side the date goes under the time.
/// - **[oneLine]** puts glyph, label, time and date on one line of 40 dp, the
///   last two at its end, for a window too low for two. Where they have no room
///   there the card is as without it.
///
/// On a TV every size is three quarters of that. Nothing is ever cut: what is
/// too long wraps, and the glyph grows with the text.
///
/// The figures of the time are all of one width, so a time that counts down
/// moves nothing. The card counts nothing itself: it has no timer, and shows
/// what it is given. It never animates.
class NfUpcoming extends StatelessWidget {
  /// A card that says [label], and under it [time] and [date].
  const NfUpcoming({
    super.key,
    required this.label,
    this.time,
    this.date,
    this.icon,
    this.semanticLabel,
    this.oneLine = false,
  }) : assert(
         date == null || time != null,
         'a date stands beside a time: a card with one alone gives it as time',
       );

  /// What is to come: "Coming soon", "Episode 9 in". It is a parameter because
  /// the kit holds no strings.
  final String label;

  /// How long it still takes, if that is known: "2 days 14:06:31".
  final String? time;

  /// When that is: "Fri · 21:00".
  final String? date;

  /// The glyph before the label, or null for a clock.
  final IconData? icon;

  /// What a screen reader says, or null for the texts in their order. Either
  /// way it is one thing to it.
  final String? semanticLabel;

  /// Whether everything goes on one line where it fits. Such a card measures
  /// the room it gets, so it can't stand in an `IntrinsicHeight` or an
  /// `IntrinsicWidth`.
  final bool oneLine;

  /// [size] on this device.
  static double _of(BuildContext context, double size) =>
      context.nf.device == DeviceClass.tv ? tvPx(1.5 * size) : size;

  /// The texts, each in its style, in their order.
  List<(String, TextStyle)> _texts(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final type = tokens.typography;
    final time = this.time;
    final date = this.date;
    return [
      (
        label,
        (time == null ? type.titleM : type.label).copyWith(color: colors.text1),
      ),
      if (time != null)
        (
          time,
          type.titleM.copyWith(
            color: colors.text1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      if (date != null) (date, type.caption.copyWith(color: colors.text3)),
    ];
  }

  /// The glyph, [size] high, and the [label] behind it, on its middle.
  Widget _head(BuildContext context, double size) {
    final colors = context.nf.colors;
    final (text, style) = _texts(context).first;
    return Row(
      spacing: _of(context, _gap),
      children: [
        Icon(
          icon ?? NfIcons.clock,
          size: MediaQuery.textScalerOf(context).scale(_of(context, size)),
          color: time == null ? colors.text1 : colors.text2,
        ),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }

  /// The [time] and the [date], each on a line of the time's: so the two share
  /// its baseline, to the pixel.
  List<Widget> _when(BuildContext context) {
    final [_, ...texts] = _texts(context);
    return [
      for (final (text, style) in texts)
        Text(
          text,
          style: style,
          strutStyle: StrutStyle.fromTextStyle(
            texts.first.$2,
            forceStrutHeight: true,
          ),
        ),
    ];
  }

  Widget _block(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.symmetric(
      vertical: _of(context, _down),
      horizontal: _of(context, _across),
    ),
    child: time == null
        ? _head(context, _glyphAlone)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _of(context, _under),
            children: [
              _head(context, _glyphOver),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: _of(context, _gap),
                children: _when(context),
              ),
            ],
          ),
  );

  Widget _inLine(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: _of(context, _line)),
    child: Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: _of(context, _lineAcross),
      ),
      child: Center(
        heightFactor: 1,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: _of(context, _gap),
          children: [
            Expanded(child: _head(context, _glyphInLine)),
            ..._when(context),
          ],
        ),
      ),
    ),
  );

  /// How wide the card is with everything on one line.
  double _lineWidth(BuildContext context) => _texts(context).fold(
    2 * _of(context, _lineAcross) +
        MediaQuery.textScalerOf(context).scale(_of(context, _glyphInLine)),
    (width, text) =>
        width + _of(context, _gap) + nfLabelWidthOf(context, text.$1, text.$2),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        excluding: semanticLabel != null,
        child: DecoratedBox(
          key: _surfaceKey,
          decoration: BoxDecoration(
            color: tokens.colors.surface1,
            border: Border.all(
              color: tokens.colors.hairline,
              width: tokens.sizes.hairline,
            ),
            borderRadius: BorderRadius.circular(tokens.radii.card),
          ),
          // Either form fills the width it gets: its label takes what is left.
          child: oneLine
              ? LayoutBuilder(
                  builder: (context, constraints) =>
                      _lineWidth(context) <= constraints.maxWidth
                      ? _inLine(context)
                      : _block(context),
                )
              : _block(context),
        ),
      ),
    );
  }
}
