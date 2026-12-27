import 'dart:math' as math;

import 'package:flutter/painting.dart' show TextOverflow;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxHitTestResult,
        ChildLayoutHelper,
        ChildLayouter,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        PaintingContext,
        RenderBox,
        RenderBoxContainerDefaultsMixin;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Directionality,
        Flexible,
        Icon,
        IconData,
        MainAxisSize,
        MediaQuery,
        MultiChildRenderObjectWidget,
        Offset,
        Row,
        Size,
        StatelessWidget,
        Text,
        TextDirection,
        Widget;

import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import 'nf_fact_gaps.dart'
    show NfFactDots, nfFactDotOf, nfFactGlyphGapOf, nfFactStyleOf;
import 'nf_fit_line.dart' show NfFitLine;
import 'nf_label_line.dart' show NfLabelLine;

/// What a title is, in a line under its name (plan 4B): its year, whether it still
/// runs, how long it is, its rating, its score, and where it comes from. "2026 ·
/// Ongoing · 48 min · TV-14 · ★ 7.8 · Nimbus" (the owner, 29 December 2026).
///
/// The [children] are plain words ([NfFact]), in the order the page gives them, with a
/// dot between two that follow each other on a line. Where the row ends they go on in
/// the next line, and no dot stands at its end or its start. None is left out and none
/// is cut, save one that alone is wider than the row, which is cut to it. The last one
/// may have a line of its own ([isLastBelow]): a phone's page is too narrow for all of
/// them, and there where the title comes from stands apart.
///
/// Every line is as high as a line of the words ([lineHeightOf]), whatever is in it.
///
/// It stands on the title's picture, so its quiet ink is that of `NfOverArt`. The
/// line under a hero's title has the same dots, glyphs and colours, so the two
/// read as one. That one has a single line to show itself in, and leaves
/// out what it has no room for.
///
/// It draws and does nothing else: no stop, no tap.
class NfFactsRow extends StatelessWidget {
  /// A row of [children].
  const NfFactsRow({
    super.key,
    required this.children,
    this.isLastBelow = false,
  });

  /// The parts of the row, from its start.
  final List<Widget> children;

  /// Whether the last of them begins a line of its own.
  final bool isLastBelow;

  /// How high [lines] of its lines are at [context]'s text size.
  static double heightOf(BuildContext context, int lines) =>
      lines * lineHeightOf(context);

  /// How high each of its lines is at [context]'s text size.
  static double lineHeightOf(BuildContext context) => scaledLineHeight(
    MediaQuery.textScalerOf(context),
    context.nf.typography.label,
  );

  @override
  Widget build(BuildContext context) => _Facts(
    dot: nfFactDotOf(context),
    line: lineHeightOf(context),
    isLastBelow: isLastBelow,
    direction: Directionality.of(context),
    children: children,
  );
}

/// Lays facts out in lines, a dot between two on one line. A `Wrap` couldn't: it
/// doesn't say where its lines end.
class _Facts extends MultiChildRenderObjectWidget {
  const _Facts({
    required this.dot,
    required this.line,
    required this.isLastBelow,
    required this.direction,
    required super.children,
  });

  final NfLabelLine dot;

  /// How high a line is at the least.
  final double line;

  final bool isLastBelow;
  final TextDirection direction;

  @override
  _RenderFacts createRenderObject(BuildContext context) => _RenderFacts(
    dot: dot,
    line: line,
    isLastBelow: isLastBelow,
    direction: direction,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderFacts renderObject) {
    renderObject
      ..dot = dot
      ..line = line
      ..isLastBelow = isLastBelow
      ..direction = direction;
  }
}

class _FactPlace extends ContainerBoxParentData<RenderBox> {}

/// Where the facts of a row stand: each one's place, where each dot does, with the
/// height of its line, and how large all of it is.
typedef _Places = ({
  List<Offset> facts,
  List<(Offset, double)> dots,
  Size size,
});

class _RenderFacts extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FactPlace>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FactPlace> {
  _RenderFacts({
    required NfLabelLine dot,
    required this._line,
    required this._isLastBelow,
    required this._direction,
  }) : _dots = NfFactDots(dot);

  final NfFactDots _dots;
  set dot(NfLabelLine value) {
    if (_dots.renew(value)) markNeedsLayout();
  }

  double _line;
  set line(double value) {
    if (_line == value) return;
    _line = value;
    markNeedsLayout();
  }

  bool _isLastBelow;
  set isLastBelow(bool value) {
    if (_isLastBelow == value) return;
    _isLastBelow = value;
    markNeedsLayout();
  }

  TextDirection _direction;
  set direction(TextDirection value) {
    if (_direction == value) return;
    _direction = value;
    markNeedsLayout();
  }

  List<(Offset, double)> _dotsAt = const [];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FactPlace) child.parentData = _FactPlace();
  }

  _Places _placesIn(BoxConstraints constraints, ChildLayouter layOut) {
    final free = BoxConstraints(maxWidth: constraints.maxWidth);
    final lines = <List<Size>>[];
    var width = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final size = layOut(child, free);
      final wanted = width + _dots.width + size.width;
      if (lines.isEmpty ||
          wanted > constraints.maxWidth ||
          _isLastBelow && child == lastChild) {
        lines.add([size]);
        width = size.width;
      } else {
        lines.last.add(size);
        width = wanted;
      }
    }
    final widths = [
      for (final line in lines)
        line.fold(-_dots.width, (sum, fact) => sum + _dots.width + fact.width),
    ];
    final heights = [
      for (final line in lines)
        line.fold(_line, (most, fact) => math.max(most, fact.height)),
    ];
    final size = constraints.constrain(
      Size(
        widths.fold(0, math.max),
        heights.fold(0, (sum, height) => sum + height),
      ),
    );
    final facts = <Offset>[], dots = <(Offset, double)>[];
    var top = 0.0;
    for (final (i, line) in lines.indexed) {
      final high = heights[i];
      var start = 0.0;
      double leftOf(double wide) => switch (_direction) {
        TextDirection.ltr => start,
        TextDirection.rtl => size.width - start - wide,
      };
      for (final (j, fact) in line.indexed) {
        if (j > 0) {
          dots.add((Offset(leftOf(_dots.width), top), high));
          start += _dots.width;
        }
        facts.add(Offset(leftOf(fact.width), top + (high - fact.height) / 2));
        start += fact.width;
      }
      top += high;
    }
    return (facts: facts, dots: dots, size: size);
  }

  @override
  void performLayout() {
    final places = _placesIn(constraints, ChildLayoutHelper.layoutChild);
    size = places.size;
    _dotsAt = places.dots;
    var i = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      (child.parentData! as _FactPlace).offset = places.facts[i++];
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _placesIn(constraints, ChildLayoutHelper.dryLayoutChild).size;

  @override
  double computeMinIntrinsicWidth(double height) =>
      _across((child) => child.getMinIntrinsicWidth(double.infinity))
          .fold(0, math.max);

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    0,
    _across((child) => child.getMaxIntrinsicWidth(double.infinity))
        .fold(-_dots.width, (sum, width) => sum + _dots.width + width),
  );

  @override
  double computeMinIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  Iterable<double> _across(double Function(RenderBox child) widthOf) sync* {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      yield widthOf(child);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
    for (final (at, height) in _dotsAt) {
      _dots.paint(context.canvas, offset + at, height);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void dispose() {
    _dots.dispose();
    super.dispose();
  }
}

/// A fact of a title, in an [NfFactsRow]: a text, and before it a glyph if it needs
/// one. The score has its star; everything else says by itself what it is.
///
/// The text is one line of the type ramp's `label` at 500 in the quiet ink of
/// words on a picture. A [strong] fact is `label` as it is, in text-1: the score. One
/// that stands [aside] is at 400: where the title comes from. The glyph is in the
/// text's ink, as high as the text at the text scale, 4 dp before it (3 on a TV).
class NfFact extends StatelessWidget {
  /// A fact that says [text], behind [icon] if there is one.
  const NfFact(
    this.text, {
    super.key,
    this.icon,
    this.strong = false,
    this.aside = false,
    this.semanticLabel,
  }) : assert(!strong || !aside, 'it stands out, or aside');

  /// What the fact says. It is a parameter because the kit holds no strings.
  final String text;

  /// The glyph before the text, or null for none.
  final IconData? icon;

  /// Whether the fact stands out among the others, as a score does.
  final bool strong;

  /// Whether it is quieter than the others.
  final bool aside;

  /// What a screen reader says in place of [text], or null for that: "48
  /// minutes" for "48 min".
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final style = nfFactStyleOf(context, strong: strong, aside: aside);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: nfFactGlyphGapOf(context.nf.device),
      children: [
        if (icon != null)
          Icon(
            icon,
            size: MediaQuery.textScalerOf(context).scale(style.fontSize!),
            color: style.color,
          ),
        Flexible(
          // A name wider than the row, as a source's beside a phone's poster in
          // large text, is set smaller before it is cut.
          child: NfFitLine.label(
            context,
            style,
            Text(
              text,
              semanticsLabel: semanticLabel,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
              strutStyle: lineStrut(style),
            ),
          ),
        ),
      ],
    );
  }
}
