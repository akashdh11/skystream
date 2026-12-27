import 'package:flutter/animation.dart'
    show
        Animation,
        AnimationController,
        AnimationStatus,
        CurveTween,
        kAlwaysCompleteAnimation;
import 'package:flutter/painting.dart'
    show BorderRadius, BoxDecoration, BoxShape;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        DecoratedBox,
        ExcludeSemantics,
        FadeTransition,
        MediaQuery,
        SizedBox,
        State,
        StatefulWidget,
        StatelessWidget,
        TickerProviderStateMixin,
        ValueKey,
        Widget;

import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tinted_ground.dart' show NfTintedGround;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;

/// The key of the box that paints a skeleton's fill: the part that the kit's
/// test probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// How high a text bar is, as a part of the type size it stands in for: 0.75
/// (1C Ruling 26). That is 11.25 dp for body text on a phone, and 9 dp on a
/// TV, where the body is 12 dp.
const double _barRatio = 0.75;

enum _SkeletonShape { box, text, circle }

/// A flat shape that stands in for content that has not arrived (FB-SKELETON):
/// a [box] for art or a card, a [text] bar for a line of text, a [circle] for
/// an avatar or a round button.
///
/// A skeleton is `NfColors.surface2`, `#141414`, and it is static: it does not
/// pulse, shimmer or move in any way (spec §6), so a page of skeletons draws
/// one frame and then schedules none. It is not announced: a screen reader
/// skips it (`ExcludeSemantics`), and it is not a focus stop, so a D-pad never
/// lands on it. What is loading is for the page to say, not each shape.
///
/// The shapes take their corners from the tokens: a [box] the card radius
/// (`NfRadii.card`, 12 dp, 9 dp on a TV) unless it is given its own, a [text]
/// bar `NfRadii.skeletonText` (6 dp, 4.5 on a TV), and a [circle] is round.
/// All of them are directionless, so right-to-left changes nothing.
///
/// On a page that may have a colour in its black it is as much lighter than that
/// (`NfTintedGround`).
///
/// Put the skeletons of a section in an [NfSectionReveal], which swaps them
/// for the content once and fades it in.
class NfSkeleton extends StatelessWidget {
  /// A [width] by [height] box with rounded corners: [radius] dp, or the card
  /// radius when it is null.
  const NfSkeleton.box({
    super.key,
    required this.width,
    required double this.height,
    this.radius,
  }) : caption = false,
       _shape = _SkeletonShape.box;

  /// A bar [width] wide that stands in for a line of text: as high as 0.75
  /// times the type size of the body text, or of the caption when [caption]
  /// is set (1C Ruling 26).
  ///
  /// The size is the one the person's text scale makes it, so a bar stands in
  /// for its line at 200 % as at 100 %. A TV ignores the system font size, and
  /// there the bar is 9 dp for the body (the ramp's 12 dp) and 7.5 dp for the
  /// caption (10 dp).
  const NfSkeleton.text({super.key, required this.width, this.caption = false})
    : height = null,
      radius = null,
      _shape = _SkeletonShape.text;

  /// A circle [size] across.
  const NfSkeleton.circle({super.key, required double size})
    : width = size,
      height = size,
      radius = null,
      caption = false,
      _shape = _SkeletonShape.circle;

  /// How wide the shape is.
  final double width;

  /// How high the shape is, or null for a text bar, which takes its height
  /// from its type.
  final double? height;

  /// The radius of a box's corners, or null for the token's.
  final double? radius;

  /// Whether a text bar stands in for the caption and not for the body.
  final bool caption;

  final _SkeletonShape _shape;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final fill = NfTintedGround.fillIn(context, tokens.colors.surface2);
    final (barHeight, decoration) = switch (_shape) {
      _SkeletonShape.box => (
        height!,
        BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(radius ?? tokens.radii.card),
        ),
      ),
      _SkeletonShape.text => (
        _textHeight(context, tokens),
        BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(tokens.radii.skeletonText),
        ),
      ),
      _SkeletonShape.circle => (
        height!,
        BoxDecoration(color: fill, shape: BoxShape.circle),
      ),
    };
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: barHeight,
        child: DecoratedBox(key: _surfaceKey, decoration: decoration),
      ),
    );
  }

  double _textHeight(BuildContext context, NfTokens tokens) {
    final style = caption ? tokens.typography.caption : tokens.typography.body;
    return MediaQuery.textScalerOf(context).scale(style.fontSize!) * _barRatio;
  }
}

/// A section of a page that shows [skeleton] while [loading], then [child],
/// which fades in once over `NfMotion.sectionFade`, 150 ms (FB-SKELETON, spec
/// §6): the one motion a section makes when its content arrives.
///
/// Once the content has been shown the section is done with loading for good:
/// a later `loading: true`, such as a refresh, does not bring the skeleton
/// back, and the content does not fade again. A section that is built with
/// `loading: false`, from a cache, shows its content at once, without a fade,
/// because there was nothing to fade from.
///
/// [child] is not built while the skeleton shows, so a section whose rows need
/// data builds them only when the data is there.
///
/// ## Reduce Motion
///
/// Under Reduce Motion the content appears at once, in the frame the loading
/// ends, and no fade is made. The fade is the section's only motion and it is
/// for show, which is what the setting asks the app to give up; the focus ring
/// and the TV scale do the same. A fade is neither a slide nor a scale, so the
/// kit's Reduce Motion check (1C Ruling 18) would let it pass: this is a
/// choice, and not a requirement of the check. Whether Reduce Motion is on is
/// read when the loading ends, as `reduceMotionOf` advises for a motion that
/// starts then.
///
/// ## What it leaves behind
///
/// While it loads it holds the skeleton, a static widget, and nothing else: no
/// controller and no ticker. When the loading ends it makes a controller for
/// the fade and disposes it when the fade ends. Under Reduce Motion, and for a
/// section that was built loaded, it never makes one. What remains is a
/// [FadeTransition] that holds a constant: nothing runs and no frame is
/// scheduled. It is still a repaint boundary with an `OpacityLayer` of full
/// alpha, 255, which costs a layer and no frame: the content's state is worth
/// more than the layer, and the widget is the same before and after the fade.
class NfSectionReveal extends StatefulWidget {
  /// A section that shows [skeleton] while [loading] and then [child].
  const NfSectionReveal({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
  });

  /// Whether there is no data yet: true until the section's first data arrives.
  /// A section that has data and fetches more, a refresh say, is not loading:
  /// it keeps its content, and never goes back to the skeleton.
  final bool loading;

  /// What to show until the content arrives: [NfSkeleton] shapes.
  final Widget skeleton;

  /// The content, built from the moment [loading] first turns false.
  final Widget child;

  @override
  State<NfSectionReveal> createState() => _NfSectionRevealState();
}

class _NfSectionRevealState extends State<NfSectionReveal>
    with TickerProviderStateMixin {
  // True from the first moment the content shows, and for good.
  late bool _revealed;

  // The fade, only while there is one: made when the loading ends and
  // disposed when the fade does. Its ticker goes with it, which is why this is
  // not a SingleTickerProviderStateMixin: that one keeps the ticker it made.
  AnimationController? _controller;
  Animation<double>? _fade;

  @override
  void initState() {
    super.initState();
    _revealed = !widget.loading;
  }

  @override
  void didUpdateWidget(NfSectionReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_revealed || widget.loading) return;
    _revealed = true;
    if (!NfMotion.reduced(context)) _fadeIn();
  }

  // Started here, in the build phase, and not after the frame: a ticker that
  // starts during a frame counts its time from that frame.
  void _fadeIn() {
    final motion = context.nf.motion;
    final controller = AnimationController(
      vsync: this,
      duration: motion.sectionFade,
    )..addStatusListener(_onFadeStatus);
    _controller = controller;
    _fade = controller.drive(CurveTween(curve: motion.standardCurve));
    controller.forward();
  }

  void _onFadeStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    setState(() {
      _controller!.dispose();
      _controller = null;
      _fade = null;
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_revealed) return widget.skeleton;
    // The same widget before, during and after the fade, so the content keeps
    // its state when the fade ends. The content is there for a screen reader
    // from the first frame, while it is still clear.
    return FadeTransition(
      opacity: _fade ?? kAlwaysCompleteAnimation,
      alwaysIncludeSemantics: true,
      child: widget.child,
    );
  }
}
