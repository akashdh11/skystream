import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show OverlayIntent;
import '../focus/focus_engine.dart' show FocusEngine, afterFrameFocus;
import '../focus/focus_group.dart' show FocusEntry, FocusGroup, FocusGroupKind;
import '../focus/focus_memory.dart' show FocusMemory;
import '../input/input_modality.dart' show InputModality;
import '../kit/controls/nf_button.dart' show NfButton;
import '../kit/controls/nf_icon_button.dart' show NfIconButton;
import '../kit/icons/nf_icons.dart' show NfIcons;
import 'nf_adaptive.dart' show showNfAdaptive;
import 'nf_presenters.dart' show showNfFullScreen;

/// The id of the group that holds what somebody else draws.
const String _insideId = 'window.inside';

/// Opens a window whose inside is not the app's own: somebody else's code says
/// what [builder] draws, when it goes, and whether it answers at all. The frame
/// is the app's, and there is always a way out of it.
///
/// It is a sheet on a phone, a dialog on a tablet and a desktop, at most 640
/// high, and a panel on a TV, as a form is (`showNfAdaptive`); or, when
/// [fullScreen], the whole window on every device. It completes with the value
/// that pops it. It never pops itself: who opened it takes it away once what it
/// shows has ended.
///
/// ## The way out
///
/// One button, [exit]'s, stands at the end of the heading. It is outside of what
/// [builder] draws, which can neither cover it nor scroll it away. It asks the
/// window to close, and once the window has stood for [NfWindowExit.forceAfter]
/// after that, "Force close" takes its place. Back and Esc do what the button
/// does, unless [NfWindowExit.onBack] has a use for them first. A tap outside
/// and a drag close nothing, since the window may hold something half done.
///
/// ## Focus
///
/// For a remote and a keyboard the focus starts on the first control inside, and
/// ↑ from the top of the inside gets to the button. While nothing inside takes
/// the focus the button has it, and gives it to the first control that comes,
/// unless the window was asked to close by then. "Force close" keeps the focus
/// if the button had it, and doesn't take it otherwise.
///
/// ## For a screen reader
///
/// [title] names the window as it opens, and "Force close" is live text, told of
/// as it takes the button's place and wherever the focus is.
///
/// With [scrollable] false the content brings its own scroll view. A full screen
/// never has one of its own, and its content keeps clear of the sides itself
/// (`NfFullScreenSurface`).
Future<T?> showNfWindow<T>(
  BuildContext context, {
  required String title,
  required NfWindowExit exit,
  required WidgetBuilder builder,
  bool fullScreen = false,
  bool scrollable = true,
}) {
  final end = _Exit(exit);
  Widget inside(BuildContext context) => FocusGroup(
    id: _insideId,
    kind: FocusGroupKind.panel,
    entry: FocusEntry.remembered,
    // Ahead of the button, which stands above it: the focus starts here.
    order: 0,
    // Nobody else's arrows get out of here by themselves.
    onEdge: (direction) =>
        direction == TraversalDirection.up &&
        FocusEngine.of(context)
            .focusStop(FocusMemory.routeKeyOf(context), exit.stopId),
    child: Builder(builder: builder),
  );
  return fullScreen
      ? showNfFullScreen<T>(
          context,
          title: title,
          end: end,
          dismissible: false,
          builder: inside,
        )
      : showNfAdaptive<T>(
          context,
          intent: OverlayIntent.form,
          title: title,
          end: end,
          dismissible: false,
          scrollable: scrollable,
          builder: inside,
        );
}

/// The way out of a window ([showNfWindow]): what its button says, and what it
/// does.
@immutable
final class NfWindowExit {
  const NfWindowExit({
    required this.label,
    required this.forceLabel,
    required this.closing,
    required this.forceAfter,
    required this.onClose,
    required this.onForce,
    this.onBack,
    this.stopId = 'window.close',
  });

  /// The name of the button while it asks: "Close". A × shows it.
  final String label;

  /// What the button says once it forces: "Force close".
  final String forceLabel;

  /// Whether the window was asked to close and still stands. The caller says so,
  /// whoever asked.
  final ValueListenable<bool> closing;

  /// How long after [closing] turned true the button forces.
  final Duration forceAfter;

  /// Asks the window to close. Not called again while it is [closing].
  final VoidCallback onClose;

  /// Ends the window, whether what is in it answers or not.
  final VoidCallback onForce;

  /// Hears of Back and Esc before the button does, and says whether that was all
  /// there was to do: true when a dialog that the inside has open took it. Null
  /// for a window whose Back is always the button.
  final bool Function()? onBack;

  /// The id of the button's focus stop, the same whatever it says.
  final String stopId;
}

/// The button of a window, which has the clock, and Back.
class _Exit extends StatefulWidget {
  const _Exit(this.exit);

  final NfWindowExit exit;

  @override
  State<_Exit> createState() => _ExitState();
}

class _ExitState extends State<_Exit> {
  /// The one node of both faces of the button, so that the focus stays as one
  /// takes the other's place.
  final FocusNode _node = FocusNode(debugLabel: 'NfWindowExit');

  ModalRoute<Object?>? _route;
  FocusScopeNode? _scope;
  bool _focusVisible = false;

  /// Whether the focus waits on the button for the first control inside.
  bool _waits = false;

  /// Runs from the moment the window is asked to close.
  Timer? _patience;

  /// Whether the button forces.
  bool _forces = false;

  @override
  void initState() {
    super.initState();
    _node.addListener(_waitForInside);
    widget.exit.closing.addListener(_follow);
    _follow();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _scope = FocusScope.of(context);
    _focusVisible = InputModality.of(context).focusVisible;
  }

  @override
  void didUpdateWidget(_Exit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.exit.closing, widget.exit.closing)) return;
    oldWidget.exit.closing.removeListener(_follow);
    widget.exit.closing.addListener(_follow);
    _follow();
  }

  @override
  void dispose() {
    widget.exit.closing.removeListener(_follow);
    _patience?.cancel();
    _node.dispose();
    super.dispose();
  }

  /// Starts the clock as the window is asked to close, and puts it back when it
  /// no longer is: it has ended, or stays after all.
  void _follow() {
    if (widget.exit.closing.value) {
      _patience ??= Timer(widget.exit.forceAfter, _overdue);
      return;
    }
    _patience?.cancel();
    _patience = null;
    if (_forces) setState(() => _forces = false);
  }

  void _overdue() {
    // On its way out already: nobody has to force anything.
    if (!(_route?.isActive ?? true)) return;
    setState(() => _forces = true);
  }

  void _press() {
    if (_forces) {
      widget.exit.onForce();
    } else if (!widget.exit.closing.value) {
      widget.exit.onClose();
    }
  }

  void _back() {
    if (widget.exit.onBack?.call() ?? false) return;
    _press();
  }

  /// Whether nothing else in the window takes the focus.
  bool get _isAlone =>
      !(_scope?.traversalDescendants.any((node) => node != _node) ?? false);

  /// While the button is all there is to stand on, the focus waits on it for the
  /// first control to come. The engine's own wait would end with the next key,
  /// and here a key leads nowhere: so the button looks after each frame, which
  /// it doesn't ask for.
  void _waitForInside() {
    if (_waits || !_mayLeave || !_isAlone) return;
    _waits = true;
    afterFrameFocus(_goInside);
  }

  void _goInside() {
    _waits = false;
    if (!mounted || !_mayLeave) return;
    if (_isAlone) return _waitForInside();
    final engine = FocusEngine.of(context);
    if (engine.requestEntry(_insideId)) return;
    // Nothing there that the arrows know: it doesn't wait for more.
    engine.cancelEntry();
  }

  /// Whether the focus is on the button for want of anything better.
  bool get _mayLeave =>
      _node.hasPrimaryFocus && _focusVisible && !widget.exit.closing.value;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    // One node for a screen reader too, whose own focus is on it still when the
    // button changes. "Force close" is live: it is told of as it comes.
    child: MergeSemantics(
      child: Semantics(
        liveRegion: _forces,
        child: _forces
            ? NfButton(
                label: widget.exit.forceLabel,
                danger: true,
                focusNode: _node,
                stopId: widget.exit.stopId,
                onPressed: _press,
              )
            : NfIconButton(
                icon: NfIcons.close,
                tooltip: widget.exit.label,
                focusNode: _node,
                stopId: widget.exit.stopId,
                onPressed: _press,
              ),
      ),
    ),
  );
}
