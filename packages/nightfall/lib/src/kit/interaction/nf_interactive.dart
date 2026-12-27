import 'dart:async' show scheduleMicrotask;
import 'dart:ui' show CheckedState, Clip, Color, Offset;

import 'package:flutter/foundation.dart' show VoidCallback, immutable;
import 'package:flutter/gestures.dart' show PointerEnterEvent, PointerExitEvent;
import 'package:material_ui/material_ui.dart'
    show
        Colors,
        InkRipple,
        InkWell,
        Material,
        MaterialType,
        NoSplash,
        Theme,
        Tooltip,
        TooltipState,
        TooltipTriggerMode;
import 'package:flutter/painting.dart'
    show EdgeInsetsDirectional, ShapeBorder, StadiumBorder;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, KeyRepeatEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show
        AnimatedScale,
        BuildContext,
        DefaultTextStyle,
        Directionality,
        Focus,
        FocusManager,
        FocusNode,
        GlobalKey,
        KeyEventResult,
        MouseRegion,
        Positioned,
        Semantics,
        SizedBox,
        Stack,
        StackFit,
        State,
        StatefulWidget,
        ValueKey,
        Widget,
        WidgetState,
        WidgetStateProperty,
        WidgetStatePropertyAll,
        WidgetsBinding;

import '../../focus/focus_stop.dart' show FocusStop;
import '../../focus/reader_focus.dart' show readerFocusOf;
import '../../input/activation_keys.dart' show isActivationKey;
import '../../input/input_modality.dart' show InputModality;
import '../../input/options_region.dart' show OptionsRegion;
import '../../input/shortcut_modifiers.dart' show shortcutModifierHeld;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_states.dart' show NfStates;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import 'nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import 'nf_growth.dart' show NfGrowth;
import 'nf_state_layer.dart' show NfStateLayer;

/// What an [NfInteractive] is, which decides how it shows focus (IX-09 to
/// IX-11).
enum NfInteractionKind {
  /// A control that stands alone: a button, an icon button, a chip, a surface
  /// pill. Off a TV its focus ring sits outside its shape. On a TV it fills
  /// white and grows ×1.1 while it shows focus, ×1.05 for the player's
  /// transport (IX-09, IX-10).
  control,

  /// What sits edge to edge or fills its space: a row of a list, of Settings,
  /// of a menu or of a picker, a tab, a segment, a navigation item. Off a TV its
  /// ring is inset. On a TV it fills white and never scales (IX-11).
  row,

  /// A card's artwork. It never scales on focus, and [NfInteractive] draws no
  /// ring for it: the card rings its art itself, on every device, from
  /// [NfInteractionState.artworkRing] (IX-14).
  artwork,
}

/// Where an [NfInteractive] stands, which its builder draws.
///
/// A disabled control is in no other state: it is never [hovered],
/// [focused], [pressed] or [okHeld], so it shows no state layer and never
/// the TV look.
@immutable
class NfInteractionState {
  /// A state with the flags given, and every other flag false.
  const NfInteractionState({
    this.hovered = false,
    this.focused = false,
    this.focusVisible = false,
    this.pressed = false,
    this.okHeld = false,
    this.disabled = false,
    this.selected = false,
    this.television = false,
  });

  /// Whether a pointer is over the control: a mouse, a trackpad or a TV's air
  /// mouse. A finger never hovers.
  final bool hovered;

  /// Whether the control has focus, however it got it. Having focus is not
  /// showing it: see [keyboardFocus] and [tvFocus].
  final bool focused;

  /// Whether focus is drawn at all ([InputModality.focusVisible]): a key that
  /// steers shows it and a pointer's press hides it, and a TV shows it from
  /// the first frame.
  final bool focusVisible;

  /// Whether the control is pressed: a pointer is pressing it, or a key has
  /// just activated it, which shows as a press for 100 ms. A control with no
  /// tap is never pressed.
  final bool pressed;

  /// Whether an activation key, OK on a remote, is down on the control.
  final bool okHeld;

  /// Whether the control is disabled.
  final bool disabled;

  /// Whether the control is selected.
  final bool selected;

  /// Whether the device is a TV.
  final bool television;

  /// Whether to show focus as a keyboard does, with the ring and the 10 %
  /// layer (IX-01, IX-03): the control has focus, focus is drawn, and the
  /// device is not a TV.
  bool get keyboardFocus => focused && focusVisible && !television;

  /// Whether to show the TV look: the white fill, black content, and for a
  /// control the ×1.1 (IX-09, IX-11). The device is a TV, and the control
  /// has focus while focus is drawn, or an air mouse is over it, which shows
  /// the focused look too (IX-14).
  ///
  /// The pointer counts while focus is hidden, as it is from an air mouse's
  /// first press until the next key, so the control under the pointer keeps
  /// the look as it is pressed and after (`NfColors.whiteHover` and
  /// `whitePressed` are for that pointer).
  bool get tvFocus => television && (hovered || (focused && focusVisible));

  /// Whether a card's art wears its focus ring: on keyboard focus off a TV,
  /// and with the TV look on a TV, where the art takes the ring that its
  /// controls never show (IX-14).
  bool get artworkRing => keyboardFocus || tvFocus;

  /// The white a control fills with while it shows the TV look ([tvFocus]):
  /// `#DDDDDD` while OK is held or a pointer presses it, `#E1E1E1` while a
  /// pointer is over it, and `#F5F5F5` otherwise (IX-09).
  Color tvFill(NfColors c) => pressed || okHeld
      ? c.whitePressed
      : hovered
      ? c.whiteHover
      : c.text1;

  /// The colour of quiet text in the control: text-3, and text-2 under the
  /// hover, focus and press layers, where text-3 falls under 4.5:1 (7C, F8). A
  /// TV paints no layer. What it draws on its white has inks of its own.
  Color quietInk(NfColors c) =>
      !television && (hovered || keyboardFocus || pressed) ? c.text2 : c.text3;

  /// The colour of content on [tvFill]: black, or `#B3261E` for a
  /// destructive control, whose fill never turns red (IX-12).
  Color tvContent(NfColors c, {bool danger = false}) =>
      danger ? c.dangerOnWhite : c.onWhite1;

  @override
  bool operator ==(Object other) =>
      other is NfInteractionState &&
      other.hovered == hovered &&
      other.focused == focused &&
      other.focusVisible == focusVisible &&
      other.pressed == pressed &&
      other.okHeld == okHeld &&
      other.disabled == disabled &&
      other.selected == selected &&
      other.television == television;

  @override
  int get hashCode => Object.hash(
    hovered,
    focused,
    focusVisible,
    pressed,
    okHeld,
    disabled,
    selected,
    television,
  );
}

/// What a screen reader is told of a control that is adjusted step by step, as
/// a stepper is (`NfStepperRow`): its value in words, what that would be one
/// step on and one step back, and what takes it there. A step that there is
/// none of has neither words nor a callback.
typedef NfAdjustable = ({
  String value,
  String? increased,
  String? decreased,
  VoidCallback? onIncrease,
  VoidCallback? onDecrease,
});

/// The one primitive under every control, row, card and field of the kit
/// (IX-06 to IX-12, IX-14, IX-19, IX-20, IX-22, IX-23). It reads the input
/// state, and [builder] draws the control for it.
///
/// - **Off a TV** its ink well paints the state layer, [layerColor] at the
///   hover, focus and pressed alphas (`NfStateLayer`, IX-03, IX-06), and a
///   ripple (IX-07, IX-08). The ink lies above what [builder] draws, so it
///   shows over an opaque surface and over artwork (1C Ruling 58). Artwork
///   takes the press's layer and the ripple alone: its card shows focus by
///   the ring round its art and a pointer by the art's growth, so it has no
///   hover or focus layer (1C Rulings 83, 85). It rings a control or a row
///   while it has keyboard focus: outside a control, inset in a row. A
///   pointer's press never shows the ring.
/// - **On a TV** it draws no layer, no ripple and no ring: [builder] fills a
///   focused control white from [NfInteractionState.tvFill] and
///   [NfInteractionState.tvContent], and a control grows ×1.1 (×1.05 for
///   [transport], and never past [tvReach]), settling to ×1.0 while OK is held. Rows and fields fill
///   white at ×1.0, and artwork takes the ring of its card (IX-09 to IX-12).
/// - **Options** come from a long press held for the system's time with the
///   long-press feedback, a right click, Shift+F10, the Menu key, OK held to
///   its first repeat, and a screen reader's long press (IX-19, IX-20). With
///   options, OK activates as it comes up (`OptionsRegion`).
/// - **A tooltip** shows 500 ms into a hover, at once on keyboard focus, and
///   Esc hides it, while the widgets above still hear the Esc, which Flutter
///   3.50 keeps from them while a tooltip shows (#193192). A TV shows none
///   (IX-22). A screen reader does not read it: it is kept out of semantics,
///   so a control that is named by its tooltip passes the same text as
///   [semanticLabel] (1C Ruling 64).
/// - **A pointer over it** grows it by [hoverScale], never on focus, never on
///   a TV and never under Reduce Motion (IX-23). Reduce Motion also drops the
///   ripple and makes the TV ×1.1 instant. A row never scales, so it is built
///   with no scale at all: three elements and a transform fewer for each row
///   of a list (1C-8 review).
///
/// What [builder] draws is the content. The ink well lies over it, filling
/// its box, and reaching [inkOutset] past it where one is given: it takes
/// every pointer that lands in the box, so **nothing inside the builder takes
/// pointers**, neither a tap nor a hover. The content only draws, and it is
/// not inside the ink well's `Material`: a builder that needs a `Material`,
/// for an `Ink` say, brings its own. A surface is a `DecoratedBox`. Its text
/// takes the theme's body style, as text in a `Material` does.
///
/// [stopId] registers the ink well's own focus node as a `FocusStop`. The
/// content is scaled and the ink well is not, so the box the node measures,
/// and the focus engine moves by, never grows with a state: it is the
/// control's box, and with an [inkOutset] that box grown by the outset, which
/// is fixed (1C Ruling 84). Nothing here changes layout, and nothing animates
/// at rest.
///
/// Whether [stopId], [onOptions] and [tooltip] are null stays the same for
/// the control's life, and so does its [kind]: each adds a widget around the
/// content, or for a row takes the scale away, so changing it builds the
/// content anew. Every other parameter may change at any time.
///
/// ## Customising the ink
///
/// [inkShape] and [inkOutset] are the primitive's two customisation points for
/// a control whose ink is not its shape (1C Ruling 157). [inkShape] is the
/// shape the state layer and the ripple fill, where the ring follows [shape]:
/// a card fills its art and not its captions. [inkOutset] lays the ink out past
/// the control's box, for ink that has to cover what grows past it: a card's
/// art under a pointer. Both are fixed for a control's life in the kit's own
/// use, and either may change.
///
/// It provides its own transparent `Material` for its ink, and is one button
/// to a screen reader, or one switch when it is given [toggled], one check box
/// when it is given [checked], or a slider when it is [adjustable]. That node is
/// the control's outermost part, so a finder on the control finds it (1C Ruling
/// 87).
///
/// ## Esc, and an app's early key handlers
///
/// While a tooltip shows, the kit hands Esc to the focus tree from among the
/// focus manager's early key handlers (`FocusManager.addEarlyKeyEventHandler`),
/// so the tree may hear it before an early handler of the app's runs. An
/// app's early handler that keeps state about each key for the focus tree,
/// such as whether it is a repeat, must note it on `HardwareKeyboard`, which
/// is called before every early handler.
class NfInteractive extends StatefulWidget {
  /// An interactive control of [kind] that [builder] draws.
  const NfInteractive({
    super.key,
    required this.kind,
    required this.builder,
    this.onTap,
    this.onOptions,
    this.focusNode,
    this.autofocus = false,
    this.stopId,
    this.order,
    this.tooltip,
    this.selected,
    this.toggled,
    this.adjustable,
    this.enabled = true,
    this.off = false,
    this.shape = const StadiumBorder(),
    this.inkShape,
    this.inkOutset,
    this.danger = false,
    this.transport = false,
    this.tvReach,
    this.hoverScale = 1.0,
    this.layerColor,
    this.semanticLabel,
    this.checked = CheckedState.none,
  }) : assert(
         kind != NfInteractionKind.row || hoverScale == 1.0,
         'a row never scales, a pointer over it included',
       ),
       assert(
         toggled == null || checked == CheckedState.none,
         'a control is a switch or a check box, never both',
       ),
       assert(
         adjustable == null ||
             (toggled == null && checked == CheckedState.none),
         'a slider is no switch and no check box',
       ),
       assert(!off || onTap == null, 'a control that is off has no tap');

  /// What the control is, which decides how it shows focus.
  final NfInteractionKind kind;

  /// Draws the control in the state it is in.
  final Widget Function(BuildContext context, NfInteractionState state) builder;

  /// Called when the control is tapped, clicked or activated by a key.
  ///
  /// Null gives a tap no feedback: no sound, no ripple and no press. The
  /// control still takes focus and opens its options.
  final VoidCallback? onTap;

  /// Called when options are asked for: with where the pointer is, in global
  /// coordinates, for a long press or a right click, and with null for a key
  /// or a screen reader, when the options open by the control.
  final void Function(Offset? at)? onOptions;

  /// The focus node of the control. Null gives it one of its own.
  final FocusNode? focusNode;

  /// Whether the control takes focus when it first builds.
  final bool autofocus;

  /// The id of the control's `FocusStop`. Null registers no stop.
  final String? stopId;

  /// The stop's position in its group, for a list that builds lazily.
  final int? order;

  /// The control's tooltip, shown off a TV only. It is not in semantics: name
  /// the control with [semanticLabel].
  final String? tooltip;

  /// Whether the control is selected, which a screen reader announces.
  ///
  /// Null, the default, is a control that cannot be selected, such as a plain
  /// button: it reports no selected state at all. A chip, a tab or a
  /// navigation item passes true or false (1C Ruling 59).
  final bool? selected;

  /// Whether the control is on, for one that a press turns on and off, such as
  /// a settings row with a switch.
  ///
  /// Null, the default, is any other control: a button to a screen reader, with
  /// no word of on or off. With true or false the control is a switch, and no
  /// button: macOS and Windows read a control that is both as a button alone,
  /// and leave out whether it is on.
  final bool? toggled;

  /// What a screen reader is told of a control whose value it raises and
  /// lowers, or null, the default, for any other control.
  ///
  /// With it the control is a slider, and no button: macOS and Windows read a
  /// control that is both as a button alone, and leave its value out. A tap is
  /// still offered for [onTap].
  final NfAdjustable? adjustable;

  /// Whether the control can be used. A disabled control takes no tap, no
  /// focus and no request for options, the D-pad skips it, and a screen
  /// reader announces it disabled.
  final bool enabled;

  /// Whether the control can't be used and takes the focus all the same, as a
  /// guided step's items on Android TV do, so that a remote and a keyboard get
  /// to it and what it says can be read, such as why it can't be used. A
  /// screen reader hears that it is off. It has no [onTap], a pointer over it
  /// changes nothing, and its [builder] draws it as off.
  final bool off;

  /// The control's shape, which its focus ring follows.
  final ShapeBorder shape;

  /// The shape the state layer and the ripple fill, when not [shape]: a card
  /// keeps them on its art. One of the primitive's two customisation points
  /// (see "Customising the ink").
  final ShapeBorder? inkShape;

  /// How far past the control's box its ink reaches, at its start, top, end
  /// and bottom: for a card, its art grown under a pointer, which a press must
  /// cover to its edges (1C Ruling 84). Null, the default, keeps the ink in
  /// the box. One of the primitive's two customisation points (see
  /// "Customising the ink").
  ///
  /// The ink well and its `Material`, which clips the ink, are laid out that
  /// much larger than the box, so [inkShape] is asked for its path in the
  /// larger box. Hits and semantics keep the control's box: a pointer that
  /// lands past it misses the control. The ink well's focus node measures the
  /// larger box, and the focus engine moves by it, so the outset stays the same
  /// while the control lives, as a card's does.
  final EdgeInsetsDirectional? inkOutset;

  /// Whether the control is destructive. Its state layer is the danger text
  /// colour unless [layerColor] says otherwise; on a TV its builder uses
  /// `tvContent(c, danger: true)` (IX-12).
  final bool danger;

  /// Whether the control is the player's transport, which grows ×1.05 on a TV
  /// and not ×1.1 (IX-10).
  final bool transport;

  /// The most by which the focused control reaches past its box at each end on a TV, or
  /// null for all of its growth: one that is wide grows by less then.
  final double? tvReach;

  /// How far a pointer over the control grows it, off a TV. 1.0, the default,
  /// is not at all. A row never grows: it asserts 1.0.
  final double hoverScale;

  /// The colour of the state layer: the colour of the control's content, so
  /// the layer shows over the surface the content sits on (1C Ruling 58).
  ///
  /// Null is text-1, or the danger text colour when [danger]. A control on a
  /// white surface, as a filled button or a selected chip, passes
  /// `NfColors.onWhite1`: a text-1 layer would not show on white.
  final Color? layerColor;

  /// What a screen reader calls the control. Text that [builder] draws is
  /// read after it, as part of the same button.
  final String? semanticLabel;

  /// Whether the control is ticked. One that says so is a check box to a
  /// screen reader and no button: macOS and Windows give a control one role,
  /// and a button's tick is never heard there. [CheckedState.none], the
  /// default, is every other control.
  ///
  /// iOS, Linux and Android before 16 have no word for
  /// [CheckedState.mixed] and say it is not ticked, so what [builder] draws
  /// says how much of it is.
  final CheckedState checked;

  @override
  State<NfInteractive> createState() => _NfInteractiveState();
}

class _NfInteractiveState extends State<NfInteractive> {
  /// A TV draws no state layer: it shows focus by fill and scale.
  static const WidgetStateProperty<Color?> _noLayer =
      WidgetStatePropertyAll<Color?>(Colors.transparent);

  /// The state layers of controls that have no tap, by colour and alphas:
  /// hover and focus as `NfStateLayer.property` gives them, and nothing for a
  /// press, which does nothing there. One for each pair, as it does.
  static final Map<(Color, NfStates), WidgetStateProperty<Color?>> _pressless =
      {};

  /// The state layers of artwork, by colour, alphas and whether it has a tap:
  /// the press's layer when it has one, and none for hover or focus, which its
  /// scale and its ring show (1C Rulings 83, 85). None is transparent, never
  /// null: for null an ink well falls back to the theme's own hover and focus
  /// colours.
  static final Map<(Color, NfStates, bool), WidgetStateProperty<Color?>>
  _artwork = {};

  /// The state layer of a control in [content] at [alphas].
  static WidgetStateProperty<Color?> _layer(
    Color content,
    NfStates alphas, {
    required bool tappable,
    required bool artwork,
  }) {
    if (artwork) {
      return _artwork.putIfAbsent(
        (content, alphas, tappable),
        () => WidgetStateProperty.resolveWith<Color?>(
          (states) =>
              (tappable && states.contains(WidgetState.pressed)
                  ? NfStateLayer.colorFor(
                      states,
                      content: content,
                      alphas: alphas,
                    )
                  : null) ??
              Colors.transparent,
        ),
      );
    }
    if (tappable) {
      return NfStateLayer.property(content: content, alphas: alphas);
    }
    return _pressless.putIfAbsent(
      (content, alphas),
      () => WidgetStateProperty.resolveWith<Color?>(
        (states) => states.contains(WidgetState.pressed)
            ? Colors.transparent
            : NfStateLayer.colorFor(states, content: content, alphas: alphas),
      ),
    );
  }

  /// The ink well's node when the caller gives none. It is kept until
  /// dispose, as Flutter's own controls keep theirs.
  FocusNode? _ownNode;

  FocusNode get _node =>
      widget.focusNode ?? (_ownNode ??= FocusNode(debugLabel: 'NfInteractive'));

  /// Whether a pointer is over the control, enabled or not.
  bool _pointerOver = false;

  /// Whether the ink well's node has focus.
  bool _focused = false;

  /// Whether the ink well shows a press: a pointer's, or a key's activation.
  bool _pressed = false;

  /// Whether an activation key went down here and has not come up.
  bool _okHeld = false;

  /// The activation key whose going down set [_okHeld]. Only its release ends
  /// the look, as only its release ends the options key handler's press
  /// (Ruling 3C-41).
  LogicalKeyboardKey? _okKey;

  /// Whether the last build showed keyboard focus, so the tooltip hears when
  /// that changes.
  bool _keyboardFocus = false;

  /// The tooltip's key, made when the control first has a tooltip to show.
  GlobalKey<TooltipState>? _tooltipKey;

  @override
  void initState() {
    super.initState();
    _configureNode();
    _focused = _node.hasFocus;
    FocusManager.instance.addEarlyKeyEventHandler(_escapePastTooltips);
  }

  @override
  void didUpdateWidget(NfInteractive oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nodeChanged = oldWidget.focusNode != widget.focusNode;
    if (nodeChanged || oldWidget.enabled != widget.enabled) _configureNode();
    if (nodeChanged) _focused = _node.hasFocus;
    if (!widget.enabled) {
      // A press that is under way when the control turns disabled is over.
      // The ink well cancels it as it rebuilds, in the middle of this build,
      // and with the press already over its callback asks for no rebuild,
      // which Flutter does not allow during a build.
      _pressed = false;
      _okHeld = false;
      _okKey = null;
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_escapePastTooltips);
    _ownNode?.dispose();
    super.dispose();
  }

  /// A disabled node takes no focus and is skipped by traversal. The ink well
  /// sets the first again as it builds; the second is this widget's alone.
  void _configureNode() {
    _node
      ..canRequestFocus = widget.enabled
      ..skipTraversal = !widget.enabled;
  }

  void _handleTap() => widget.onTap?.call();

  // A disabled control's options region asks for nothing (1C Ruling 60). A
  // key, or a screen reader's long-press, passes no point, and the menu then
  // opens under the control that has focus: so this control takes input focus
  // first, settled before the call, since TalkBack moves none of its own (1C
  // Ruling 161).
  void _handleOptions(Offset? at) {
    final onOptions = widget.onOptions;
    if (onOptions == null) return;
    if (at == null && !_node.hasPrimaryFocus && _node.canRequestFocus) {
      _node.requestFocus();
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    onOptions(at);
  }

  // `OptionsRegion` adds no semantics, so a screen reader asks here.
  void _handleSemanticsLongPress() => _handleOptions(null);

  void _handleFocusChange(bool focused) {
    if (_focused == focused) return;
    setState(() {
      _focused = focused;
      // A key that is down as focus leaves comes up wherever focus went.
      if (!focused) {
        _okHeld = false;
        _okKey = null;
      }
    });
  }

  void _handleHighlightChanged(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  void _handleEnter(PointerEnterEvent event) {
    if (!_pointerOver) setState(() => _pointerOver = true);
  }

  void _handleExit(PointerExitEvent event) {
    if (_pointerOver) setState(() => _pointerOver = false);
  }

  /// Watches the keys of the control below without taking any: an activation
  /// key held down is OK held. Esc, which hides the tooltips, is
  /// [_escapePastTooltips]'s, before the focus tree hears it.
  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (isActivationKey(key)) {
      // With Ctrl, Alt or Meta the key is a shortcut, which activates nothing
      // here (`OptionsKeyHandler`). A repeat changes nothing. The look is the
      // key's that set it, as the press is: another activation key going down
      // takes it over, and another key's release leaves it.
      if (event is KeyDownEvent && !shortcutModifierHeld()) {
        _okKey = key;
        _setOkHeld(true);
      } else if (event is KeyUpEvent && key == _okKey) {
        _okKey = null;
        _setOkHeld(false);
      }
    }
    // Ignored, always: the shortcuts, the options region and the overlays
    // above act on the same keys.
    return KeyEventResult.ignored;
  }

  void _setOkHeld(bool held) {
    if (_okHeld != held) setState(() => _okHeld = held);
  }

  /// Esc with a tooltip showing: the tooltips hide, and the focus tree still
  /// hears the key, which Flutter 3.50 would keep from it. Every control
  /// registers this among the focus manager's early key handlers while it is
  /// mounted, and the manager calls it once however many have.
  ///
  /// Since 3.50, Flutter hides the tooltips on Esc in an early key handler of
  /// its own, which keeps the key (#193192, the reland of #192966). Esc with a
  /// tooltip showing would then hide it and do nothing else: a widget above
  /// that takes Esc itself, as a Back shortcut or a player's key handler does,
  /// would hear only a second press. A control shows its tooltip at once on
  /// keyboard focus, so with a keyboard that is most presses of Esc on such a
  /// control. Here the tooltips hide first, and the key then goes up the focus
  /// tree along Flutter's own walk: to the key handler of each node from the
  /// one that has focus to the root, until one handles it or stops it
  /// (`KeyEventResult.skipRemainingHandlers`). The app's root (`WidgetsApp`)
  /// still keeps Esc while a tooltip fades, below the app's shortcut that
  /// hands Esc to a dismiss action, as it did before 3.50.
  ///
  /// The walk is Flutter 3.47's, but what is around it differs in four ways:
  /// - The engine always hears that the key was handled. Under 3.47 a walk
  ///   could end unhandled, as when a node stops the key; no early handler can
  ///   stop a key unhandled, and Flutter 3.50's own handler answers the same.
  /// - Every open tooltip hides before the walk, where 3.47 hid them as the
  ///   walk reached a control of the kit or the app's root: Esc that closes an
  ///   open menu now hides a hovered tooltip too.
  /// - In a key message of several events, only the Esc event reaches the
  ///   tree. The others, synthesized ones that `HardwareKeyboard` still hears,
  ///   are kept from it, as Flutter 3.50's own handler keeps them.
  /// - Late key handlers and raw `onKey` handlers are not called. None exist
  ///   on the app's paths.
  ///
  /// The key is taken once the tree has heard it, so Flutter's own handler
  /// keeps it, and Flutter does not send it up a second time when that handler
  /// finds no tooltip left. Flutter registers its handler when a tooltip first
  /// shows, and a control registers this one as it mounts, so in an app of the
  /// kit's controls this one runs first. Should Flutter's run first, a tooltip
  /// that has only begun to show hides at once under it, and this one, finding
  /// none, leaves the key to Flutter. Another early handler may run after this
  /// one: one that readies state for the focus tree notes the key on
  /// `HardwareKeyboard` instead (the class doc says so for the app).
  static KeyEventResult _escapePastTooltips(KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent) ||
        !Tooltip.dismissAllToolTips()) {
      return KeyEventResult.ignored;
    }
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null) {
      for (final node in <FocusNode>[focus, ...focus.ancestors]) {
        final result = node.onKeyEvent?.call(node, event);
        if (result != null && result != KeyEventResult.ignored) break;
      }
    }
    return KeyEventResult.handled;
  }

  /// Shows the tooltip at once when keyboard focus turns on, and hides it
  /// when it turns off.
  ///
  /// Both wait for the frame to end, as a tooltip changes the overlay. A
  /// control that loses keyboard focus hides the tooltips after the frame,
  /// and the one that gains it shows its own after that, in a microtask that
  /// runs once every callback of the frame has: a move from one control to
  /// another leaves one tooltip, whichever of the two builds first. Hiding is
  /// `Tooltip.dismissAllToolTips`, the only way Flutter has to hide a
  /// tooltip.
  void _followKeyboardFocus(bool keyboardFocus, {required bool hasTooltip}) {
    if (keyboardFocus == _keyboardFocus) return;
    _keyboardFocus = keyboardFocus;
    if (!hasTooltip) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!keyboardFocus) {
        Tooltip.dismissAllToolTips();
        return;
      }
      scheduleMicrotask(() {
        if (mounted && _keyboardFocus) {
          _tooltipKey?.currentState?.ensureTooltipVisible();
        }
      });
    });
  }

  /// Where the ring sits, or null for none. A TV shows focus by fill and
  /// scale, and artwork rings its own art.
  NfRingPlacement? _ringPlacement(bool television) {
    if (television) return null;
    return switch (widget.kind) {
      NfInteractionKind.control => NfRingPlacement.outside,
      NfInteractionKind.row => NfRingPlacement.inset,
      NfInteractionKind.artwork => null,
    };
  }

  /// The scale the control is drawn at.
  double _scale(NfInteractionState state, NfTokens tokens, bool reduced) {
    if (state.television) {
      // Only a control grows on a TV, and only while it shows the TV look and
      // nothing presses it.
      if (widget.kind != NfInteractionKind.control ||
          !state.tvFocus ||
          state.pressed ||
          state.okHeld) {
        return 1.0;
      }
      return widget.transport
          ? tokens.sizes.transportScale
          : tokens.sizes.tvControlScale;
    }
    // Off a TV nothing scales on focus: only a pointer over the control.
    return state.hovered && !reduced ? widget.hoverScale : 1.0;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final motion = tokens.motion;
    final modality = InputModality.of(context);
    final television = modality.television;
    final reduced = NfMotion.reduced(context);
    final enabled = widget.enabled;
    // A control with no tap shows no press: a tap there does nothing.
    final tappable = widget.onTap != null;
    final state = NfInteractionState(
      // A pointer is told that nothing there can be pressed.
      hovered: enabled && !widget.off && _pointerOver,
      focused: enabled && _focused,
      focusVisible: modality.focusVisible,
      pressed: enabled && tappable && _pressed,
      okHeld: enabled && _okHeld,
      disabled: !enabled,
      selected: widget.selected ?? false,
      television: television,
    );
    final tooltip = television ? null : widget.tooltip;
    _followKeyboardFocus(state.keyboardFocus, hasTooltip: tooltip != null);

    // The content is outside the ink well's Material, so it is given the
    // text style the Material gives: the theme's body. Where no Material sits
    // above, as in an overlay, text would otherwise take the app's fallback,
    // underlined (1C Ruling 62).
    final Widget drawn = DefaultTextStyle(
      style: Theme.of(context).textTheme.bodyMedium!,
      child: widget.builder(context, state),
    );
    final Widget content;
    if (widget.kind == NfInteractionKind.row) {
      // A row never scales: no scale is built for it (1C-8 review).
      content = drawn;
    } else {
      final Duration scaleDuration;
      if (reduced) {
        scaleDuration = Duration.zero;
      } else if (!television) {
        scaleDuration = motion.artHover;
      } else if (state.pressed || state.okHeld) {
        scaleDuration = motion.okHeld;
      } else {
        scaleDuration = motion.tvScale;
      }
      const key = ValueKey<String>('nf.scale');
      final scale = _scale(state, tokens, reduced);
      content = switch (widget.tvReach) {
        final reach? when television => NfGrowth(
          key: key,
          reach: reach,
          most: tokens.sizes.tvControlScale,
          scale: scale,
          duration: scaleDuration,
          curve: motion.standardCurve,
          child: drawn,
        ),
        _ => AnimatedScale(
          key: key,
          scale: scale,
          duration: scaleDuration,
          curve: television ? motion.standardCurve : motion.artHoverCurve,
          child: drawn,
        ),
      };
    }
    final layerColor =
        widget.layerColor ??
        (widget.danger ? tokens.colors.dangerText : tokens.colors.text1);
    final ink = Material(
      type: MaterialType.transparency,
      child: InkWell(
        focusNode: _node,
        autofocus: widget.autofocus,
        canRequestFocus: enabled,
        // Always a callback while enabled: an ink well with none takes no
        // focus, and a control with options alone must take it for its keys.
        onTap: enabled ? _handleTap : null,
        // So a screen reader is offered no tap that does nothing, and a tap
        // that does nothing makes no sound.
        excludeFromSemantics: !tappable,
        enableFeedback: tappable,
        onFocusChange: _handleFocusChange,
        onHighlightChanged: _handleHighlightChanged,
        customBorder: widget.inkShape ?? widget.shape,
        // The ring of a control that is off shows a keyboard where it is.
        overlayColor: television || widget.off
            ? _noLayer
            : _layer(
                layerColor,
                tokens.states,
                tappable: tappable,
                artwork: widget.kind == NfInteractionKind.artwork,
              ),
        // A TV's layer is clear, and fading it would only ask for frames.
        hoverDuration: television ? Duration.zero : motion.stateLayer,
        splashFactory: television || reduced || !tappable
            ? NoSplash.splashFactory
            : InkRipple.splashFactory,
      ),
    );
    // Mounted by device class, never by focus: mounting it on focus would
    // build the content anew (1C Ruling 51).
    final placement = _ringPlacement(television);
    // The ink lies above the content, so its layer and ripple show over an
    // opaque surface or artwork. It fills the content's box, unscaled, and
    // takes every pointer that lands in the box: nothing in the content does
    // (1C Ruling 58). An outset grows it past the box, for ink that covers a
    // card's grown art (1C Ruling 84); either way it is a `Positioned`, so
    // the ink well is kept when the outset comes or goes.
    final outset = widget.inkOutset;
    Widget result = Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        content,
        if (outset == null)
          Positioned.fill(child: ink)
        else
          Positioned.directional(
            textDirection: Directionality.of(context),
            start: -outset.start,
            top: -outset.top,
            end: -outset.end,
            bottom: -outset.bottom,
            child: ink,
          ),
        if (placement != null)
          Positioned.fill(
            child: NfFocusRing(
              visible: state.keyboardFocus,
              shape: widget.shape,
              placement: placement,
              child: const SizedBox.expand(),
            ),
          ),
      ],
    );
    result = MouseRegion(
      onEnter: _handleEnter,
      onExit: _handleExit,
      child: result,
    );
    if (tooltip != null) {
      result = Tooltip(
        key: _tooltipKey ??= GlobalKey<TooltipState>(),
        message: tooltip,
        // Kept out of semantics: the name of a control is its [semanticLabel].
        // A tooltip's own semantics are a separate field that iOS joins to the
        // label, which says a name twice, and that macOS, Windows and Linux
        // do not read, which leaves a control named by it alone with none
        // (1C Ruling 64).
        excludeFromSemantics: true,
        // A long press is for the options when there are any: the tooltip's
        // own would take it wherever the system's long-press time is 500 ms
        // or more.
        triggerMode: widget.onOptions == null
            ? null
            : TooltipTriggerMode.manual,
        child: result,
      );
    }
    result = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _handleKey,
      child: result,
    );
    if (widget.onOptions != null) {
      result = OptionsRegion(
        enabled: enabled,
        onOptions: _handleOptions,
        child: result,
      );
    }
    final stopId = widget.stopId;
    if (stopId != null) {
      result = FocusStop(
        id: stopId,
        focusNode: _node,
        order: widget.order,
        child: result,
      );
    }
    final adjustable = widget.adjustable;
    // Outermost, so the control's own first render object holds its node:
    // what asks a control for its semantics finds its own, and not the node of
    // whatever is above it. Nothing between adds semantics: the key observer,
    // the options region and the stop each add none (1C Ruling 87).
    final checked = widget.checked;
    final ticks = checked != CheckedState.none;
    return Semantics(
      container: true,
      // One of the three: see [NfInteractive.toggled] and
      // [NfInteractive.checked], and [NfInteractive.adjustable].
      button: widget.toggled == null && !ticks && adjustable == null,
      slider: adjustable == null ? null : true,
      value: adjustable?.value,
      increasedValue: adjustable?.increased,
      decreasedValue: adjustable?.decreased,
      onIncrease: enabled && !widget.off ? adjustable?.onIncrease : null,
      onDecrease: enabled && !widget.off ? adjustable?.onDecrease : null,
      toggled: widget.toggled,
      checked: ticks ? checked == CheckedState.isTrue : null,
      mixed: ticks ? checked == CheckedState.mixed : null,
      enabled: enabled && !widget.off,
      selected: widget.selected,
      label: widget.semanticLabel,
      onLongPress: widget.onOptions == null || !enabled
          ? null
          : _handleSemanticsLongPress,
      onDidGainAccessibilityFocus: enabled
          ? readerFocusOf(context, _node)
          : null,
      child: result,
    );
  }
}
