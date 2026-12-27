import 'dart:math' as math;
import 'dart:ui' show Offset, Size, TextDirection;

import 'package:flutter/painting.dart' show TextOverflow, TextStyle;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxParentData,
        ChildLayoutHelper,
        ChildLayouter,
        PaintingContext,
        RenderBox;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Directionality,
        Icon,
        MainAxisSize,
        MediaQuery,
        Row,
        SlottedContainerRenderObjectMixin,
        SlottedMultiChildRenderObjectWidget,
        StatelessWidget,
        Text,
        Widget;

import '../../tokens/nf_tokens.dart' show NfContext;
import '../icons/nf_icons.dart' show NfIcons;
import '../text/nf_fact_gaps.dart'
    show NfFactDots, nfFactDotOf, nfFactGlyphGapOf, nfFactStyleOf;
import '../text/nf_label_line.dart' show NfLabelLine, nfLabelLineWidth;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import 'nf_hero_slide.dart' show NfHeroSlide;

/// The parts of the row, in the order they stand (plan 3S, H5). [fewer] and
/// [fewest] stand in the place of [genres] where all of them have no room.
enum _Part { year, type, genres, fewer, fewest, rating, provider }

/// The genres, from the most of them on.
const List<_Part> _allGenres = [_Part.genres, _Part.fewer, _Part.fewest];

/// What stands between two genres.
const String _between = ' · ';

/// The order in which the parts get their room. The first that finds none goes,
/// and so does every part after it.
const List<_Part> _keeps = [
  _Part.type,
  _Part.provider,
  _Part.rating,
  _Part.year,
  _Part.genres,
];

/// The line under a hero's title (plan 3S, H5): the slide's year, its type, its
/// genres, the star with its rating, and its provider, "2024 · Movie · Drama · ★ 7.9 ·
/// Nimbus". Internal to the hero: the barrel does not export it.
///
/// It is plain words with dots between them, as the line of a title's page
/// (`NfFactsRow`; the owner, 29 December 2026), in the same styles: `label` at 500 in
/// the quiet white of words on a picture, the rating as it is in text-1, and the
/// provider at 400. The star is as big as its text at the text scale. The parts lie on
/// one middle line.
///
/// ## A narrow row
///
/// Nothing in it wraps or runs over. The genres are cut first, with an
/// ellipsis, down to three letters' room, and then they go; then the year goes,
/// then the rating, each whole, since half a number says something else. The type
/// and the provider keep their words for as long as they fit beside each other, and
/// where they don't, the provider's is cut.
///
/// In large text (`NfType.isLarge`) three letters of a genre say nothing and
/// take a quarter of the row: there the last genres go until the others are
/// whole, and all of them where not even the first is.
class HeroMetaRow extends StatelessWidget {
  /// The row of [slide], for one that [has] any.
  const HeroMetaRow({super.key, required this.slide});

  /// The slide the row is of.
  final NfHeroSlide slide;

  /// Whether [slide] has anything to show in a row.
  static bool has(NfHeroSlide slide) => [
    slide.provider,
    slide.type,
    slide.genres,
    slide.year,
    slide.rating,
  ].any(_given);

  static bool _given(String? text) => text != null && text.isNotEmpty;

  /// How wide the row of [slide] is in [context], given the room for all of it.
  static double widthOf(BuildContext context, NfHeroSlide slide) {
    final tokens = context.nf;
    final plain = nfFactStyleOf(context);
    final glyph = MediaQuery.textScalerOf(context).scale(plain.fontSize!);
    final dot = nfLabelLineWidth(nfFactDotOf(context));
    final NfHeroSlide(:provider, :type, :genres, :year, :rating) = slide;
    final parts = [
      for (final text in [year, type, genres])
        if (_given(text)) nfLabelWidthOf(context, text!, plain),
      if (_given(rating))
        glyph +
            nfFactGlyphGapOf(tokens.device) +
            nfLabelWidthOf(
              context,
              rating!,
              nfFactStyleOf(context, strong: true),
            ),
      if (_given(provider))
        nfLabelWidthOf(context, provider!, nfFactStyleOf(context, aside: true)),
    ];
    return parts.fold(-dot, (width, part) => width + dot + part);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final plain = nfFactStyleOf(context);
    final strong = nfFactStyleOf(context, strong: true);
    final scaler = MediaQuery.textScalerOf(context);
    final glyph = scaler.scale(plain.fontSize!);
    final large = tokens.typography.isLarge(scaler);
    Widget words(String text, {TextStyle? style}) => Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style ?? plain,
    );
    final NfHeroSlide(:provider, :type, :genres, :year, :rating) = slide;
    final each = large && _given(genres)
        ? genres!.split(_between)
        : const <String>[];
    return _MetaLine(
      dot: nfFactDotOf(context),
      least: 3 * glyph,
      whole: large,
      parts: {
        if (_given(year))
          _Part.year: Text(year!, maxLines: 1, softWrap: false, style: plain),
        if (_given(type)) _Part.type: words(type!),
        if (_given(genres)) _Part.genres: words(genres!),
        if (each.length > 2) _Part.fewer: words(each.take(2).join(_between)),
        if (each.length > 1) _Part.fewest: words(each.first),
        if (_given(rating))
          _Part.rating: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: nfFactGlyphGapOf(tokens.device),
            children: [
              Icon(NfIcons.starFilled, size: glyph, color: strong.color),
              Text(rating!, maxLines: 1, softWrap: false, style: strong),
            ],
          ),
        if (_given(provider))
          _Part.provider: words(
            provider!,
            style: nfFactStyleOf(context, aside: true),
          ),
      },
    );
  }
}

/// Lays the [parts] out from the start, a [dot] between two, and leaves out those the
/// width has no room for. A `Row` couldn't: it draws every child it holds, and
/// shares the room among them rather than giving it to one before another.
class _MetaLine extends SlottedMultiChildRenderObjectWidget<_Part, RenderBox> {
  const _MetaLine({
    required this.parts,
    required this.dot,
    required this.least,
    required this.whole,
  });

  final Map<_Part, Widget> parts;

  /// What stands between two parts.
  final NfLabelLine dot;

  /// The least width words are cut to: with less, they go.
  final double least;

  /// Whether genres that aren't whole go at once.
  final bool whole;

  @override
  Iterable<_Part> get slots => _Part.values;

  @override
  Widget? childForSlot(_Part slot) => parts[slot];

  @override
  _RenderMetaLine createRenderObject(BuildContext context) => _RenderMetaLine(
    dot: dot,
    least: least,
    whole: whole,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(BuildContext context, _RenderMetaLine renderObject) {
    renderObject
      ..dot = dot
      ..least = least
      ..whole = whole
      ..textDirection = Directionality.of(context);
  }
}

class _RenderMetaLine extends RenderBox
    with SlottedContainerRenderObjectMixin<_Part, RenderBox> {
  _RenderMetaLine({
    required NfLabelLine dot,
    required this._least,
    required this._whole,
    required this._textDirection,
  }) : _dots = NfFactDots(dot);

  final NfFactDots _dots;
  set dot(NfLabelLine value) {
    if (_dots.renew(value)) markNeedsLayout();
  }

  double get _gap => _dots.width;

  double _least;
  set least(double value) {
    if (_least == value) return;
    _least = value;
    markNeedsLayout();
  }

  bool _whole;
  set whole(bool value) {
    if (_whole == value) return;
    _whole = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  /// The parts the last layout found room for, from the start. The others are
  /// laid out too, since a render object lays out every child, and not painted.
  List<RenderBox> _shown = const [];

  /// Where a dot stands before each of them but the first.
  List<double> _dotsAt = const [];

  @override
  Iterable<RenderBox> get children => [
    for (final part in _Part.values) ?childForSlot(part),
  ];

  /// Lays every part out by [layOut] in the order it gets its room, and answers
  /// the sizes of those that show in [constraints], by their place in the row.
  Map<_Part, Size> _plan(BoxConstraints constraints, ChildLayouter layOut) {
    final shown = <_Part, Size>{};
    var room = constraints.maxWidth;
    var full = false;
    for (final part in _keeps) {
      if (childForSlot(part) == null) continue;
      if (shown.isNotEmpty) room -= _gap;
      if (_whole && part == _Part.genres) {
        for (final some in _allGenres) {
          final child = childForSlot(some);
          if (child == null) continue;
          final size = layOut(
            child,
            BoxConstraints(maxHeight: constraints.maxHeight),
          );
          if (full || size.width > room) continue;
          shown[some] = size;
          full = true;
        }
        continue;
      }
      final child = childForSlot(part)!;
      // The words are cut to the room, and a number is as wide as it is.
      final words = part != _Part.year && part != _Part.rating;
      final size = layOut(
        child,
        BoxConstraints(
          maxWidth: words ? math.max(0, room) : double.infinity,
          maxHeight: constraints.maxHeight,
        ),
      );
      full =
          full ||
          switch (part) {
            _Part.type => false,
            _Part.year || _Part.rating => size.width > room,
            // Words as wide as their room are cut to it.
            _ => size.width >= room && room < _least,
          };
      if (full) continue;
      shown[part] = size;
      room -= size.width;
    }
    return shown;
  }

  Size _sizeOf(BoxConstraints constraints, Map<_Part, Size> shown) =>
      constraints.constrain(
        Size(
          shown.values.fold(0.0, (width, size) => width + size.width) +
              _gap * math.max(0, shown.length - 1),
          shown.values.fold(
            0.0,
            (height, size) => math.max(height, size.height),
          ),
        ),
      );

  @override
  Size computeDryLayout(BoxConstraints constraints) => _sizeOf(
    constraints,
    _plan(constraints, ChildLayoutHelper.dryLayoutChild),
  );

  @override
  void performLayout() {
    final shown = _plan(constraints, ChildLayoutHelper.layoutChild);
    size = _sizeOf(constraints, shown);
    var start = 0.0;
    final dots = <double>[];
    double leftOf(double width) => switch (_textDirection) {
      TextDirection.ltr => start,
      TextDirection.rtl => size.width - start - width,
    };
    _shown = [
      for (final part in _Part.values)
        if (shown.containsKey(part)) childForSlot(part)!,
    ];
    for (final (i, child) in _shown.indexed) {
      if (i > 0) {
        dots.add(leftOf(_gap));
        start += _gap;
      }
      (child.parentData! as BoxParentData).offset = Offset(
        leftOf(child.size.width),
        (size.height - child.size.height) / 2,
      );
      start += child.size.width;
    }
    _dotsAt = dots;
  }

  @override
  bool paintsChild(RenderBox child) => _shown.contains(child);

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in _shown) {
      context.paintChild(
        child,
        offset + (child.parentData! as BoxParentData).offset,
      );
    }
    for (final left in _dotsAt) {
      _dots.paint(context.canvas, offset.translate(left, 0), size.height);
    }
  }

  @override
  void dispose() {
    _dots.dispose();
    super.dispose();
  }
}
