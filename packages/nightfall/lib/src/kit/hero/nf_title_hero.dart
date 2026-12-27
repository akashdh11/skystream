import 'dart:math' as math;
import 'dart:ui' as ui show Gradient;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../tokens/nf_tokens.dart' show NfContext;
import 'hero_scrim.dart' show HeroScrimStop;
import 'nf_pull_fill.dart' show NfPullFill, PagePull, pullFillOf;
import 'title_shade.dart' show shadeInto, titleShadeDown;

/// How far down the art its words begin beside a poster, and the facts' line
/// where there is none, as fractions of the art's height (the boards `Details`
/// and `Tablet-portrait-details`).
const double _besidePoster = .48;
const double _factsOnArt = .64;

/// From the poster to the words beside it.
const double _posterGap = 16;

/// From the name to the facts, beside a poster and on the art.
const double _factsGap = 8;
const double _factsGapOnArt = 12;

enum _Part { art, poster, name, facts, story }

/// The top of a title's page: the title's picture across it, on that its name
/// and its facts, and what the page goes on with (plan 4B, Tasks 4B-4 and 4B-7).
///
/// ## With a poster
///
/// The words stand beside it, from the poster's top down: the [name], and 8 dp
/// under it the [facts]. The poster begins at 48 % of the [art]'s height. The
/// row is as high as the poster at least.
///
/// ## Without one
///
/// The [facts] begin at 64 % of the art's height, or at [factsTop], and the
/// [name] stands 12 dp over them: a longer name grows upwards.
///
/// ## In a wide window
///
/// The words and the [story] are [wordsWidth] wide at the most, at the start
/// edge. The picture lies behind the whole page there (`NfTitleBackdrop`), and
/// the hero has none of its own. The story may be wider than the words, up to
/// [storyWidth], for a line of buttons.
///
/// ## Both
///
/// The [facts] have [factsRoom] from the start, so those that come later don't
/// push the [story]. It follows [storyGap] under all of them, over the art's
/// dark foot, as wide as the hero. Nothing but the art ever comes above [clearTop], where the
/// page's Back floats: what has no room there begins lower. The hero is as high
/// as its art or as what stands on it, whichever is more. It is laid out from
/// the start edge, so it mirrors from right to left.
///
/// ## The darkening
///
/// The art is seen at its own brightness over the words, but for a light shade
/// under the system's signs at its [bar]. It comes softly over the name, is only as
/// dark as the words need, which have no outline and no shadow, on a plain white
/// picture too, and goes on to the page's own black at the art's foot, in one
/// curve (`title_shade.dart`). It is drawn from where the lines came to lie in this
/// very layout. Without an [art] there is none, and the place is the page's own
/// colour.
///
/// Where the page is pulled down past its start, the art fills what opens over it, and
/// the darkening with it (`NfPullFill`).
///
/// It animates nothing and has no stop of its own.
class NfTitleHero extends SlottedMultiChildRenderObjectWidget<Enum, RenderBox> {
  /// A hero [artHeight] dp of [art] high at the least.
  const NfTitleHero({
    super.key,
    this.art,
    required this.artHeight,
    this.poster,
    required this.name,
    this.facts,
    required this.story,
    required this.gutter,
    this.clearTop = 0,
    this.factsTop,
    this.factsRoom = 0,
    this.storyGap = 24,
    this.wordsWidth = double.infinity,
    this.storyWidth,
    this.bar = 0,
    this.ground,
  });

  /// The picture, laid out as wide as the hero and [artHeight] high. Null for
  /// none.
  final Widget? art;

  /// How high the art is, and without one how high the hero is at the least.
  final double artHeight;

  /// The poster, at a size of its own, or null for the form without one.
  final Widget? poster;

  /// The title's name, or its logo in the name's place.
  final Widget name;

  /// The title's facts, or null when it has none.
  final Widget? facts;

  /// What the page goes on with: its actions, and all that is to lie on the
  /// art's foot.
  final Widget story;

  /// The room at the sides of the poster and the words. The [art] and the
  /// [story] take the whole width.
  final EdgeInsetsDirectional gutter;

  /// How far down the hero nothing but the art stands: the foot of what floats
  /// over it.
  final double clearTop;

  /// How far down the hero the [facts] begin where there is no [poster], unless
  /// the [name] needs more room over them. Null for 64 % of [artHeight].
  final double? factsTop;

  /// The height the facts have at the least.
  final double factsRoom;

  /// From the poster and the words to the [story].
  final double storyGap;

  /// How wide the words are at the most, and the [story] between its gutters unless
  /// [storyWidth] says otherwise.
  final double wordsWidth;

  /// How wide the [story] is at the most between its gutters. Null for [wordsWidth].
  final double? storyWidth;

  /// How far down the [art] the system's own signs lie, or 0 for none.
  final double bar;

  /// The colour that the page has under the [art], which that goes into
  /// (`NfTitleGround`), or null for the page's own black.
  final ValueListenable<Color>? ground;

  @override
  Iterable<Enum> get slots => _Part.values;

  @override
  Widget? childForSlot(Enum slot) => switch (slot as _Part) {
    _Part.art => switch (art) {
      null => null,
      final art => NfPullFill(child: art),
    },
    _Part.poster => poster,
    _Part.name => name,
    _Part.facts => facts,
    _Part.story => story,
  };

  _Metrics _metrics(BuildContext context) => (
    artHeight: artHeight,
    gutter: gutter.resolve(Directionality.of(context)),
    isLtr: Directionality.of(context) == TextDirection.ltr,
    clearTop: clearTop,
    factsTop: factsTop ?? artHeight * _factsOnArt,
    factsRoom: factsRoom,
    storyGap: storyGap,
    wordsWidth: wordsWidth,
    storyWidth: storyWidth ?? wordsWidth,
    bar: bar,
  );

  @override
  SlottedContainerRenderObjectMixin<Enum, RenderBox> createRenderObject(
    BuildContext context,
  ) =>
      _RenderTitleHero(_metrics(context), ground, context.nf.colors.base)
        ..page = NfPullFill.pageOf(context);

  @override
  void updateRenderObject(
    BuildContext context,
    SlottedContainerRenderObjectMixin<Enum, RenderBox> renderObject,
  ) => (renderObject as _RenderTitleHero)
    ..metrics = _metrics(context)
    ..ground = ground
    ..base = context.nf.colors.base
    ..page = NfPullFill.pageOf(context);
}

typedef _Metrics = ({
  double artHeight,
  EdgeInsets gutter,
  bool isLtr,
  double clearTop,
  double factsTop,
  double factsRoom,
  double storyGap,
  double wordsWidth,
  double storyWidth,
  double bar,
});

class _RenderTitleHero extends RenderBox
    with SlottedContainerRenderObjectMixin<Enum, RenderBox> {
  _RenderTitleHero(this._metrics, this._ground, this._base);

  _Metrics _metrics;
  set metrics(_Metrics value) {
    if (value == _metrics) return;
    _metrics = value;
    markNeedsLayout();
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
    _darkening = null;
    markNeedsPaint();
  }

  /// The page, whose pull past its start the art and its darkening fill.
  late final PagePull _pull = PagePull(markNeedsPaint);
  set page(ScrollPosition? value) => _pull.page = value;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _ground?.addListener(_onGround);
    _pull.attach();
    // It may have changed while this was off the page.
    _darkening = null;
  }

  @override
  void detach() {
    _ground?.removeListener(_onGround);
    _pull.detach();
    super.detach();
  }

  /// How dark the art is down it, from where the lines lie, and the paint that
  /// makes it so, which goes by the page's colour too.
  List<HeroScrimStop> _shade = const [];
  Paint? _darkening;

  Paint _makeDarkening() {
    final dark = _ground?.value ?? _base;
    return Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, _metrics.artHeight),
        [
          for (final (at: _, :alpha) in shadeInto(dark, _shade))
            dark.withValues(alpha: alpha),
        ],
        [for (final (:at, alpha: _) in _shade) at],
      );
  }

  static Offset _placeOf(RenderBox child) =>
      (child.parentData! as BoxParentData).offset;

  @override
  void performLayout() {
    final _Metrics(
      :artHeight,
      :gutter,
      :isLtr,
      :clearTop,
      :factsRoom,
      :storyGap,
      :wordsWidth,
      storyWidth: mostStory,
      :bar,
    ) = _metrics;
    final width = constraints.maxWidth;
    final poster = childForSlot(_Part.poster);
    final name = childForSlot(_Part.name)!;
    final facts = childForSlot(_Part.facts);
    final story = childForSlot(_Part.story)!;
    childForSlot(_Part.art)
        ?.layout(BoxConstraints.tight(Size(width, artHeight)));

    var room = math.max<double>(0, width - gutter.horizontal);
    if (poster != null) {
      poster.layout(BoxConstraints(maxWidth: room), parentUsesSize: true);
      room = math.max(0, room - poster.size.width - _posterGap);
    }
    room = math.min(room, wordsWidth);
    final column = BoxConstraints.tightFor(width: room);
    name.layout(column, parentUsesSize: true);
    facts?.layout(column, parentUsesSize: true);
    final nameHeight = name.size.height;
    final factsHeight = math.max(factsRoom, facts?.size.height ?? 0);

    final double nameTop, factsTop, foot;
    if (poster == null) {
      factsTop = math.max(
        _metrics.factsTop,
        clearTop + nameHeight + _factsGapOnArt,
      );
      nameTop = factsTop - _factsGapOnArt - nameHeight;
      foot = factsTop + factsHeight;
    } else {
      nameTop = math.max(artHeight * _besidePoster, clearTop);
      factsTop = nameTop + nameHeight + _factsGap;
      foot = math.max(nameTop + poster.size.height, factsTop + factsHeight);
    }

    void put(RenderBox child, Offset at) =>
        (child.parentData! as BoxParentData).offset = at;
    if (poster != null) {
      put(
        poster,
        Offset(
          isLtr ? gutter.left : width - gutter.right - poster.size.width,
          nameTop,
        ),
      );
    }
    final start =
        (isLtr ? gutter.left : gutter.right) +
        (poster == null ? 0 : poster.size.width + _posterGap);
    final wordsLeft = isLtr ? start : width - start - room;
    put(name, Offset(wordsLeft, nameTop));
    if (facts != null) put(facts, Offset(wordsLeft, factsTop));
    final storyTop = foot + storyGap;
    final storyWidth = math.min(width, gutter.horizontal + mostStory);
    story.layout(
      BoxConstraints.tightFor(width: storyWidth),
      parentUsesSize: true,
    );
    put(story, Offset(isLtr ? 0 : width - storyWidth, storyTop));
    size = constraints.constrain(
      Size(width, math.max(artHeight, storyTop + story.size.height)),
    );

    // On a page whose picture lies behind it the hero has none, and no height
    // for one.
    if (childForSlot(_Part.art) == null || artHeight <= 0) return;
    _shade = titleShadeDown(
      height: artHeight,
      name: nameTop,
      facts: factsTop,
      bar: bar,
    );
    _darkening = null;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final art = childForSlot(_Part.art);
    if (art != null && !art.size.isEmpty) {
      context.paintChild(art, offset);
      final canvas = context.canvas
        ..save()
        ..translate(offset.dx, offset.dy);
      if (_pull.now case final pull when pull > 0) {
        canvas.transform(pullFillOf(art.size, pull, growsWide: false).storage);
      }
      canvas
        // A dp past the art's foot, which can lie between two pixels: the art
        // would show through as a line there.
        ..drawRect(
          Rect.fromLTWH(0, 0, art.size.width, art.size.height + 1),
          _darkening ??= _makeDarkening(),
        )
        ..restore();
    }
    for (final part in _Part.values.skip(1)) {
      final child = childForSlot(part);
      if (child != null) context.paintChild(child, offset + _placeOf(child));
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final part in _Part.values.skip(1).toList().reversed) {
      final child = childForSlot(part);
      if (child == null) continue;
      final hit = result.addWithPaintOffset(
        offset: _placeOf(child),
        position: position,
        hitTest: (result, at) => child.hitTest(result, position: at),
      );
      if (hit) return true;
    }
    return false;
  }
}
