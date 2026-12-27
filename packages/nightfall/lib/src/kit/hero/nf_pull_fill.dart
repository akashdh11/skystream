import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, VoidCallback, defaultTargetPlatform;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        ScrollPosition,
        Scrollable,
        SingleChildRenderObjectWidget,
        StatelessWidget,
        Widget;

/// The picture at the very top of a page, or what darkens it: [child], which fills
/// what opens over it as the page is pulled down past its start, as Apple's own apps
/// have it.
///
/// On an iPhone, an iPad and a Mac's trackpad a page goes down with the fingers. Its
/// picture would leave the screen's top with it, and the page's black would stand
/// there with a hard edge. So the picture's foot stays where the page has it, and its
/// top stays at the screen's: it grows by as much as the page is pulled. What stands
/// on it goes down with the page as ever.
///
/// It is laid out, and hears fingers, as [child] alone. A pull draws it again and
/// builds nothing; a scroll that is none draws nothing either, and there is no layer
/// for it. Where no page is pulled, on every other system, it is [child] itself.
class NfPullFill extends StatelessWidget {
  const NfPullFill({super.key, this.growsWide = true, required this.child});

  /// Whether it grows to both sides too, as a picture has to, or down alone, as a
  /// shade does that goes by where the words stand across it.
  final bool growsWide;

  final Widget child;

  /// The scroll of the page round [context], where that can be pulled past its start
  /// (`NfScrollBehavior`), or null.
  static ScrollPosition? pageOf(BuildContext context) =>
      switch (defaultTargetPlatform) {
        TargetPlatform.iOS || TargetPlatform.macOS => Scrollable.maybeOf(
          context,
          axis: Axis.vertical,
        )?.position,
        TargetPlatform.android ||
        TargetPlatform.fuchsia ||
        TargetPlatform.linux ||
        TargetPlatform.windows => null,
      };

  @override
  Widget build(BuildContext context) => switch (pageOf(context)) {
    null => child,
    final page => _PullFill(page: page, growsWide: growsWide, child: child),
  };
}

/// How far [page] is pulled down past its start, or 0.
double pullOf(ScrollPosition? page) =>
    page == null || !page.hasPixels || !page.hasContentDimensions
    ? 0
    : math.max(0, page.minScrollExtent - page.pixels);

/// What brings a box of [size] over what a page's [pull] opens over it: its foot
/// stays, and its top goes as far up.
Matrix4 pullFillOf(Size size, double pull, {bool growsWide = true}) {
  final by = 1 + pull / size.height;
  return Matrix4.translationValues(
    growsWide ? size.width / 2 * (1 - by) : 0,
    -pull,
    0,
  )..scaleByDouble(growsWide ? by : 1, by, 1, 1);
}

/// Hears a page's scroll for whom only a pull past its start matters.
class PagePull {
  PagePull(this._onChange);

  final VoidCallback _onChange;

  ScrollPosition? _page;
  var _isHearing = false;
  var _was = 0.0;

  /// The page, or null for one that can't be pulled.
  ScrollPosition? get page => _page;
  set page(ScrollPosition? value) {
    if (identical(value, _page)) return;
    if (_isHearing) _page?.removeListener(_read);
    _page = value;
    if (_isHearing) _page?.addListener(_read);
    _read();
  }

  /// Hears it from now on.
  void attach() {
    _isHearing = true;
    _page?.addListener(_read);
    _was = now;
  }

  void detach() {
    _isHearing = false;
    _page?.removeListener(_read);
  }

  /// How far the page is pulled, or 0.
  double get now => pullOf(_page);

  void _read() {
    final now = this.now;
    if (now == _was) return;
    _was = now;
    _onChange();
  }
}

class _PullFill extends SingleChildRenderObjectWidget {
  const _PullFill({
    required this.page,
    required this.growsWide,
    required Widget super.child,
  });

  final ScrollPosition page;
  final bool growsWide;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPullFill(page: page, growsWide: growsWide);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderPullFill)
        ..page = page
        ..growsWide = growsWide;
}

class _RenderPullFill extends RenderProxyBox {
  _RenderPullFill({required ScrollPosition page, required this._growsWide}) {
    _pull.page = page;
  }

  late final PagePull _pull = PagePull(markNeedsPaint);
  set page(ScrollPosition value) => _pull.page = value;

  bool _growsWide;
  set growsWide(bool value) {
    if (value == _growsWide) return;
    _growsWide = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _pull.attach();
  }

  @override
  void detach() {
    _pull.detach();
    super.detach();
  }

  /// Where [child] is drawn now, or null for its own place.
  Matrix4? get _grown {
    final pull = _pull.now;
    return pull <= 0 || size.isEmpty
        ? null
        : pullFillOf(size, pull, growsWide: _growsWide);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final grown = _grown;
    if (grown == null) {
      layer = null;
      return super.paint(context, offset);
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      grown,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_grown case final grown?) transform.multiply(grown);
  }
}
