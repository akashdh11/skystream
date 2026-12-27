import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show
        ValueChanged,
        ValueGetter,
        VoidCallback,
        clampDouble,
        immutable,
        internal;
import 'package:material_ui/material_ui.dart' show Theme;
import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show DeviceClass;
import '../kit/controls/nf_button.dart'
    show NfButton, NfButtonSize, NfButtonStyle;
import '../kit/icons/nf_icons.dart' show NfIcons;
import '../kit/interaction/nf_touch_target.dart' show NfTouchTarget;
import '../kit/text/nf_label_width.dart' show nfLabelWidthOf, nfTextHeightOf;
import '../kit/text/nf_own_way.dart' show NfOwnWay;
import '../tokens/nf_motion.dart' show NfMotion;
import '../tokens/nf_spacing.dart' show NfSpacing;
import '../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../tokens/nf_units.dart' show tvPx;
import 'nf_flat_overlays.dart' show NfFlatOverlays;

/// The key of the card that a toast is: the part the kit's tests read
/// (`surfaceColor`, `getRect`).
const ValueKey<String> _cardKey = ValueKey<String>('nf.toast');

/// The key of the disc behind a toast's glyph.
const ValueKey<String> _discKey = ValueKey<String>('nf.toastDisc');

/// The key of the padding round a toast's content.
const ValueKey<String> _paddingKey = ValueKey<String>('nf.toastPadding');

/// How long a toast that is info or success stays (FB-TOAST): 3 s.
const Duration _plainDwell = Duration(seconds: 3);

/// How long an error toast stays: 4 s.
const Duration _errorDwell = Duration(seconds: 4);

/// How long a toast with an action stays, whatever its kind: 6 s, because
/// somebody has to reach for the action.
const Duration _actionDwell = Duration(seconds: 6);

/// The gap between a toast's title and its message: the board's 2 px.
const double _lineGap = 2;

/// How far the action lies into the padding at the end of the card: the board's
/// margin of -8 px.
const double _actionBleed = 8;

/// What sets the action off from the text, besides the gap between the parts of
/// the card: the board's margin of 4 px.
const double _actionSetOff = 4;

/// The share of the window's height that the lines of a toast take at the most
/// in large text, however much room there is: what an error of a hundred words
/// runs into.
const double _linesShare = 0.6;

/// How many lines a title may take in large text.
const int _largeTitleLines = 2;

/// The share of the height that a bottom clearance may take before a phone's
/// toast goes to the top: 60 % (FB-TOAST-PLACEMENT).
const double _roomShare = 0.6;

/// What a toast is about, which picks the disc and the glyph it wears
/// (FB-TOAST). A toast is never accent-filled.
enum NfToastKind {
  /// Something to know: a `#232323` disc and a glyph in the primary text
  /// colour.
  info,

  /// Something worked: the disc is the success green at 14 %, and the glyph
  /// is that green.
  success,

  /// Something failed: the disc is the danger red at 14 %, and the glyph is
  /// the error glyph colour. It stays a second longer than the others.
  error,
}

/// The one action a toast can carry, such as Undo (FB-TOAST).
///
/// The action is for a pointer or a finger: the toast takes no focus, so a
/// keyboard or a remote cannot reach it, and a TV drops it. A screen reader
/// still finds it, and while one is on the toast stays until the action is
/// used or the toast is dismissed, which a screen reader can always do, except
/// on a TV, where no action is drawn to wait for (1C Rulings 154 and 159).
/// Pressing it calls [onPressed] and then dismisses the toast.
///
/// ## Never the only way
///
/// A toast's action is a shortcut, never the only way to do what it does:
/// every action a toast offers must also be reachable from the screen that
/// raised it, Undo of a removal say from the screen's own control, so a
/// keyboard or a remote, which never reach the toast, loses nothing (1C Ruling
/// 155; WCAG 2.1.1). The toast stays out of the focus order, and no key reaches
/// its action.
@immutable
class NfToastAction {
  const NfToastAction({required this.label, required this.onPressed});

  /// What the action says. The kit holds no strings, so it is a parameter.
  final String label;

  /// Called when the action is pressed.
  final VoidCallback onPressed;
}

/// A brief message for the person: "Cache cleared", "Download finished"
/// (FB-TOAST). `NfToasts.show` takes one, and `NfToastHost` draws it.
@immutable
class NfToast {
  /// A toast that says [message], under [title] when there is one.
  const NfToast(
    this.message, {
    this.title,
    this.kind = NfToastKind.info,
    this.action,
    this.duration,
    this.icon,
    this.waits = false,
  });

  /// What the toast says. It takes two lines at most, then an ellipsis, and in
  /// large text as many as it needs.
  final String message;

  /// A line above the message, or null for none. It takes one line, two in
  /// large text.
  final String? title;

  /// What the toast is about, which picks its disc and its glyph.
  final NfToastKind kind;

  /// An action beside the message, or null for none.
  final NfToastAction? action;

  /// How long the toast stays, or null for the usual: [effectiveDuration].
  final Duration? duration;

  /// A glyph to draw in place of the one the [kind] picks, such as an
  /// extension's own.
  final IconData? icon;

  /// Whether the toast is news that has to be seen: it stands in line for as
  /// long as the host draws nothing, behind the player say, and gets all of its
  /// time once the host draws again. Any other toast runs out unseen, because
  /// by then it is about something long past.
  final bool waits;

  /// How long the toast stays: [duration] when it is given, else 6 s with an
  /// [action], else 4 s for an error and 3 s for any other kind.
  ///
  /// The time counts from the moment the toast starts to enter, and a pointer
  /// over it holds it (`NfToastController`). A toast with an [action] has no
  /// time while a screen reader is on, except on a TV, which draws no action:
  /// it stays until it is used or dismissed (1C Rulings 154 and 159).
  Duration get effectiveDuration =>
      duration ??
      (action != null
          ? _actionDwell
          : kind == NfToastKind.error
          ? _errorDwell
          : _plainDwell);
}

/// The edges that other parts of the screen own, which a toast keeps clear of
/// (FB-TOAST-PLACEMENT): the floating pill of a phone at the [bottom], a bottom
/// sheet above the keyboard, a TV's header at the [top], a TV's open panel at the
/// [end].
///
/// Each is a distance in dp from the window's own edge, so it counts the safe
/// inset: a pill that stands on an inset of 24 and is 60 high owns the bottom
/// 84 dp. Zero is an edge that nothing owns.
@immutable
class NfToastClearances {
  const NfToastClearances({
    this.bottom = 0,
    this.top = 0,
    this.end = 0,
    this.aboveKeyboard = 0,
  });

  /// No edge is owned.
  static const NfToastClearances none = NfToastClearances();

  /// How far up from the bottom edge the owner of that edge reaches.
  final double bottom;

  /// How far up from the top of the keyboard the owner of the bottom edge
  /// reaches, where that owner lies above the keyboard: a bottom sheet, which
  /// its route puts there (1C Ruling 147).
  ///
  /// The keyboard is not in it. The placement adds the keyboard as it is, on
  /// every frame, so that a keyboard that is rising never pushes a toast onto
  /// the sheet. With no keyboard it is the same as [bottom].
  final double aboveKeyboard;

  /// How far down from the top edge the owner of that edge reaches.
  final double top;

  /// How far in from the end edge (the right in left-to-right text, the left
  /// in right-to-left) the owner of that edge reaches.
  final double end;

  @override
  bool operator ==(Object other) =>
      other is NfToastClearances &&
      other.bottom == bottom &&
      other.top == top &&
      other.end == end &&
      other.aboveKeyboard == aboveKeyboard;

  @override
  int get hashCode => Object.hash(bottom, top, end, aboveKeyboard);
}

/// Where a toast sits (FB-TOAST-PLACEMENT).
///
/// - **Phone:** bottom-centre, 12 dp above the bottom clearance or the keyboard,
///   whichever is higher, and 16 dp above the safe inset when there is neither,
///   or when that is higher: the toast is never inside the inset. A bottom
///   clearance that takes more than 60 % of the height leaves no room above it,
///   and the toast goes to the top instead, 8 dp under the status bar.
/// - **Tablet and desktop:** bottom-centre, 32 dp up; higher when a clearance
///   or the keyboard reaches higher than that. The toast is centred in the room
///   that an end clearance leaves, as beside an open side sheet.
/// - **Phone, tablet and desktop** alike, wherever the bottom placement would
///   start higher than 8 dp under the status bar, as above a tall sheet with
///   the keyboard up, or in a short window, the toast takes the top placement,
///   8 dp under the status bar, and never lands on it (1C-19 review).
/// - **TV:** bottom-end, 48 dp in and 28 dp up (the board's 96 and 56 px), 24 dp
///   beyond an end clearance, as beside an open panel, and 12 dp above a bottom
///   clearance or the keyboard. While the focused control overlaps that place,
///   it moves to the top-end, 28 dp down or 8 dp below a top clearance, so it
///   never covers what the person is on.
///
/// The card is always inside the window, whatever the clearances. The end is the
/// right in left-to-right text and the left in right-to-left text.
abstract final class NfToastPlacement {
  /// The box of a toast of size [toast] in a layer of size [area], in the
  /// layer's own coordinates.
  ///
  /// [padding] is the safe inset and [viewInsets] the keyboard, as the media
  /// query reports them. [clearances] are the edges others own. [focusedRect],
  /// in the layer's coordinates, is the box of the control that has focus, or
  /// null for none; only a TV looks at it. [direction] says where the end is.
  static Rect resolve({
    required DeviceClass device,
    required Size area,
    required EdgeInsets padding,
    required EdgeInsets viewInsets,
    required NfToastClearances clearances,
    required Size toast,
    required TextDirection direction,
    Rect? focusedRect,
  }) {
    final space = NfSpacing.forDevice(device);
    final lift = _lift(viewInsets, clearances);
    // Where the top placement starts: 8 dp under the status bar.
    final top = padding.top + space.s8;
    switch (device) {
      case DeviceClass.phone:
        final dx = (area.width - toast.width) / 2;
        final atTop = Rect.fromLTWH(dx, top, toast.width, toast.height);
        // A sheet's share is its own: the keyboard under it is no clearance.
        if (math.max(clearances.bottom, clearances.aboveKeyboard) >
            area.height * _roomShare) {
          return _inside(atTop, area);
        }
        final y =
            area.height - _above(device, padding, lift, space) - toast.height;
        // A tall sheet with the keyboard up leaves no room above them.
        if (y < top) return _inside(atTop, area);
        return _inside(Rect.fromLTWH(dx, y, toast.width, toast.height), area);
      case DeviceClass.tablet || DeviceClass.desktop:
        // The room is what the end clearance leaves: at the left in
        // left-to-right text, and at the right in right-to-left text.
        final (roomStart, roomEnd) = direction == TextDirection.ltr
            ? (0.0, area.width - clearances.end)
            : (clearances.end, area.width);
        final y =
            area.height - _above(device, padding, lift, space) - toast.height;
        return _inside(
          Rect.fromLTWH(
            (roomStart + roomEnd - toast.width) / 2,
            // A short window, with the keyboard up, has no room above it.
            y < top ? top : y,
            toast.width,
            toast.height,
          ),
          area,
        );
      case DeviceClass.tv:
        // The board's px halved: 96 in from the end edge, 56 up from the
        // bottom edge, and clear of whatever else owns an edge by 48 beside it,
        // 24 above it and 16 below it.
        final inset = tvPx(96);
        final end = clearances.end > 0
            ? math.max(inset, clearances.end + tvPx(48))
            : inset;
        final left = direction == TextDirection.ltr
            ? area.width - end - toast.width
            : end;
        final up = tvPx(56);
        final bottom = lift > 0 ? math.max(up, lift + tvPx(24)) : up;
        final slot = Rect.fromLTWH(
          left,
          area.height - bottom - toast.height,
          toast.width,
          toast.height,
        );
        if (focusedRect == null || !slot.overlaps(focusedRect)) {
          return _inside(slot, area);
        }
        final top = clearances.top > 0
            ? math.max(up, clearances.top + tvPx(16))
            : up;
        return _inside(
          Rect.fromLTWH(left, top, toast.width, toast.height),
          area,
        );
    }
  }

  /// How high a card is that says all of [toast], which has a message alone, in a
  /// host [width] wide off a TV: with as many lines as it needs in large text, and
  /// two at most else. Its host may give it less.
  static double heightOf(
    BuildContext context,
    NfToast toast, {
    required double width,
  }) {
    assert(toast.title == null && toast.action == null, 'A message alone.');
    final NfTokens(:device, :sizes, :spacing, :typography) = context.nf;
    assert(device != DeviceClass.tv, 'There it has one place.');
    final aside = device == DeviceClass.phone ? spacing.gutter : spacing.s24;
    final padding = sizes.toastPadding;
    final words =
        math.min(sizes.toastMaxWidth, width - 2 * aside) -
        padding.horizontal -
        sizes.toastDisc -
        sizes.toastGap;
    return padding.vertical +
        math.max(
          sizes.toastDisc,
          nfTextHeightOf(
            context,
            toast.message,
            typography.label.copyWith(fontWeight: FontWeight.w500),
            width: math.max(0, words),
            maxLines: NfToastCard._grows(context) ? null : 2,
          ),
        );
  }

  /// How high the room is that a toast has off a TV, in a layer of size [area]:
  /// from the top placement's edge down to where the bottom placement stands. A
  /// card no higher than that lies on nothing that owns the lower edge.
  static double roomIn({
    required DeviceClass device,
    required Size area,
    required EdgeInsets padding,
    required EdgeInsets viewInsets,
    required NfToastClearances clearances,
  }) {
    final space = NfSpacing.forDevice(device);
    return area.height -
        _above(device, padding, _lift(viewInsets, clearances), space) -
        (padding.top + space.s8);
  }

  /// What reaches up from the bottom edge: a clearance, or the keyboard with
  /// whatever lies above it.
  static double _lift(EdgeInsets viewInsets, NfToastClearances clearances) =>
      math.max(clearances.bottom, viewInsets.bottom + clearances.aboveKeyboard);

  /// How far up from the bottom edge the bottom placement stands off a TV, over
  /// what reaches up to [lift].
  static double _above(
    DeviceClass device,
    EdgeInsets padding,
    double lift,
    NfSpacing space,
  ) => math.max(
    lift > 0 ? lift + space.s12 : 0.0,
    device == DeviceClass.phone ? padding.bottom + space.s16 : space.s32,
  );

  /// [box] moved the least that puts it inside [area].
  static Rect _inside(Rect box, Size area) => Rect.fromLTWH(
    clampDouble(box.left, 0, math.max(0, area.width - box.width)),
    clampDouble(box.top, 0, math.max(0, area.height - box.height)),
    box.width,
    box.height,
  );
}

/// A toast as it is drawn (FB-TOAST): the card, its disc and glyph, the title
/// and the message, and the action. `NfToastHost` puts one in its layer, and a
/// specimen can draw one alone. Not for use outside the kit.
///
/// ## Look
///
/// A `#1A1A1A` card with a corner of 16, a hairline of 1 dp inside its edge and
/// the popover shadow, padded by `NfSizes.toastPadding`, 200 to 350 dp wide on a
/// phone and hugging its content between those. In it, a 32 dp disc with an 18
/// dp glyph (the [NfToastKind]'s colours, or the toast's own [NfToast.icon]),
/// then 12 dp on, the text, and, when there is one, the action as a text button
/// of size S. The title is one line in the label style at 600, the message at
/// most two lines at 400 in the secondary text colour, 2 dp under it. With no
/// title the message stands alone at 500 in the primary text colour.
///
/// The action is 32 dp high with 12 dp at each side of its label, pinned to the
/// end of the card, 16 dp after the text and 8 dp into the padding at the end.
/// On a phone and a tablet it lies in a touch target 48 dp high, and the target
/// lies in the card's padding above and below, so that the card is as high as
/// one with no action: 52 dp on a phone and 56 elsewhere with a message alone.
///
/// ## In large text
///
/// From a setting of 150 % on (`NfType.isLarge`) a line holds a few words, and
/// two of them would cut most messages. The message takes as many as it needs
/// then, up to the room that its host has between the edges others own and six
/// tenths of the window's height, and never under two; the title takes two where
/// those leave it the room. The action stays beside the text where both fit side
/// by side, the text in one line, and else lies below it, at the end of the card.
///
/// A page that has two places for it, as a player with its Play in the middle,
/// asks [NfToastPlacement.heightOf] whether the lower one has the room.
///
/// ## On a TV
///
/// The text is the `titleM` style, 15 dp, where the label would be 11: the
/// board draws it at 28 px, which no TV style matches (1C Ruling 97). The
/// action is dropped, because the card takes no focus for a remote to reach it.
///
/// ## Motion
///
/// It enters over `NfMotion.toastEnter` (400 ms): a fade, and a rise of 12 dp
/// from the side of the window it is anchored at, so a card at the top descends
/// ([anchoredAtTop]). It leaves over `NfMotion.exit` (120 ms) with a fade alone,
/// once [leaving] is true, and then calls [onGone]. Reduce Motion drops the rise
/// and keeps the fade, which runs at its full length
/// (`AnimationBehavior.preserve`). The widgets are there either way, so turning
/// it on or off with a card showing leaves the card's state where it is.
///
/// ## Input
///
/// A tap on the card calls [onDismiss], and so does the action once it has run.
/// A pointer over the card reports `true` to [onPointer], and `false` as it
/// leaves or as the card goes. The card sits in an `ExcludeFocus`: it is a
/// status and never a stop, so no key or remote lands on it, and the action is
/// for a pointer or a finger. A leaving card takes no input.
///
/// ## Semantics
///
/// One live region labelled "title, message", or the message alone, so a
/// screen reader says it as it arrives and the card needs no focus. The region
/// offers a dismiss action, which calls [onDismiss], as Flutter's snack bar
/// does: a toast that a screen reader holds for its action can always be
/// cleared, and the queue behind it goes on (1C Ruling 159). A leaving card
/// offers none. The action is a button of its own below the region. Both are
/// in the semantics tree from the card's first frame, while it is still
/// transparent: the fade keeps its subtree there (`alwaysIncludeSemantics`).
///
/// ## Performance
///
/// What the card does repaints the card and nothing round it: the fade's own
/// render object is a repaint boundary while the card shows. The card has a
/// boundary of its own too, which keeps its picture, the shadow and the text,
/// across the frames of the rise: measured over an entrance of 30 frames it is
/// painted once, where without the boundary it is painted 25 times. At rest it
/// runs no ticker and schedules no frame.
@internal
class NfToastCard extends StatefulWidget {
  const NfToastCard({
    super.key,
    required this.toast,
    this.leaving = false,
    this.onDismiss,
    this.onPointer,
    this.onGone,
    this.anchoredAtTop,
  });

  /// What the card says.
  final NfToast toast;

  /// Whether the card is on its way out. Turning it true plays the exit.
  final bool leaving;

  /// Called when the card, or its action once it has run, is tapped, and when a
  /// screen reader dismisses the card.
  final VoidCallback? onDismiss;

  /// Called with true as a pointer comes over the card, and with false as it
  /// leaves or as the card is taken away with the pointer still over it.
  final ValueChanged<bool>? onPointer;

  /// Called once the exit has finished.
  final VoidCallback? onGone;

  /// Whether the card is anchored at the top of the window, which it is asked
  /// each time it builds its rise: a card at the top descends as it comes, and a
  /// card at the bottom rises. Null for a card at the bottom.
  final ValueGetter<bool>? anchoredAtTop;

  /// How high a card that says [toast] is at the least in large text, with a
  /// line of its title, two of its message, and the action; null where its height
  /// is not its host's to say ("In large text" above). A host gives a card its
  /// room, and this where the room is less.
  static double? leastHeightOf(BuildContext context, NfToast toast) {
    if (!_grows(context)) return null;
    final sizes = context.nf.sizes;
    final title = toast.title ?? '';
    return sizes.toastPadding.vertical +
        (title.isEmpty ? 0 : _lineOf(context, title) + _lineGap) +
        2 * _lineOf(context, toast.message) +
        (toast.action == null ? 0 : sizes.touchTarget);
  }

  /// Whether the card takes the height that its words need. A TV has no text
  /// size of its own.
  static bool _grows(BuildContext context) {
    final NfTokens(:device, :typography) = context.nf;
    return device != DeviceClass.tv &&
        typography.isLarge(MediaQuery.textScalerOf(context));
  }

  /// How high a line of [words] is off a TV, in its own letters: those of Hindi,
  /// Kannada and Arabic are higher than the style says.
  static double _lineOf(BuildContext context, String words) => nfTextHeightOf(
    context,
    words,
    context.nf.typography.label,
    width: double.infinity,
    maxLines: 1,
  );

  @override
  State<NfToastCard> createState() => _NfToastCardState();
}

class _NfToastCardState extends State<NfToastCard>
    with SingleTickerProviderStateMixin {
  static const NfMotion _motion = NfMotion();

  /// 0 as the card is built, 1 once it has entered, and back to 0 as it leaves.
  /// Reduce Motion keeps the fade this drives, so it runs at full length where
  /// a controller of the default behavior would run at a twentieth of it.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _motion.toastEnter,
    reverseDuration: _motion.exit,
    animationBehavior: AnimationBehavior.preserve,
  );

  late final _Progress _progress = _Progress(_controller);

  /// Whether a pointer is over the card, as far as the card has told.
  bool _over = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_statusChanged);
    if (widget.leaving) {
      // Built when its toast has already gone, as after frames that never came:
      // there is nothing to enter, and nothing to leave.
      widget.onGone?.call();
    } else {
      // The entrance starts with the first frame, the host's card and a
      // specimen's alike.
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(NfToastCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving && !oldWidget.leaving) {
      _progress.leaving();
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    // A card taken away with the pointer over it gets no exit event.
    if (_over) widget.onPointer?.call(false);
    _controller.dispose();
    super.dispose();
  }

  void _statusChanged(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && widget.leaving) {
      widget.onGone?.call();
    }
  }

  void _pointer({required bool over}) {
    if (_over == over) return;
    _over = over;
    widget.onPointer?.call(over);
  }

  /// The glyph the toast wears: its own, else its kind's.
  IconData get _glyph =>
      widget.toast.icon ??
      switch (widget.toast.kind) {
        NfToastKind.info => NfIcons.info,
        NfToastKind.success => NfIcons.check,
        NfToastKind.error => NfIcons.alert,
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final sizes = tokens.sizes;
    final toast = widget.toast;
    final tv = tokens.device == DeviceClass.tv;
    final title = toast.title;
    final titled = title != null && title.isNotEmpty;
    final action = tv ? null : toast.action;
    final (Color disc, Color glyph) = switch (toast.kind) {
      NfToastKind.info => (colors.surface4, colors.text1),
      NfToastKind.success => (colors.successTint, colors.success),
      NfToastKind.error => (colors.dangerTonal, colors.dangerText),
    };
    // The board draws a TV toast at 28 px, which no TV style matches, so it
    // takes the nearest by size (1C Ruling 97).
    final TextStyle text = tv
        ? tokens.typography.titleM
        : tokens.typography.label;
    final titleStyle = text.copyWith(
      color: colors.text1,
      fontWeight: FontWeight.w600,
    );
    final messageStyle = text.copyWith(
      color: titled ? colors.text2 : colors.text1,
      fontWeight: titled ? FontWeight.w400 : FontWeight.w500,
    );
    final grows = NfToastCard._grows(context);
    final titleWay = titled ? NfOwnWay.ofName(context, title) : null;
    final messageWay = NfOwnWay.of(context, toast.message);
    final padding = sizes.toastPadding;
    // The padding above and below is the lead's and not the row's, so that the
    // action's touch target, 48 dp high, can lie in it (1C Ruling 138): the card
    // is as high with an action as without.
    Widget lead({int titleLines = 1, int messageLines = 2}) => Padding(
      padding: EdgeInsetsDirectional.only(
        top: padding.top,
        bottom: padding.bottom,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: sizes.toastGap,
        children: [
          SizedBox.square(
            dimension: sizes.toastDisc,
            child: DecoratedBox(
              key: _discKey,
              decoration: BoxDecoration(color: disc, shape: BoxShape.circle),
              child: Center(
                child: Icon(_glyph, size: sizes.toastIcon, color: glyph),
              ),
            ),
          ),
          Flexible(
            // The live region below says it all; the text would say it twice.
            child: ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: _lineGap,
                children: [
                  if (titled)
                    Text(
                      title,
                      maxLines: titleLines,
                      overflow: TextOverflow.ellipsis,
                      textDirection: titleWay?.textDirection,
                      textAlign: titleWay?.textAlign,
                      style: titleStyle,
                    ),
                  Text(
                    toast.message,
                    maxLines: messageLines,
                    overflow: TextOverflow.ellipsis,
                    textDirection: messageWay.textDirection,
                    textAlign: messageWay.textAlign,
                    style: messageStyle,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    final button = action == null
        ? null
        : NfButton(
            label: action.label,
            style: NfButtonStyle.text,
            size: NfButtonSize.s,
            onPressed: () {
              action.onPressed();
              widget.onDismiss?.call();
            },
          );
    final setOff = sizes.toastGap + _actionSetOff;
    Widget beside(double most) => Row(
      mainAxisSize: MainAxisSize.min,
      // The action is pinned to the end of a card that is wider than its content.
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: lead()),
        if (button != null)
          Padding(
            padding: EdgeInsetsDirectional.only(start: setOff),
            // A long label is cut and never pushes the text out of the card.
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: most),
              child: button,
            ),
          ),
      ],
    );
    final Widget content;
    if (!grows) {
      content = beside(sizes.toastMaxWidth / 2);
    } else {
      // How wide it all is side by side, with the text in one line.
      final glyphWidth = sizes.toastDisc + sizes.toastGap;
      final width =
          glyphWidth +
          math.max(
            titled
                ? nfLabelWidthOf(context, title, titleStyle, isName: true)
                : 0,
            nfLabelWidthOf(context, toast.message, messageStyle),
          ) +
          (action == null
              ? 0
              : setOff +
                    NfButton.widthOf(
                      context,
                      action.label,
                      style: NfButtonStyle.text,
                      size: NfButtonSize.s,
                    ));
      final most = MediaQuery.sizeOf(context).height * _linesShare;
      final line = NfToastCard._lineOf(context, toast.message);
      // A label is measured to its first line break.
      final isOneLine = !'$title${toast.message}'.contains('\n');
      content = LayoutBuilder(
        builder: (context, room) {
          if (isOneLine && width <= room.maxWidth) {
            return beside(double.infinity);
          }
          final height = math.min(
            most,
            room.maxHeight -
                padding.vertical -
                (button == null ? 0 : sizes.touchTarget),
          );
          double left(int titleLines) => !titled
              ? height
              : height -
                    _lineGap -
                    nfTextHeightOf(
                      context,
                      title,
                      titleStyle,
                      width: room.maxWidth - glyphWidth,
                      maxLines: titleLines,
                      isName: true,
                    );
          // Two lines of the message come before the title's second one.
          final titleLines = left(_largeTitleLines) < 2 * line
              ? 1
              : _largeTitleLines;
          final words = lead(
            titleLines: titleLines,
            messageLines: math.max(2, left(titleLines) ~/ line),
          );
          if (button == null) return words;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              words,
              // As far from the card's lower edge as a touch target keeps it,
              // with a mouse too.
              Padding(
                padding: EdgeInsetsDirectional.only(
                  bottom: NfTouchTarget.applies(tokens, sizes.buttonS)
                      ? 0
                      : (sizes.touchTarget - sizes.buttonS) / 2,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  heightFactor: 1,
                  child: button,
                ),
              ),
            ],
          );
        },
      );
    }
    final Widget card = DecoratedBox(
      key: _cardKey,
      decoration: BoxDecoration(
        color: colors.surface3,
        borderRadius: BorderRadius.circular(tokens.radii.toast),
        // Drawn inside the box: the card is no larger for it (1C Ruling 140).
        border: Border.all(color: colors.hairline, width: sizes.toastHairline),
        boxShadow: NfFlatOverlays.over(context) ? null : tokens.elevation.toast,
      ),
      child: Padding(
        key: _paddingKey,
        // The sides only: the action reaches 8 dp into the padding at the end.
        padding: EdgeInsetsDirectional.only(
          start: padding.start,
          end: action == null ? padding.end : padding.end - _actionBleed,
        ),
        // The host is above the navigator, outside any Material: text would
        // otherwise take MaterialApp's fallback, a yellow double underline
        // (1C Ruling 108).
        child: DefaultTextStyle(
          style: Theme.of(context).textTheme.bodyMedium!,
          child: content,
        ),
      ),
    );
    return Semantics(
      container: true,
      // A card that leaves is no news: one that is built when its toast has
      // already gone says nothing.
      liveRegion: !widget.leaving,
      label: titled ? '$title, ${toast.message}' : toast.message,
      // A screen reader's way to clear the toast, as Flutter's snack bar
      // offers one: a toast held for its action is never stuck, and a TV's,
      // which draws no action, can go too. A leaving card offers nothing (1C
      // Ruling 159).
      onDismiss: widget.leaving ? null : widget.onDismiss,
      child: ExcludeFocus(
        child: FadeTransition(
          opacity: _progress,
          // The action is announced with the message, though the card is still
          // transparent (1C Ruling 141).
          alwaysIncludeSemantics: true,
          child: _Rise(
            progress: _progress,
            distance: NfMotion.reduced(context) ? 0 : tokens.spacing.s12,
            fromTop: widget.anchoredAtTop ?? _atBottom,
            child: IgnorePointer(
              ignoring: widget.leaving,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => _pointer(over: true),
                onExit: (_) => _pointer(over: false),
                child: GestureDetector(
                  // The card is a status, not a control: a screen reader is
                  // offered no tap.
                  excludeFromSemantics: true,
                  onTap: widget.onDismiss,
                  child: RepaintBoundary(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: sizes.toastMinWidth,
                        maxWidth: sizes.toastMaxWidth,
                      ),
                      child: card,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far a card has entered, eased, and how visible it is: [value] is the
/// card's opacity and [entered] how far it has risen.
///
/// Both follow `enterCurve` as the card comes in. As it goes, the opacity
/// follows `exitCurve` from where it was, so that a card that is taken away in
/// the middle of its entrance does not jump, and the rise stays as it was: a
/// card leaves with a fade alone.
class _Progress extends Animation<double>
    with AnimationWithParentMixin<double> {
  _Progress(this.parent);

  static const NfMotion _motion = NfMotion();

  @override
  final Animation<double> parent;

  /// How far in the controller was as the exit began.
  double _from = 1;

  /// The exit begins now: call it before the controller runs back.
  void leaving() => _from = parent.value;

  bool get _leaving => parent.status == AnimationStatus.reverse;

  @override
  double get value {
    if (!_leaving) return _motion.enterCurve.transform(parent.value);
    if (_from <= 0) return 0;
    final gone = clampDouble(1 - parent.value / _from, 0, 1);
    return _motion.enterCurve.transform(_from) *
        (1 - _motion.exitCurve.transform(gone));
  }

  /// How far the card has risen into place: 0 to 1, and as it was while the card
  /// leaves.
  double get entered =>
      _motion.enterCurve.transform(_leaving ? _from : parent.value);
}

/// A card at the bottom, which is where a card is unless it is told otherwise.
bool _atBottom() => false;

/// Holds [child] [distance] dp short of its place until [progress] has entered,
/// and holds it where it is as it leaves: what a `SlideTransition` does, as a
/// widget that is there whether or not the card rises, so that Reduce Motion
/// does not change the tree (1C Ruling 18). It is short of its place on the side
/// it comes from: below it for a card at the bottom, above it for a card that
/// [fromTop] says is at the top.
class _Rise extends AnimatedWidget {
  const _Rise({
    required _Progress progress,
    required this.distance,
    required this.fromTop,
    required this.child,
  }) : super(listenable: progress);

  final double distance;

  final ValueGetter<bool> fromTop;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final progress = listenable as _Progress;
    final short = distance * (1 - progress.entered);
    return Transform.translate(
      offset: Offset(0, fromTop() ? -short : short),
      child: child,
    );
  }
}
