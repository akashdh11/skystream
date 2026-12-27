import 'dart:math' as math;
import 'dart:ui' as ui show Gradient, Vertices;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../tokens/nf_tokens.dart' show NfContext;
import 'hero_scrim.dart' show HeroScrimStop;
import 'nf_pull_fill.dart' show pullFillOf, pullOf;
import 'shade_mesh.dart' show shadeMesh;
import 'title_shade.dart';

/// The title's picture behind a page that is wider than one column (plan 4B,
/// Task 4B-7): it lies under all of the page, at its top, and goes away with
/// what [scroll] scrolls, though it is no part of it. So it may reach further
/// than that: under what stands beside it, or below the hero's words.
///
/// It is seen at its own brightness over most of it, and goes into the page's
/// own black at its foot, and on the side where something else stands. Its shade
/// (`title_shade.dart`) is only as dark as words on it need, on a plain white
/// picture too: they have no outline and no shadow. It is one soft curve.
///
/// ## [NfTitleBackdrop.under]
///
/// The words stand on it, as wide as it is: the story's pane beside the
/// episodes. The shade comes softly over the name, and it is black at the edge
/// where the episodes begin.
///
/// ## [NfTitleBackdrop.beside]
///
/// The words stand beside its subject, at the start edge: the wide page, and a
/// TV's. The shade is there alone: it comes softly over the name, goes on to the
/// end of the words, and runs out behind them.
///
/// ## [NfTitleBackdrop.aside]
///
/// A poster in the backdrop's place, beside the words: it isn't darkened.
///
/// ## Pulled down
///
/// Where the page is pulled down past its start, a picture stays at the page's top and
/// its foot goes down with the words, as Home's does (`NfPullFill`); a poster stays
/// where it is.
///
/// It fills the room it is given. A scroll draws it again and builds nothing.
/// It hears no pointer and says nothing to a screen reader.
class NfTitleBackdrop extends SingleChildRenderObjectWidget {
  /// A picture, [art], of [size], under words whose name begins [nameTop] down
  /// the page at the highest and whose facts begin [factsTop] down it.
  const NfTitleBackdrop.under({
    super.key,
    required Widget art,
    required this.size,
    required this.scroll,
    this.ground,
    required double this.nameTop,
    required double this.factsTop,
    this.bar = 0,
  }) : wordsEnd = null,
       foot = null,
       start = 0,
       top = 0,
       isDark = true,
       super(child: art);

  /// A picture, [art], of [size], [start] from the start edge, beside words that
  /// end [wordsEnd] from there, and whose name begins [nameTop] down the page at
  /// the highest and whose facts begin [factsTop] down it. It is seen down to
  /// [foot], where what follows begins, or whole.
  const NfTitleBackdrop.beside({
    super.key,
    required Widget art,
    required this.size,
    required this.scroll,
    this.ground,
    required double this.nameTop,
    required double this.factsTop,
    required double this.wordsEnd,
    this.start = 0,
    this.bar = 0,
    this.foot,
  }) : top = 0,
       isDark = true,
       super(child: art);

  /// A picture, [art], of [size], as it is, [start] from the start edge and
  /// [top] down the page: no word stands on it.
  const NfTitleBackdrop.aside({
    super.key,
    required Widget art,
    required this.size,
    required this.scroll,
    this.ground,
    required this.start,
    required this.top,
  }) : nameTop = null,
       factsTop = null,
       wordsEnd = null,
       foot = null,
       bar = 0,
       isDark = false,
       super(child: art);

  final Size size;

  /// What the page scrolls by.
  final ScrollController scroll;

  /// The colour that the page has under the picture, which that goes into
  /// (`NfTitleGround`), or null for the page's own black.
  final ValueListenable<Color>? ground;

  final double? nameTop;
  final double? factsTop;
  final double? wordsEnd;

  /// How far down it the system's own signs lie, as on a tablet. 0 for none.
  final double bar;

  /// How far down the page the picture is seen, or null for all of it.
  final double? foot;

  /// How far from the page's start edge and from its top the picture begins.
  final double start, top;

  /// Whether it is darkened at all.
  final bool isDark;

  _Metrics _metrics(BuildContext context) => (
    size: size,
    start: start,
    top: top,
    isDark: isDark,
    nameTop: nameTop,
    factsTop: factsTop,
    wordsEnd: wordsEnd,
    foot: math.min(size.height, foot ?? size.height),
    bar: bar,
    isLtr: Directionality.of(context) == TextDirection.ltr,
  );

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTitleBackdrop(
    _metrics(context),
    scroll,
    ground,
    context.nf.colors.base,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderTitleBackdrop)
        ..metrics = _metrics(context)
        ..scroll = scroll
        ..ground = ground
        ..base = context.nf.colors.base;
}

typedef _Metrics = ({
  Size size,
  double start,
  double top,
  bool isDark,
  double? nameTop,
  double? factsTop,
  double? wordsEnd,
  double foot,
  double bar,
  bool isLtr,
});

class _RenderTitleBackdrop extends RenderBox
    with RenderObjectWithChildMixin<RenderBox> {
  _RenderTitleBackdrop(this._metrics, this._scroll, this._ground, this._base);

  _Metrics _metrics;
  set metrics(_Metrics value) {
    if (value == _metrics) return;
    _metrics = value;
    _dropShade();
    markNeedsLayout();
  }

  ScrollController _scroll;
  set scroll(ScrollController value) {
    if (identical(value, _scroll)) return;
    if (attached) _scroll.removeListener(markNeedsPaint);
    _scroll = value;
    if (attached) _scroll.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  ValueListenable<Color>? _ground;
  set ground(ValueListenable<Color>? value) {
    if (identical(value, _ground)) return;
    if (attached) _ground?.removeListener(_onGround);
    _ground = value;
    if (attached) _ground?.addListener(_onGround);
    _onGround();
  }

  Color _base;
  set base(Color value) {
    if (value == _base) return;
    _base = value;
    _onGround();
  }

  void _onGround() {
    _dropShade();
    markNeedsPaint();
  }

  /// The darkening, made once: down the picture, across it, and that behind words
  /// beside its subject, which is both.
  _Shade? _shade;

  void _dropShade() {
    _shade?.words?.dispose();
    _shade = null;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scroll.addListener(markNeedsPaint);
    // It may have changed while this was off the page.
    _ground?.addListener(_onGround);
    _dropShade();
  }

  @override
  void detach() {
    _scroll.removeListener(markNeedsPaint);
    _ground?.removeListener(_onGround);
    super.detach();
  }

  /// The picture's part that is seen.
  Size get _seen => Size(_metrics.size.width, _metrics.foot);

  /// Drawn anew with every step of a scroll, and the page over it is not.
  @override
  bool get isRepaintBoundary => true;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() => child?.layout(BoxConstraints.tight(_metrics.size));

  /// How far the page has scrolled, 0 where it is pulled down past its start
  /// ([_pull]).
  ///
  /// In the frame in which the page's scroll view takes the controller over from
  /// another, that one's place is still with it, and goes once this is painted:
  /// the last to come is the page's.
  double get _scrolled {
    final position = _scroll.positions.lastOrNull;
    return position == null || !position.hasPixels
        ? 0
        : math.max(0, position.pixels);
  }

  /// How far the page is pulled down past its start: the picture fills that.
  double get _pull =>
      _metrics.isDark ? pullOf(_scroll.positions.lastOrNull) : 0;

  _Shade _makeShade() {
    final _Metrics(:start, :nameTop, :factsTop, :wordsEnd, :bar, :isLtr) =
        _metrics;
    final dark = _ground?.value ?? _base;
    final Size(:width, :height) = _seen;
    Shader of(Offset from, Offset to, List<HeroScrimStop> stops) =>
        ui.Gradient.linear(
          from,
          to,
          [
            for (final (at: _, :alpha) in shadeInto(dark, stops))
              dark.withValues(alpha: alpha),
          ],
          [for (final (:at, alpha: _) in stops) at],
        );
    final hasWordsAcross = wordsEnd == null;
    final across = hasWordsAcross
        ? titleShadeAcross()
        : start > 0
        ? titleShadeEdge(width: width, start: start)
        : null;
    return (
      down: of(
        Offset.zero,
        Offset(0, height),
        titleShadeDown(
          height: height,
          name: hasWordsAcross ? nameTop : null,
          facts: hasWordsAcross ? factsTop : null,
          bar: bar,
        ),
      ),
      across: across == null
          ? null
          : of(
              Offset(isLtr ? 0 : width, 0),
              Offset(isLtr ? width : 0, 0),
              across,
            ),
      words: hasWordsAcross
          ? null
          : shadeMesh(
              down: shadeInto(
                dark,
                titleShadeWords(
                  height: height,
                  name: nameTop!,
                  facts: factsTop!,
                ),
              ),
              across: titleShadeBeside(
                width: width,
                wordsEnd: wordsEnd - start,
              ),
              size: Size(width, height),
              isLtr: isLtr,
              color: dark,
              // As the gradients (`_paintArt`).
              past: 1,
            ),
    );
  }

  final LayerHandle<ClipRectLayer> _clip = LayerHandle();
  final LayerHandle<TransformLayer> _grown = LayerHandle();

  @override
  void paint(PaintingContext context, Offset offset) {
    final pull = _pull;
    final foot = _metrics.top + _seen.height - _scrolled + pull;
    if (child == null || foot <= 0) {
      _clip.layer = null;
      _grown.layer = null;
      return;
    }
    final high = math.min(size.height, foot);
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      // A picture that grows to its sides too keeps to its own part of the page: past
      // it there is no shade.
      pull > 0
          ? Rect.fromLTWH(_artAt.dx, 0, _metrics.size.width, high)
          : Offset.zero & Size(size.width, high),
      _paintArt,
      oldLayer: _clip.layer,
    );
  }

  void _paintArt(PaintingContext context, Offset offset) {
    final at = offset + _artAt;
    if (!_metrics.isDark) return context.paintChild(child!, at);
    final (:down, :across, :words) = _shade ??= _makeShade();
    final pull = _pull;
    if (pull > 0) {
      _grown.layer = context.pushTransform(
        needsCompositing,
        at,
        _pulled(pull),
        (context, offset) => context.paintChild(child!, offset),
        oldLayer: _grown.layer,
      );
    } else {
      _grown.layer = null;
      context.paintChild(child!, at);
    }
    final Size(:width, :height) = _seen;
    // A dp past its foot and its sides, which can lie between two pixels: the
    // picture would show through as a line there.
    final all = Rect.fromLTRB(-1, 0, width + 1, height + 1);
    final canvas = context.canvas
      ..save()
      ..translate(at.dx, at.dy);
    if (pull > 0) canvas.transform(_pulled(pull, growsWide: false).storage);
    canvas.drawRect(all, Paint()..shader = down);
    if (across != null) canvas.drawRect(all, Paint()..shader = across);
    // Its own colours alone.
    if (words != null) canvas.drawVertices(words, BlendMode.dst, Paint());
    canvas.restore();
  }

  /// The picture as it fills a [pull]: its top stays at the page's, and its foot goes
  /// down with the words.
  Matrix4 _pulled(double pull, {bool growsWide = true}) =>
      Matrix4.translationValues(0, pull, 0)
        ..multiply(pullFillOf(_seen, pull, growsWide: growsWide));

  /// Where the picture lies.
  Offset get _artAt {
    final start = _metrics.start;
    return Offset(
      _metrics.isLtr ? start : size.width - start - _metrics.size.width,
      _metrics.top - _scrolled,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final Offset(:dx, :dy) = _artAt;
    transform.translateByDouble(dx, dy, 0, 1);
    if (_pull case final pull when pull > 0) transform.multiply(_pulled(pull));
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {}

  @override
  void dispose() {
    _clip.layer = null;
    _grown.layer = null;
    _dropShade();
    super.dispose();
  }
}

typedef _Shade = ({Shader down, Shader? across, ui.Vertices? words});
