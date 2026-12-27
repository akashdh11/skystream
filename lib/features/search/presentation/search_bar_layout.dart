/// The layout of Search's bar off a TV (plan 3I, decision 5; Rulings 3G-77 and
/// 3G-78): the field and its two pills, on one line or on two.
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show
        BoxHitTestResult,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        RenderBoxContainerDefaultsMixin;
import 'package:flutter/widgets.dart';

/// The least of the bar's width the field keeps beside the pills on its line.
const double kSearchFieldLeast = 240;

/// The least a pill that is cut keeps on the pills' own line.
const double _pillLeast = 96;

/// The field, then the pill of what is searched for, then the provider pill:
/// the order of their stops. A pill that isn't there is null.
///
/// **One line,** the pills at the field's end, while the line holds the field's
/// [kSearchFieldLeast], the first pill at [kindAtWidest] and the provider pill
/// at [providerAtAll]; else **two,** the field and under it the pills, from the
/// start. [ownLine] asks for two whatever the width. The test never asks what
/// is chosen, so a pick moves no pill to another line.
///
/// - **On the field's line** the provider pill takes what the field's least
///   leaves, and at most a third of the bar, or what [providerAtAll] needs. The
///   field takes the rest.
/// - **On the pills' own line** each has what it needs; where they don't fit,
///   the one that needs less than half has that, and the other the rest, and
///   two that need more have half each.
class SearchBarLayout extends MultiChildRenderObjectWidget {
  SearchBarLayout({
    super.key,
    required this.ownLine,
    required this.gap,
    required this.kindAtWidest,
    required this.providerAtAll,
    required Widget field,
    required Widget? kind,
    required Widget? provider,
  }) : hasKind = kind != null,
       hasProvider = provider != null,
       super(children: [field, ?kind, ?provider]);

  /// Whether the pills have a line of their own however wide the bar is, as on
  /// an upright phone.
  final bool ownLine;

  /// The gap between the parts of a line, and between the lines.
  final double gap;

  /// How wide the first pill is with the wider of its two labels.
  final double kindAtWidest;

  /// How wide the provider pill is that reads All providers.
  final double providerAtAll;

  /// Whether the first pill is there.
  final bool hasKind;

  /// Whether the provider pill is there.
  final bool hasProvider;

  @override
  RenderSearchBarLayout createRenderObject(BuildContext context) =>
      RenderSearchBarLayout(_specOf(context));

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSearchBarLayout renderObject,
  ) => renderObject.spec = _specOf(context);

  SearchBarSpec _specOf(BuildContext context) => (
    ownLine: ownLine,
    gap: gap,
    kindAtWidest: hasKind ? kindAtWidest : null,
    providerAtAll: hasProvider ? providerAtAll : null,
    text: Directionality.of(context),
  );
}

/// What the bar is laid out by; a pill's width is null while it isn't there.
typedef SearchBarSpec = ({
  bool ownLine,
  double gap,
  double? kindAtWidest,
  double? providerAtAll,
  TextDirection text,
});

class _BarParentData extends ContainerBoxParentData<RenderBox> {}

/// [SearchBarLayout]'s layout.
class RenderSearchBarLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BarParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BarParentData> {
  RenderSearchBarLayout(this._spec);

  SearchBarSpec _spec;
  set spec(SearchBarSpec value) {
    if (value == _spec) return;
    _spec = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BarParentData) {
      child.parentData = _BarParentData();
    }
  }

  RenderBox get _field => firstChild!;
  RenderBox? get _kind =>
      _spec.kindAtWidest == null ? null : childAfter(_field);
  RenderBox? get _provider => _spec.providerAtAll == null ? null : lastChild;

  /// How wide the bar has to be for one line.
  double get _oneLine {
    final (:kindAtWidest, :providerAtAll, :gap, ownLine: _, text: _) = _spec;
    return kSearchFieldLeast +
        (kindAtWidest == null ? 0 : gap + kindAtWidest) +
        (providerAtAll == null ? 0 : gap + providerAtAll);
  }

  bool _isOneLine(double width) => !_spec.ownLine && _oneLine <= width;

  /// The widths the pills may have on their own line, [width] wide.
  ({double kind, double provider}) _shares(double width) {
    final kind = _kind?.getMaxIntrinsicWidth(double.infinity) ?? 0;
    final provider = _provider?.getMaxIntrinsicWidth(double.infinity) ?? 0;
    if (_kind == null || _provider == null) {
      return (kind: width, provider: width);
    }
    final line = math.max(0.0, width - _spec.gap);
    if (kind + provider <= line) return (kind: kind, provider: provider);
    final half = line / 2;
    if (kind <= half) return (kind: kind, provider: line - kind);
    if (provider <= half) return (kind: line - provider, provider: provider);
    return (kind: half, provider: half);
  }

  /// Lays the children out in [constraints] and places them, or with [dry]
  /// only works out the size: the bar's.
  Size _arrange(BoxConstraints constraints, {required bool dry}) {
    assert(constraints.hasBoundedWidth, "The search bar's width is unbounded.");
    final width = constraints.maxWidth;
    final gap = _spec.gap;
    Size sized(RenderBox? child, BoxConstraints given) {
      if (child == null) return Size.zero;
      if (dry) return child.getDryLayout(given);
      child.layout(given, parentUsesSize: true);
      return child.size;
    }

    // Each at its place from the start, in the reading direction, in the
    // middle of a line [high] high.
    void place(
      RenderBox? child,
      Size size,
      double start,
      double top,
      double high,
    ) {
      if (dry || child == null) return;
      (child.parentData! as _BarParentData).offset = Offset(
        _spec.text == TextDirection.ltr ? start : width - start - size.width,
        top + (high - size.height) / 2,
      );
    }

    if (_isOneLine(width)) {
      final kind = sized(_kind, BoxConstraints(maxWidth: width));
      final beside = _kind == null ? 0.0 : gap + kind.width;
      final most = math.max(width / 3, _spec.providerAtAll ?? 0);
      final room = width - kSearchFieldLeast - beside - gap;
      final provider = sized(
        _provider,
        BoxConstraints(maxWidth: math.max(0, math.min(room, most))),
      );
      final ends = beside + (_provider == null ? 0 : gap + provider.width);
      final field = sized(
        _field,
        BoxConstraints.tightFor(width: math.max(0, width - ends)),
      );
      final high = [
        field.height,
        kind.height,
        provider.height,
      ].reduce(math.max);
      place(_field, field, 0, 0, high);
      place(_kind, kind, field.width + gap, 0, high);
      place(_provider, provider, field.width + beside + gap, 0, high);
      return constraints.constrain(Size(width, high));
    }

    final field = sized(_field, BoxConstraints.tightFor(width: width));
    final shares = _shares(width);
    final kind = sized(_kind, BoxConstraints(maxWidth: shares.kind));
    final provider = sized(
      _provider,
      BoxConstraints(maxWidth: shares.provider),
    );
    place(_field, field, 0, 0, field.height);
    if (_kind == null && _provider == null) return constraints.constrain(field);
    final top = field.height + gap;
    final high = math.max(kind.height, provider.height);
    place(_kind, kind, 0, top, high);
    place(_provider, provider, _kind == null ? 0 : kind.width + gap, top, high);
    return constraints.constrain(Size(width, top + high));
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _arrange(constraints, dry: true);

  @override
  void performLayout() {
    size = _arrange(constraints, dry: false);
  }

  /// The bar's height at [width]: its one line, or its two.
  double _heightAt(double width) {
    double high(RenderBox? child) => child?.getMaxIntrinsicHeight(width) ?? 0;
    final field = high(_field);
    final pills = math.max(high(_kind), high(_provider));
    if (pills == 0) return field;
    return _isOneLine(width)
        ? math.max(field, pills)
        : field + _spec.gap + pills;
  }

  @override
  double computeMinIntrinsicHeight(double width) => _heightAt(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _heightAt(width);

  /// A width at which a line holds each pill at its least, two of them side by
  /// side.
  @override
  double computeMinIntrinsicWidth(double height) {
    double least(RenderBox? child) => child == null
        ? 0
        : math.max(child.getMinIntrinsicWidth(height), _pillLeast);
    final each = math.max(least(_kind), least(_provider));
    return _kind == null || _provider == null ? each : 2 * each + _spec.gap;
  }

  /// The width past which the bar grows no shorter: that of its one line, or,
  /// where the pills have their own, of its two with both pills whole.
  @override
  double computeMaxIntrinsicWidth(double height) {
    if (!_spec.ownLine) return _oneLine;
    final kind = _kind?.getMaxIntrinsicWidth(height);
    final provider = _provider?.getMaxIntrinsicWidth(height);
    final pills =
        (kind ?? 0) +
        (provider ?? 0) +
        (kind == null || provider == null ? 0 : _spec.gap);
    return math.max(kSearchFieldLeast, pills);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
