import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart'
    show
        LongPressGestureRecognizer,
        LongPressStartDetails,
        PointerDeviceKind,
        TapGestureRecognizer,
        TapUpDetails,
        kLongPressTimeout;
import 'package:flutter/widgets.dart';

import 'input_modality.dart';
import 'options_key_handler.dart';

/// Asks for the options of what is inside it, however the person asks.
///
/// Options are what a card or a row offers beside its main action: the menu
/// behind a long press. The ways to ask are the same everywhere:
///
/// * a touch or a stylus held for the system's long-press time, which
///   [InputModality] knows, with the platform's long-press feedback. On a TV a
///   mouse button held does the same, because an air mouse has no right
///   button. On a desktop a click held on a card opens nothing;
/// * a right click;
/// * on a remote, OK held until the first key repeat;
/// * the Menu key;
/// * Shift+F10.
///
/// A pointer reports where it is, in global coordinates, so a menu can open
/// beside it. A key reports `null`: the menu opens by the focused control.
///
/// **Activation moves to the release.** An activation key ([isActivationKey])
/// cannot activate as it goes down, or holding it for options would activate
/// first. So with a region around it, the key activates when it comes up, by
/// calling [onActivate] or, when that is null, by activating the control that
/// has focus, as the key would have done alone. A key held to its first repeat
/// asks for options and never activates. [OptionsKeyHandler] has the rule.
///
/// [onHeldChanged] is for the look of OK held down: true as the key goes down,
/// false as it comes up, as options are asked for, or as focus leaves.
///
/// The region draws nothing and adds no focus stop: its [Focus] cannot take
/// focus and is skipped by traversal, and it hears the keys of the control that
/// has focus below it. Keep it off text fields, whose Space and Enter it would
/// take.
///
/// It adds no semantics either. A control with options gives its own
/// [Semantics] an `onLongPress` that calls [onOptions] with null, so that a
/// screen reader can ask too. (A [RawGestureDetector] left to itself would
/// offer a tap that does nothing.)
///
/// [enabled] false turns it all off, for a control that is disabled (1C Ruling
/// 60).
class OptionsRegion extends StatefulWidget {
  const OptionsRegion({
    super.key,
    required this.child,
    required this.onOptions,
    this.onActivate,
    this.onHeldChanged,
    this.enabled = true,
  });

  /// The widget the options are for.
  final Widget child;

  /// Called when options are asked for: with where the pointer is for a touch
  /// or a click, and with null for a key.
  final void Function(Offset? at) onOptions;

  /// Called when an activation key is released before options were asked for.
  ///
  /// Null activates the control that has focus instead.
  final VoidCallback? onActivate;

  /// Called with whether an activation key is down and still undecided between
  /// activating and asking for options, each time that changes.
  final ValueChanged<bool>? onHeldChanged;

  /// Whether the region asks for options at all.
  ///
  /// False turns it off: no long press, no right click, no key and no
  /// long-press feedback. A long press goes to the widgets around it, and an
  /// activation key acts as it would with no region. A press of OK under way
  /// is over, and [onHeldChanged] says false once the frame is done. The
  /// region stays in the tree, so what is inside keeps its state when this
  /// changes.
  final bool enabled;

  @override
  State<OptionsRegion> createState() => _OptionsRegionState();
}

class _OptionsRegionState extends State<OptionsRegion> {
  late final OptionsKeyHandler _keys;

  @override
  void initState() {
    super.initState();
    _keys = OptionsKeyHandler(
      // Read each time, so the callback is always the latest build's.
      onOptions: (_) => widget.onOptions(null),
      onActivate: widget.onActivate,
    );
  }

  @override
  void didUpdateWidget(OptionsRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _keys.onActivate = widget.onActivate;
    if (!widget.enabled && _keys.isHeld) {
      // The key's release will not be read. That is said once the frame is
      // done, because the callback may rebuild widgets around the region,
      // which is not allowed in the middle of a build.
      _keys.reset();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onHeldChanged?.call(false);
      });
    }
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (!widget.enabled) return KeyEventResult.ignored;
    final wasHeld = _keys.isHeld;
    final result = _keys.handle(node, event);
    _reportHeld(wasHeld);
    return result;
  }

  /// A key that is down as focus leaves comes up wherever focus went, and this
  /// region never sees it. The press is over.
  void _onFocusChange(bool hasFocus) {
    if (hasFocus) return;
    final wasHeld = _keys.isHeld;
    _keys.reset();
    _reportHeld(wasHeld);
  }

  void _reportHeld(bool wasHeld) {
    final held = _keys.isHeld;
    if (held != wasHeld) widget.onHeldChanged?.call(held);
  }

  void _onLongPressStart(LongPressStartDetails details) {
    unawaited(Feedback.forLongPress(context));
    widget.onOptions(details.globalPosition);
  }

  void _onSecondaryTapUp(TapUpDetails details) =>
      widget.onOptions(details.globalPosition);

  @override
  Widget build(BuildContext context) {
    final modality = InputModality.of(context);
    final timeout = modality.longPressTimeout;
    final pointers = modality.television
        ? _longPressPointersOnTv
        : _longPressPointers;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      // Nothing here can be focused, so there is nothing for a screen reader to
      // say about it. The control below says what it is.
      includeSemantics: false,
      onKeyEvent: _onKeyEvent,
      onFocusChange: _onFocusChange,
      child: RawGestureDetector(
        // Hit by its whole box, so what is inside need not paint all of it.
        behavior: HitTestBehavior.opaque,
        // The semantics it would add are a tap that does nothing, as only the
        // secondary button has a callback. What is inside says what it is.
        excludeFromSemantics: true,
        // Disabled, it joins no gesture, so the widgets around it get them.
        gestures: !widget.enabled
            ? const <Type, GestureRecognizerFactory>{}
            : <Type, GestureRecognizerFactory>{
                _OptionsLongPress:
                    GestureRecognizerFactoryWithHandlers<_OptionsLongPress>(
                      () => _OptionsLongPress(debugOwner: this),
                      (recognizer) => recognizer
                        ..timeout = timeout
                        ..supportedDevices = pointers
                        ..onLongPressStart = _onLongPressStart,
                    ),
                // Only the secondary button has a callback, so a primary
                // press is not this recognizer's and what is inside keeps its
                // taps.
                TapGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                      () => TapGestureRecognizer(debugOwner: this),
                      (recognizer) =>
                          recognizer.onSecondaryTapUp = _onSecondaryTapUp,
                    ),
              },
        child: widget.child,
      ),
    );
  }
}

/// The pointers whose long press asks for options: a finger, a stylus by either
/// end, and one that doesn't say what it is, as Voice Access sends it.
const Set<PointerDeviceKind> _longPressPointers = {
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
  PointerDeviceKind.unknown,
};

/// On a TV a mouse button too: an air mouse has no right button, so a hold is
/// its way in.
const Set<PointerDeviceKind> _longPressPointersOnTv = {
  ..._longPressPointers,
  PointerDeviceKind.mouse,
};

/// A long press whose time can change after it is built.
///
/// A recognizer takes its deadline when it is made, and a [RawGestureDetector]
/// keeps the recognizers it made across rebuilds. The time the region was first
/// built with would stay for good, though the app learns the system's setting
/// after some widgets are built, or the person changes it. This one reads
/// [timeout] each time a pointer goes down.
class _OptionsLongPress extends LongPressGestureRecognizer {
  _OptionsLongPress({super.debugOwner});

  Duration timeout = kLongPressTimeout;

  @override
  Duration get deadline => timeout;
}
