import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble, internal;
import 'package:flutter/gestures.dart'
    show
        DragGestureRecognizer,
        DragStartBehavior,
        HorizontalDragGestureRecognizer,
        VerticalDragGestureRecognizer;
import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show DeviceClass;
import '../kit/text/nf_own_way.dart' show NfOwnWay;
import '../tokens/nf_motion.dart' show NfMotion;
import '../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../tokens/nf_units.dart' show tvPx;
import 'nf_flat_overlays.dart' show NfFlatOverlays;

/// The key of the box that paints a surface: the part the kit's test probes
/// read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The key of the padding round the content of the TV panel: the panel's
/// padding, less a bleed at the start and the end when the content has one
/// (the title and the subtitle get the bleed back).
const ValueKey<String> _paddingKey = ValueKey<String>('nf.padding');

/// The key of a sheet's grabber.
const ValueKey<String> _grabberKey = ValueKey<String>('nf.grabber');

/// The widest a sheet gets, whatever the window: 640. A phone on its side has
/// a sheet of that width in the middle (EXR-08).
const double _sheetMaxWidth = 640;

/// How fast a drag toward the edge has to be, in dp a second, for the release
/// to close the surface whatever its progress.
const double _flingVelocity = 700;

/// How far a drag has to take a surface out, as a share of the way, for the
/// release to close it.
const double _closeProgress = 0.5;

/// How much of the room in a dialog its title and its subtitle, with the gap
/// under them, may take and stay put: half. A heading that needs more, a long
/// title at 200 % text on a phone held sideways, scrolls with the body (1C
/// Ruling 156).
const double _titleShare = 0.5;

/// The tallest a dialog gets that has a control at its end, whatever the
/// window: 640. It holds what somebody else draws, which may be of any length.
const double _windowMaxHeight = 640;

/// The key of the place a dialog's content holds, whether its title stays put
/// or scrolls with it, so the content keeps its state as that changes.
const ValueKey<String> _dialogBodyKey = ValueKey<String>('nf.dialogBody');

/// What a drag that closes a surface asks of its route when it is let go. It
/// completes with true when the route goes, and with false when it stays
/// because something refused: the surface comes back to rest.
typedef _CloseByDrag = Future<bool> Function();

/// A close that leaves the surface where it is, for a surface with no route to
/// ask.
Future<bool> _stays() => Future<bool>.value(false);

/// Makes a surface the scope of its route for a screen reader, which keeps to
/// it while it is open.
///
/// The surfaces put this outermost, so that the semantics node of a surface is
/// the route's, and its children are nodes of their own. The route's name is
/// said once (1C Ruling 158): a surface that draws its title names the route by
/// that heading ([_Title]), as Flutter's app bar does, and a popover, which
/// draws none, names it here with [name].
Widget _routeSemantics(Widget child, {String? name}) => Semantics(
  scopesRoute: true,
  namesRoute: name != null,
  label: name,
  explicitChildNodes: true,
  child: child,
);

/// How far a body's clip reaches past its box above and below it: what focus
/// needs there and no more, so scrolled content stays out of the title and the
/// padding (1C Ruling 132). Off a TV it is the focus ring, `NfSizes.ringGap`
/// and `ringWidth`, 5 dp; on a TV, where a control grows ×1.1 and shows no
/// ring, it is `NfSpacing.tvControlGap`. It is never more than [room], what the
/// surface has there.
double _focusReach(NfTokens tokens, double room) => math.min(
  room,
  tokens.device == DeviceClass.tv
      ? tokens.spacing.tvControlGap
      : tokens.sizes.ringGap + tokens.sizes.ringWidth,
);

/// [room] at the sides, and what focus needs above and below ([_focusReach]):
/// how far a body's clip reaches past its box, when [top] and [bottom] are what
/// the surface has there.
EdgeInsets _reachOf(
  NfTokens tokens,
  EdgeInsets room, {
  required double top,
  required double bottom,
}) => room.copyWith(
  top: _focusReach(tokens, top),
  bottom: _focusReach(tokens, bottom),
);

/// [child] kept [by] clear at its sides: what a bleed gives back to the parts of
/// a surface that are not content, its title. [child] itself when there is no
/// bleed.
Widget _inset(EdgeInsetsDirectional? by, Widget child) =>
    by == null ? child : Padding(padding: by.copyWith(bottom: 0), child: child);

/// Whether [bleed] takes the content to the surface's lower edge, through the
/// surface's [padding] below and what the system's bar covers there.
///
/// A list then isn't cut above that edge, and scrolls on to it. It keeps the end of
/// its last row clear itself, by the surface's padding and by the safe area that its
/// own media says then.
bool _isToEdge(EdgeInsetsDirectional bleed, EdgeInsetsDirectional padding) {
  assert(
    bleed.top == 0 &&
        (bleed.bottom == 0 || bleed.bottom == padding.bottom) &&
        bleed.start <= padding.start &&
        bleed.end <= padding.end,
    'a bleed is at the sides, no more than the padding, and below all of it or '
    'nothing',
  );
  return bleed.bottom > 0;
}

/// A surface's title, a heading in [style] and the primary text colour, which
/// names the route for a screen reader: the one node that says the title (1C
/// Ruling 158). It is the title of a route, so of the first level, as a page's.
class _Title extends StatelessWidget {
  const _Title(this.text, this.style, {this.maxLines});

  final String text;

  final TextStyle style;

  /// How many lines it takes at the most, its end cut then, or null for as many
  /// as it needs. A screen reader has it whole.
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final way = NfOwnWay.ofName(context, text);
    return Semantics(
      container: true,
      header: true,
      headingLevel: 1,
      namesRoute: true,
      child: Text(
        text,
        style: style.copyWith(color: context.nf.colors.text1),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        textDirection: way.textDirection,
        textAlign: way.textAlign,
      ),
    );
  }
}

/// The heading of a surface that has a control at its end which always stands,
/// the close button of a window: the [title] in [style], the [subtitle] under
/// it, and [end] beside them.
///
/// The control has the room it asks for, and the title what that leaves, two
/// lines of it at the most and one where the surface has little [room] for its
/// content. So the control is whole at every size of the text, and never under
/// the title. Where hardly a letter would fit beside it, the title is left to a
/// screen reader.
class _HeadingWithEnd extends StatelessWidget {
  const _HeadingWithEnd({
    required this.title,
    this.subtitle,
    required this.style,
    required this.room,
    required this.end,
  });

  final String? title;

  final String? subtitle;

  final TextStyle style;

  /// How high the surface can be, its heading included.
  final double room;

  final Widget end;

  /// How much of [room] a title of two lines takes at the most.
  static const double _share = 0.25;

  /// The least that is worth drawing of a title, in widths of its letters.
  static const double _least = 3;

  @override
  Widget build(BuildContext context) {
    final gap = context.nf.spacing.s8;
    final title = this.title;
    final subtitle = this.subtitle;
    final letters = MediaQuery.textScalerOf(context).scale(style.fontSize!);
    final twoLines = letters * (style.height ?? 1.2) * 2;
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, left) =>
                  title != null && left.maxWidth < letters * _least
                  ? Semantics(
                      container: true,
                      header: true,
                      headingLevel: 1,
                      namesRoute: true,
                      label: title,
                      child: const SizedBox(width: double.infinity, height: 1),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (title != null)
                          _Title(
                            title,
                            style,
                            maxLines: twoLines <= room * _share ? 2 : 1,
                          ),
                        if (subtitle != null) _Subtitle(subtitle),
                      ],
                    ),
            ),
          ),
          SizedBox(width: gap),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(0, box.maxWidth - gap),
            ),
            child: end,
          ),
        ],
      ),
    );
  }
}

/// A surface's subtitle, the line right under its title: the body style in
/// text-2, which every surface that draws one draws it in (Ruling 3C-23).
class _Subtitle extends StatelessWidget {
  const _Subtitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Text(
      text,
      style: tokens.typography.body.copyWith(color: tokens.colors.text2),
    );
  }
}

/// What a surface holds: the content of its builder, in a scroll view, so a
/// content taller than the room the surface has scrolls inside it.
///
/// The scroll view is not the primary one of the route, which a nested
/// scrollable of the content would also take. Its [padding] scrolls with the
/// content.
///
/// With [scrollable] false there is no scroll view: the content has the body's
/// box, a bounded one, inside [padding], and brings its own scroll view, a lazy
/// list say, which a scroll view of the body's would give an unbounded height
/// and so have to build whole (1C Ruling 153). The clip is the same.
///
/// A scroll view clips its content to its box when the content overflows it, and
/// a focused control shows outside its box: off a TV by the ring, 2 dp of gap
/// and 3 of ring, and on a TV by growing ×1.1, which for a stretched control is
/// more than the 12 dp `NfSpacing.tvControlGap` keeps between controls (one of
/// 312 dp grows 15.6 dp a side; a button alone keeps to 8). So a control at the edge of the box would lose
/// a part of its focus there. The clip reaches past the box by [reach]: at the
/// sides the room the surface has there, its own padding, and above and below
/// what focus needs and no more (`_focusReach`), so content that scrolls stays
/// out of the title and the padding (1C Ruling 132). Nothing is laid out
/// differently for it, and nothing paints outside the surface, because the
/// room ends at the surface.
class _Body extends StatelessWidget {
  const _Body({
    this.padding = EdgeInsets.zero,
    this.reach = EdgeInsets.zero,
    this.scrollable = true,
    required this.child,
  });

  final EdgeInsetsGeometry padding;

  final EdgeInsets reach;

  final bool scrollable;

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    clipper: _Reach(reach),
    child: scrollable
        ? SingleChildScrollView(
            primary: false,
            padding: padding,
            clipBehavior: Clip.none,
            child: child,
          )
        : Padding(padding: padding, child: child),
  );
}

/// The box of a scroll view and [reach] more on each side.
class _Reach extends CustomClipper<Rect> {
  const _Reach(this.reach);

  final EdgeInsets reach;

  @override
  Rect getClip(Size size) => reach.inflateRect(Offset.zero & size);

  @override
  bool shouldReclip(_Reach oldClipper) => oldClipper.reach != reach;
}

/// A hairline just inside the edge of a surface of the rounded shape [radius],
/// `NfSizes.hairline` wide, painted over the surface, the way the board draws an
/// inset shadow with no blur.
///
/// It is what is left of the shape once the shape is shrunk by [inset] and
/// moved by [shift]: with an [inset] of the hairline's width and no shift, a
/// ring round the shape; with no inset and a shift of the hairline's width
/// down, a crescent along the top that thins out round the corners.
class _InsetHairline extends CustomPainter {
  const _InsetHairline({
    required this.color,
    required this.radius,
    this.inset = 0,
    this.shift = Offset.zero,
  });

  final Color color;

  final BorderRadius radius;

  final double inset;

  final Offset shift;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = radius.toRRect(Offset.zero & size);
    final hole = outer.deflate(inset).shift(shift);
    // The shapes' overlap is not painted, and the clip keeps what the shift
    // leaves outside the surface off the canvas.
    final path = Path();
    path.fillType = PathFillType.evenOdd;
    path.addRRect(outer);
    path.addRRect(hole);
    canvas.save();
    canvas.clipRRect(outer);
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InsetHairline oldDelegate) =>
      color != oldDelegate.color ||
      radius != oldDelegate.radius ||
      inset != oldDelegate.inset ||
      shift != oldDelegate.shift;
}

/// The bottom sheet of a phone (FB-SHEET): `#101010`, rounded 28 at the top with
/// a hairline along it, a 36 × 4 grabber, then the [title] in the medium title
/// style, the [subtitle] right under it in the body style and text-2, and the
/// content: 12 dp under a title alone, and 16 under a subtitle, as the TV panel
/// has it (Ruling 3C-23).
///
/// It is as wide as the window, and 640 at most, centred. Its height is the
/// content's, and a content taller than the room scrolls inside it. With
/// [scrollable] false the content brings its own scroll view, and the sheet is
/// as tall as the room lets it be.
///
/// This constructor draws the sheet as it stands, as the gallery and a golden
/// do. The route that presents it (`showNfSheet`) uses [NfSheetSurface.routed],
/// which lets a drag down close it (1C Ruling 157).
///
/// The sheet pads its content by the bottom safe area, the home indicator say,
/// and leaves it out of the content's own media. The route puts the sheet above
/// the keyboard.
///
/// The content may [bleed] into the sheet's padding at its start and end, so
/// that something it draws inside itself, a menu row's glyph, lines up with the
/// title. With a bleed below it goes on to the sheet's lower edge ([_isToEdge]).
class NfSheetSurface extends StatelessWidget {
  /// A sheet that stands still: drawn on its own, with no route behind it.
  const NfSheetSurface({
    super.key,
    this.title,
    this.subtitle,
    this.end,
    this.bleed,
    this.scrollable = true,
    required this.child,
  }) : animationController = null,
       onClosing = null;

  /// The sheet of a route: a drag down on it moves [animationController], the
  /// route's own, so the scrim follows the finger, and a drag that stops short
  /// lets it back, as a side sheet's does (EXT-SIDESHEET). With Reduce Motion on
  /// the finger still moves the sheet, and a release fades it out where it is,
  /// or snaps it back. [onClosing] is called when the drag closes it, and says
  /// whether the sheet goes. A null controller is a sheet that cannot be
  /// dragged. For `NfOverlayRoute` (1C Ruling 157).
  @internal
  const NfSheetSurface.routed({
    super.key,
    this.title,
    this.subtitle,
    this.end,
    this.bleed,
    this.scrollable = true,
    required this.animationController,
    required this.onClosing,
    required this.child,
  });

  /// What the sheet is called, or null for none. It draws it, and a screen
  /// reader announces it as the name of the route.
  final String? title;

  /// A line under the title, in the body style and text-2, or null for none
  /// (Ruling 3C-23).
  final String? subtitle;

  /// A control at the end of the heading that always stands, the close button of
  /// a window, or null for none. It is no part of the content: nothing of that
  /// covers it or scrolls it away.
  final Widget? end;

  /// The controller a drag moves, or null for a sheet that cannot be dragged.
  @internal
  final AnimationController? animationController;

  /// Called when a drag has taken the sheet far enough out to close it. It
  /// completes with true when the sheet goes, and with false when it stays,
  /// which brings it back to rest. With none, the sheet always stays.
  @internal
  final Future<bool> Function()? onClosing;

  /// Whether the content sits in the sheet's scroll view. With false it has a
  /// bounded box and brings its own (1C Ruling 153).
  final bool scrollable;

  /// How far the content reaches into the sheet's 20 dp of padding at the start
  /// and at the end, or null for none. The title and the subtitle keep to the
  /// padding, which is the most there is. Below it is all of the padding or
  /// nothing ([_isToEdge]).
  final EdgeInsetsDirectional? bleed;

  /// The content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final padding = tokens.sizes.sheetPadding;
    final bleed = this.bleed ?? EdgeInsetsDirectional.zero;
    final toEdge = _isToEdge(bleed, padding);
    final grabber = tokens.sizes.grabber;
    final gap = tokens.spacing.s12;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final title = this.title;
    final subtitle = this.subtitle;
    final end = this.end;
    final headed = title != null || subtitle != null || end != null;
    // The room above the content: under the grabber 12, and so under a title
    // alone, and under a subtitle 16.
    final above = subtitle != null ? tokens.spacing.s16 : gap;
    final hairline = tokens.sizes.hairline;
    final radius = BorderRadius.vertical(
      top: Radius.circular(tokens.radii.sheet),
    );
    // The grabber, the heading and the content, in a sheet that can be [room]
    // high.
    Widget column(double room) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.symmetric(vertical: gap),
          child: Center(
            child: SizedBox(
              key: _grabberKey,
              width: grabber.width,
              height: grabber.height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.outline,
                  borderRadius: BorderRadius.all(
                    Radius.circular(grabber.height / 2),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (headed)
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: padding.start,
              end: padding.end,
              bottom: above,
            ),
            child: end == null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (title != null)
                        _Title(title, tokens.typography.titleM),
                      if (subtitle != null) _Subtitle(subtitle),
                    ],
                  )
                : _HeadingWithEnd(
                    title: title,
                    subtitle: subtitle,
                    style: tokens.typography.titleM,
                    room: room,
                    end: end,
                  ),
          ),
        Flexible(
          child: _Body(
            padding: padding.copyWith(
              start: padding.start - bleed.start,
              end: padding.end - bleed.end,
              bottom: toEdge ? 0 : padding.bottom + safeBottom,
            ),
            // The sides and the bottom are padding inside the box. A
            // control at the top of the content has its focus in the gap
            // above, and no more of it (1C Ruling 132).
            reach: EdgeInsets.zero.copyWith(top: _focusReach(tokens, above)),
            scrollable: scrollable,
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: !toEdge,
              child: child,
            ),
          ),
        ),
      ],
    );
    Widget sheet = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: colors.sheet,
        borderRadius: radius,
        boxShadow: NfFlatOverlays.over(context) ? null : tokens.elevation.sheet,
      ),
      child: CustomPaint(
        foregroundPainter: _InsetHairline(
          color: colors.hairline,
          radius: radius,
          shift: Offset(0, hairline),
        ),
        child: end == null
            ? column(double.infinity)
            : LayoutBuilder(builder: (context, box) => column(box.maxHeight)),
      ),
    );
    final controller = animationController;
    if (controller != null) {
      sheet = _EdgeDismiss(
        axis: Axis.vertical,
        controller: controller,
        onClosing: onClosing ?? _stays,
        child: sheet,
      );
    }
    return _routeSemantics(
      Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _sheetMaxWidth),
          child: sheet,
        ),
      ),
    );
  }
}

/// The dialog (FB-DIALOG): `#101010`, rounded 28 with a hairline round it, with
/// the [title] in the large title style above the content, and the [subtitle]
/// right under the title in the body style and text-2. It has no close button:
/// Esc, Back and the scrim close it, and the content brings the buttons of its
/// own.
///
/// It is [width] wide, 560 by default, or as wide as the room it has when that
/// is less. Its height is the content's, and a content taller than the room it
/// has scrolls inside it, the title staying put. A title has 16 dp under it,
/// and 12 on a TV, where the alert of FB-ALERT draws it so (Dialogs-TV); a
/// subtitle has 16 under it on every device, as the TV panel's has (Ruling
/// 3C-23).
///
/// When the room is short, the title and the subtitle scroll with the content:
/// a heading that, with the gap under it, would take more than half of the
/// room the dialog has inside its padding, as a long title does at 200 % text
/// on a phone held sideways (1C Ruling 156). The content keeps its state when
/// that changes, with a rotation or the keyboard.
///
/// With [scrollable] false the content brings its own scroll view, has the
/// room under the heading, which stays put, and the dialog is as tall as the
/// room lets it be (1C Ruling 153).
///
/// The content may [bleed] into the padding at its start and end: a decision
/// alert's buttons reach 4 dp into the end padding off a TV.
///
/// With a control at its [end] the heading never scrolls, and the dialog is 640
/// high at the most.
class NfDialogSurface extends StatelessWidget {
  const NfDialogSurface({
    super.key,
    this.title,
    this.subtitle,
    this.end,
    this.width,
    this.padding,
    this.bleed,
    this.scrollable = true,
    required this.child,
  });

  /// What the dialog is called, or null for none. It draws it, and a screen
  /// reader announces it as the name of the route.
  final String? title;

  /// A line under the title, in the body style and text-2, or null for none
  /// (Ruling 3C-23).
  final String? subtitle;

  /// A control at the end of the heading that always stands, the close button of
  /// a window, or null for none. It is no part of the content: nothing of that
  /// covers it or scrolls it away.
  final Widget? end;

  /// The width, or null for the dialog's own, 560.
  final double? width;

  /// The room between the edge and the content, or null for the dialog's own:
  /// 28 at the start, top and end and 24 at the bottom.
  final EdgeInsetsGeometry? padding;

  /// How far the content reaches into the padding at the start and at the end,
  /// or null for none. The title and the subtitle keep to the padding. Only the
  /// start and the end count, and the padding is the most there is.
  final EdgeInsetsDirectional? bleed;

  /// Whether the content sits in the dialog's scroll view. With false it has a
  /// bounded box and brings its own (1C Ruling 153).
  final bool scrollable;

  /// The content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final direction = Directionality.of(context);
    final title = this.title;
    final subtitle = this.subtitle;
    final end = this.end;
    // What lies under the heading: under a title alone 16 dp, and 12 on a TV;
    // under a subtitle 16, as the TV panel has it.
    final gap = subtitle == null && tokens.device == DeviceClass.tv
        ? tokens.spacing.s12
        : tokens.spacing.s16;
    final padding = this.padding ?? tokens.sizes.dialogPadding;
    final bleed = this.bleed ?? EdgeInsetsDirectional.zero;
    final bled = bleed != EdgeInsetsDirectional.zero;
    var room = padding.resolve(direction);
    assert(
      bleed.top == 0 &&
          bleed.bottom == 0 &&
          bleed.resolve(direction).left <= room.left &&
          bleed.resolve(direction).right <= room.right,
      'a bleed is at the sides, and no more than the padding',
    );
    // The content has the padding less the bleed at its sides, and the title
    // and the subtitle get the bleed back.
    if (bled) {
      final reach = bleed.resolve(direction);
      room = room.copyWith(
        left: room.left - reach.left,
        right: room.right - reach.right,
      );
    }
    final radius = BorderRadius.all(Radius.circular(tokens.radii.dialog));
    // The heading, in a dialog that has [height] inside its padding.
    Widget? headingIn(double height) => switch (end) {
      null when title == null && subtitle == null => null,
      null => _inset(
        bled ? bleed : null,
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) _Title(title, tokens.typography.titleL),
            if (subtitle != null) _Subtitle(subtitle),
          ],
        ),
      ),
      final end => _inset(
        bled ? bleed : null,
        _HeadingWithEnd(
          title: title,
          subtitle: subtitle,
          style: tokens.typography.titleL,
          room: height,
          end: end,
        ),
      ),
    };
    // The content, in a place of its own that it keeps whether the heading
    // stays put or scrolls with it.
    final content = KeyedSubtree(key: _dialogBodyKey, child: child);
    // The column: the heading and its gap, then the body; with [scrolls] the
    // heading and its gap are in the body, ahead of the content.
    Widget column(Widget? heading, {required bool scrolls}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (heading != null && !scrolls) ...[heading, SizedBox(height: gap)],
        Flexible(
          child: _Body(
            reach: _reachOf(
              tokens,
              room,
              top: heading == null || scrolls ? room.top : gap,
              bottom: room.bottom,
            ),
            scrollable: scrollable,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (heading != null && scrolls) ...[
                  heading,
                  SizedBox(height: gap),
                ],
                // The content alone fills what the body has when it brings
                // its own scroll view.
                if (scrollable) content else Flexible(child: content),
              ],
            ),
          ),
        ),
      ],
    );
    // Only a heading that the content's scroll view can carry ever scrolls, and
    // none with a control that always stands.
    final heading = headingIn(double.infinity);
    final Widget inner = end != null
        ? LayoutBuilder(
            builder: (context, box) =>
                column(headingIn(box.maxHeight), scrolls: false),
          )
        : heading == null || !scrollable
        ? column(heading, scrolls: false)
        : LayoutBuilder(
            builder: (context, box) => column(
              heading,
              scrolls: _headingIsTall(
                context,
                tokens,
                title: title,
                subtitle: subtitle,
                width: box.maxWidth - (bled ? bleed.horizontal : 0),
                height: box.maxHeight,
                gap: gap,
              ),
            ),
          );
    final dialog = SizedBox(
      width: width ?? tokens.sizes.dialogWidth,
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(
          color: tokens.colors.sheet,
          borderRadius: radius,
          boxShadow: NfFlatOverlays.over(context)
              ? null
              : tokens.elevation.dialog,
        ),
        child: CustomPaint(
          foregroundPainter: _InsetHairline(
            color: tokens.colors.hairline,
            radius: radius,
            inset: tokens.sizes.hairline,
          ),
          child: Padding(padding: bled ? room : padding, child: inner),
        ),
      ),
    );
    return _routeSemantics(
      end == null
          ? dialog
          : ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _windowMaxHeight),
              child: dialog,
            ),
    );
  }

  /// Whether the heading, [title] and [subtitle] each set [width] wide in its
  /// style, takes with [gap] more than half of [height], the room the dialog
  /// has inside its padding (1C Ruling 156).
  static bool _headingIsTall(
    BuildContext context,
    NfTokens tokens, {
    required String? title,
    required String? subtitle,
    required double width,
    required double height,
    required double gap,
  }) {
    if (!height.isFinite || !width.isFinite || width <= 0) return false;
    final typography = tokens.typography;
    var tall = gap;
    for (final (text, style, isName) in [
      if (title != null) (title, typography.titleL, true),
      if (subtitle != null) (subtitle, typography.body, false),
    ]) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: NfOwnWay.directionOf(context, text, isName: isName),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: width);
      tall += painter.height;
      painter.dispose();
    }
    return tall > height * _titleShare;
  }
}

/// The side sheet of a tablet or a desktop (EXT-SIDESHEET): 400 wide, or
/// [width], and as high as the window, at its end edge, `#101010` and square, with
/// neither a line nor a shadow at its edge, as every panel at the side is. The
/// [title] is in the medium title style, the [subtitle] right under it in the body
/// style and text-2, and the content 16 dp under them (Ruling 3C-23).
///
/// This constructor draws the sheet as it stands, as the gallery and a golden
/// do. The route that presents it (`showNfSideSheet`) uses
/// [NfSideSheetSurface.routed], which lets a drag toward the end edge close it
/// (1C Ruling 157).
///
/// The sheet pads its content by the safe area at the top, below and at its end
/// side, the status bar say or the notch of a phone held sideways, and leaves them
/// out of the content's own media. What is at the end side is added to the width. A
/// content taller than the room scrolls inside it; with [scrollable] false the
/// content brings its own scroll view (1C Ruling 153). The content may [bleed] into
/// the padding at its start and end, and below ([_isToEdge]).
class NfSideSheetSurface extends StatelessWidget {
  /// A side sheet that stands still: drawn on its own, with no route behind it.
  const NfSideSheetSurface({
    super.key,
    this.title,
    this.subtitle,
    this.width,
    this.bleed,
    this.scrollable = true,
    required this.child,
  }) : animationController = null,
       onClosing = null;

  /// The side sheet of a route: a drag toward the end edge moves
  /// [animationController], the route's own, and closes it, and a drag that
  /// stops short lets it back, as a sheet's does. [onClosing] is called when
  /// the drag closes it, and says whether the sheet goes. A null controller is
  /// a sheet that cannot be dragged. For `NfOverlayRoute` (1C Ruling 157).
  @internal
  const NfSideSheetSurface.routed({
    super.key,
    this.title,
    this.subtitle,
    this.width,
    this.bleed,
    this.scrollable = true,
    required this.animationController,
    required this.onClosing,
    required this.child,
  });

  /// What the sheet is called, or null for none. It draws it, and a screen
  /// reader announces it as the name of the route.
  final String? title;

  /// A line under the title, in the body style and text-2, or null for none
  /// (Ruling 3C-23).
  final String? subtitle;

  /// How wide the sheet is, or null for `NfSizes.sideSheetWidth`, 400. It is
  /// never wider than its room.
  final double? width;

  /// How far the content reaches into the sheet's 20 dp of padding at the start
  /// and at the end, or null for none. The title and the subtitle keep to the
  /// padding, which is the most there is. Below it is all of the padding or
  /// nothing ([_isToEdge]).
  final EdgeInsetsDirectional? bleed;

  /// The controller a drag moves, or null for a sheet that cannot be dragged.
  @internal
  final AnimationController? animationController;

  /// Called when a drag has taken the sheet far enough out to close it. It
  /// completes with true when the sheet goes, and with false when it stays,
  /// which brings it back to rest. With none, the sheet always stays.
  @internal
  final Future<bool> Function()? onClosing;

  /// Whether the content sits in the sheet's scroll view. With false it has a
  /// bounded box and brings its own (1C Ruling 153).
  final bool scrollable;

  /// The content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final safe = MediaQuery.paddingOf(context);
    final direction = Directionality.of(context);
    final safeEnd = direction == TextDirection.ltr ? safe.right : safe.left;
    final title = this.title;
    final subtitle = this.subtitle;
    final headed = title != null || subtitle != null;
    final gap = tokens.spacing.s16;
    final padding = tokens.sizes.sidePanelPadding;
    final bleed = this.bleed ?? EdgeInsetsDirectional.zero;
    final toEdge = _isToEdge(bleed, padding);
    // The content has the padding less the bleed at its sides, and the title
    // and the subtitle get the bleed back.
    final by = bleed == EdgeInsetsDirectional.zero ? null : bleed;
    final inner = padding.copyWith(
      start: padding.start - bleed.start,
      top: padding.top + safe.top,
      end: padding.end - bleed.end + safeEnd,
      bottom: toEdge ? 0 : padding.bottom + safe.bottom,
    );
    final room = inner.resolve(direction);
    Widget sheet = SizedBox(
      width: (width ?? tokens.sizes.sideSheetWidth) + safeEnd,
      height: double.infinity,
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(color: tokens.colors.sheet),
        child: Padding(
          padding: inner,
          child: MediaQuery.removePadding(
            context: context,
            removeLeft: true,
            removeTop: true,
            removeRight: true,
            removeBottom: !toEdge,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null)
                  _inset(by, _Title(title, tokens.typography.titleM)),
                if (subtitle != null) _inset(by, _Subtitle(subtitle)),
                if (headed) SizedBox(height: gap),
                Expanded(
                  child: _Body(
                    reach: _reachOf(
                      tokens,
                      room,
                      top: headed ? gap : room.top,
                      bottom: room.bottom,
                    ),
                    scrollable: scrollable,
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final controller = animationController;
    if (controller != null) {
      sheet = _EdgeDismiss(
        axis: Axis.horizontal,
        controller: controller,
        onClosing: onClosing ?? _stays,
        child: sheet,
      );
    }
    return _routeSemantics(sheet);
  }
}

/// Lets a drag along [axis] take [child] out toward its edge, and closes the
/// route on release when it is far enough out or fast enough: down for a sheet,
/// toward the end edge for a side sheet (the right in left-to-right text and the
/// left in right-to-left text).
///
/// The drag moves the route's [controller], which slides the surface and fades
/// the scrim with it, so the surface is where the finger is. On release it
/// closes through [onClosing], and when that says the route stays, or the drag
/// falls short, the controller runs back to rest on `standardCurve`. (A drag
/// that is cancelled once it has begun ends like one that is let go.)
///
/// A drag begins only past the touch slop, even with nothing else in the arena
/// to win against, so a finger that shakes as it taps leaves the surface where
/// it is; once it begins it takes the way it came from the pointer's down, so
/// the surface does not lag the finger by the slop (1C-17 review).
///
/// Under Reduce Motion nothing may slide, but a drag is the person's own move,
/// not decoration, so the finger still carries the surface: the widget moves
/// it itself by the drag, which leaves the controller, and so the scrim, where
/// they are. A release that closes leaves the surface where it is and the
/// route fades it out; one that does not snaps it back.
class _EdgeDismiss extends StatefulWidget {
  const _EdgeDismiss({
    required this.axis,
    required this.controller,
    required this.onClosing,
    required this.child,
  });

  final Axis axis;

  final AnimationController controller;

  final _CloseByDrag onClosing;

  final Widget child;

  @override
  State<_EdgeDismiss> createState() => _EdgeDismissState();
}

class _EdgeDismissState extends State<_EdgeDismiss> {
  /// The direction the text runs in, which says where the end edge is.
  TextDirection _direction = TextDirection.ltr;

  /// Whether the drag in progress is carried by [_extent] and not by the
  /// controller: Reduce Motion was on when it began.
  bool _carried = false;

  /// How far a drag has taken the surface out under Reduce Motion, as a share
  /// of its own size: 0 at rest and 1 gone. It is 0 otherwise.
  double _extent = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _direction = Directionality.of(context);
  }

  /// The way out along the axis: down is positive, and so is the end edge's
  /// side of the window.
  double get _out => widget.axis == Axis.vertical
      ? 1.0
      : (_direction == TextDirection.ltr ? 1.0 : -1.0);

  /// How long the surface is along the axis.
  double get _length {
    final size = context.size;
    final length = widget.axis == Axis.vertical ? size?.height : size?.width;
    return math.max(1.0, length ?? 1.0);
  }

  /// Whether the surface is already leaving: a pop cuts off a drag in progress
  /// (the navigator cancels the pointers), and the end of that drag does not
  /// bring the surface back.
  bool get _leaving => widget.controller.status == AnimationStatus.reverse;

  void _start(DragStartDetails details) {
    // Read as the drag starts: iOS's Reduce Motion alone notifies nobody.
    _carried = NfMotion.reduced(context);
  }

  void _update(DragUpdateDetails details) {
    final share = _out * details.primaryDelta! / _length;
    if (_carried) {
      setState(() => _extent = clampDouble(_extent + share, 0, 1));
    } else {
      widget.controller.value -= share;
    }
  }

  void _end(DragEndDetails details) {
    if (_leaving) return;
    final velocity = _out * (details.primaryVelocity ?? 0);
    final progress = _carried ? 1 - _extent : widget.controller.value;
    if (velocity > _flingVelocity || progress < _closeProgress) {
      _close();
    } else {
      _springBack();
    }
  }

  /// Asks the route to close, and lets the surface back when it stays.
  Future<void> _close() async {
    final goes = await widget.onClosing();
    if (!goes && mounted) _springBack();
  }

  /// Brings the surface back to rest: on `standardCurve` over the share of the
  /// standard time that is left to go, or at once under Reduce Motion.
  void _springBack() {
    if (_extent != 0) setState(() => _extent = 0);
    final controller = widget.controller;
    final motion = context.nf.motion;
    controller.animateTo(
      1,
      duration: motion.standard * (1 - controller.value),
      curve: motion.standardCurve,
    );
  }

  /// Sets [recognizer] up as the drag of this surface.
  void _configure(DragGestureRecognizer recognizer) {
    recognizer
      ..onlyAcceptDragOnThreshold = true
      ..dragStartBehavior = DragStartBehavior.down
      ..onStart = _start
      ..onUpdate = _update
      ..onEnd = _end;
  }

  @override
  Widget build(BuildContext context) {
    final vertical = widget.axis == Axis.vertical;
    return RawGestureDetector(
      // The drag is for a finger. A screen reader would find scroll actions on
      // the surface, and a scroll toward the end edge would close it.
      excludeFromSemantics: true,
      gestures: <Type, GestureRecognizerFactory>{
        if (vertical)
          VerticalDragGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                VerticalDragGestureRecognizer
              >(
                () => VerticalDragGestureRecognizer(debugOwner: this),
                _configure,
              )
        else
          HorizontalDragGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                HorizontalDragGestureRecognizer
              >(
                () => HorizontalDragGestureRecognizer(debugOwner: this),
                _configure,
              ),
      },
      // There whether or not Reduce Motion carries a drag, so that turning it
      // on or off leaves the tree, and what is in it, as it is.
      child: FractionalTranslation(
        translation: vertical ? Offset(0, _extent) : Offset(_out * _extent, 0),
        child: widget.child,
      ),
    );
  }
}

/// The side panel of a TV (FB-SIDE-PANEL): 360 dp wide and as high as the
/// window, at its end edge, `#101010`, square, with the [title] in the large
/// title style, a [subtitle] under it in the body style and text-2, and the
/// content below, 16 dp under them. As every panel at the side it has neither a line
/// nor a shadow at its edge.
///
/// Its padding is 24 at the start and end, 28 at the top and 24 at the bottom.
/// The content may [bleed] into it at the start and the end, so that something
/// it draws inside itself, a menu row's glyph, lines up with the title, and below
/// ([_isToEdge]). It cannot be dragged: a remote has Back. A content taller than the room
/// scrolls inside it; with [scrollable] false the content brings its own scroll
/// view, a lazy list of providers say (1C Ruling 153).
class NfTvPanelSurface extends StatelessWidget {
  const NfTvPanelSurface({
    super.key,
    this.title,
    this.subtitle,
    this.end,
    this.bleed,
    this.scrollable = true,
    required this.child,
  });

  /// What the panel is called, or null for none. It draws it, and a screen
  /// reader announces it as the name of the route.
  final String? title;

  /// A line under the title, in the body style and text-2, or null for none.
  final String? subtitle;

  /// A control at the end of the heading that always stands, the close button of
  /// a window, or null for none. It is no part of the content: nothing of that
  /// covers it or scrolls it away.
  final Widget? end;

  /// How far the content reaches into the panel's 24 dp of padding at the start
  /// and at the end, or null for none. The title and the subtitle keep to the
  /// padding, which is the most there is. Below it is all of the padding or
  /// nothing ([_isToEdge]).
  final EdgeInsetsDirectional? bleed;

  /// Whether the content sits in the panel's scroll view. With false it has a
  /// bounded box and brings its own (1C Ruling 153).
  final bool scrollable;

  /// The content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final title = this.title;
    final subtitle = this.subtitle;
    final end = this.end;
    final headed = title != null || subtitle != null || end != null;
    final gap = tokens.spacing.s16;
    final whole = tokens.sizes.tvPanelPadding;
    final bleed = this.bleed ?? EdgeInsetsDirectional.zero;
    final bled = bleed != EdgeInsetsDirectional.zero;
    final toEdge = _isToEdge(bleed, whole);
    // The content has the padding less the bleed at its sides, and the title
    // and the subtitle get the bleed back.
    final padding = bled
        ? whole.copyWith(
            start: whole.start - bleed.start,
            end: whole.end - bleed.end,
            bottom: toEdge ? 0 : null,
          )
        : whole;
    final room = padding.resolve(Directionality.of(context));
    final by = bled ? bleed : null;
    return _routeSemantics(
      SizedBox(
        width: tokens.sizes.tvPanelWidth,
        height: double.infinity,
        child: DecoratedBox(
          key: _surfaceKey,
          decoration: BoxDecoration(color: tokens.colors.sheet),
          child: Padding(
            key: _paddingKey,
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (end != null)
                  _inset(
                    by,
                    _HeadingWithEnd(
                      title: title,
                      subtitle: subtitle,
                      style: tokens.typography.titleL,
                      room: MediaQuery.sizeOf(context).height,
                      end: end,
                    ),
                  )
                else ...[
                  if (title != null)
                    _inset(by, _Title(title, tokens.typography.titleL)),
                  if (subtitle != null) _inset(by, _Subtitle(subtitle)),
                ],
                if (headed) SizedBox(height: gap),
                Expanded(
                  child: _Body(
                    reach: _reachOf(
                      tokens,
                      room,
                      top: headed ? gap : room.top,
                      bottom: room.bottom,
                    ),
                    scrollable: scrollable,
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The popover (KC-MENUS): `#101010`, rounded 16, a hairline and a shadow, with
/// the content inside a padding that is concentric with a menu row's corner
/// (rows are rounded 10). It is [width] wide, 248 by default, and its height is
/// the content's. A content taller than the room scrolls inside the padding,
/// which stays where it is, and nothing is painted outside the popover. With
/// [scrollable] false the content brings its own scroll view (1C Ruling 153).
///
/// The content may [bleed] into the padding at its start and end, as a picker's
/// list does, whose scroll thumb is there, beside its rows.
///
/// The route puts it at its anchor.
class NfPopoverSurface extends StatelessWidget {
  const NfPopoverSurface({
    super.key,
    this.title,
    this.width,
    this.bleed,
    this.scrollable = true,
    required this.child,
  });

  /// What the popover is called for a screen reader, which announces it as the
  /// name of the route, or null for none. It is never drawn.
  final String? title;

  /// The width, or null for a menu's own, 248.
  final double? width;

  /// How far the content reaches into the padding at the start and at the end,
  /// or null for none. The 5 dp inside the hairline are the most there is, and
  /// only the start and the end count.
  final EdgeInsetsDirectional? bleed;

  /// Whether the content sits in the popover's scroll view. With false it has a
  /// bounded box and brings its own (1C Ruling 153).
  final bool scrollable;

  /// The content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final inset = tokens.radii.popover - tokens.radii.popoverRow;
    final hairline = tokens.sizes.hairline;
    final room = EdgeInsets.all(inset - hairline);
    final bleed = (this.bleed ?? EdgeInsetsDirectional.zero).resolve(
      Directionality.of(context),
    );
    assert(
      bleed.top == 0 &&
          bleed.bottom == 0 &&
          bleed.left <= room.left &&
          bleed.right <= room.right,
      'a bleed is at the sides, and no more than the padding',
    );
    // The popover draws no title: its name is said here (1C Ruling 158).
    return _routeSemantics(
      name: title,
      SizedBox(
        width: width ?? tokens.sizes.menuWidth,
        child: DecoratedBox(
          key: _surfaceKey,
          decoration: BoxDecoration(
            color: tokens.colors.sheet,
            borderRadius: BorderRadius.all(
              Radius.circular(tokens.radii.popover),
            ),
            border: Border.all(color: tokens.colors.hairline, width: hairline),
            boxShadow: NfFlatOverlays.over(context)
                ? null
                : tokens.elevation.popover,
          ),
          // The padding is outside the scroll view, so the scroll view's box
          // is the content's and its clip stays inside the hairline: the room
          // there is what focus needs (1C Ruling 132).
          child: Padding(
            padding: EdgeInsets.all(inset) - bleed,
            child: _Body(
              reach: _reachOf(
                tokens,
                room - bleed,
                top: room.top,
                bottom: room.bottom,
              ),
              scrollable: scrollable,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A surface over the whole window (the TV's extension windows): the page
/// colour, `#000000`, with no scrim, and nothing of its own unless it is given
/// a [title] or a control for its [end].
///
/// Those stand in a line along the top, clear of the system's bars and inside
/// the page's gutters, and the content has all the room under it. The content
/// keeps clear of the gutters itself, for a page of the web goes to the edges,
/// and of the bar at the bottom.
class NfFullScreenSurface extends StatelessWidget {
  const NfFullScreenSurface({
    super.key,
    this.title,
    this.end,
    required this.child,
  });

  /// What the surface is called, or null for none. It draws it, and a screen
  /// reader announces it as the name of the route.
  final String? title;

  /// A control at the end of the heading that always stands, the close button of
  /// a window, or null for none. It is no part of the content: nothing of that
  /// covers it or scrolls it away.
  final Widget? end;

  /// The content, which fills the window, or what the line along the top leaves
  /// of it.
  final Widget child;

  @override
  Widget build(BuildContext context) => _routeSemantics(
    SizedBox.expand(
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(color: context.nf.colors.base),
        child: title == null && end == null ? child : _headed(context),
      ),
    ),
  );

  Widget _headed(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final title = this.title;
    final end = this.end;
    final style = tokens.device == DeviceClass.phone
        ? tokens.typography.titleM
        : tokens.typography.titleL;
    final tv = tokens.device == DeviceClass.tv;
    final gap = tv ? spacing.s16 : spacing.s8;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: spacing.gutter,
              end: spacing.gutter,
              // A TV may cut 27 dp off its edge.
              top: tv ? tvPx(54) : spacing.s8,
              bottom: gap,
            ),
            child: end == null
                ? _Title(title!, style)
                : _HeadingWithEnd(
                    title: title,
                    style: style,
                    room: MediaQuery.sizeOf(context).height,
                    end: end,
                  ),
          ),
          Expanded(
            child: _Body(
              scrollable: false,
              reach: EdgeInsets.zero.copyWith(top: _focusReach(tokens, gap)),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
