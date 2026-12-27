import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show FocusStop;

/// A focus stop for tests: a box of a set size that owns its [FocusNode], is
/// registered under [id] and can grow while it has focus.
///
/// Put them in rows, columns and lists to lay out what the focus engine moves
/// over, and find a box by [boxKey]. `focusedStopId` and `expectFocus` name them
/// by [id].
///
/// It is built like a real control, a [FocusStop] around the [Focus] that owns
/// the node, with the scale below that `Focus`. The node measures the layout
/// box, so a stop that is drawn larger while it has focus is measured as it was.
class TestStop extends StatefulWidget {
  const TestStop(
    this.id, {
    super.key,
    this.autofocus = false,
    this.size = const Size(100, 100),
    this.focusedScale = 1.0,
    this.order,
    this.onActivate,
    this.child,
  });

  /// The id the stop is registered under.
  final String id;

  /// Whether the stop takes focus when it first appears, as Flutter's own
  /// autofocus does: not when its scope already has a focused child.
  final bool autofocus;

  /// The size of the box.
  final Size size;

  /// How many times as big the box is drawn, around its centre, while the stop
  /// has focus. Its layout, and the box its node measures, stay as they are.
  final double focusedScale;

  /// The stop's logical position in its group, as [FocusStop.order] takes it.
  final int? order;

  /// Called once when an activation key reaches the stop: OK, Enter or Space.
  ///
  /// Null leaves the key to the actions above the stop.
  final VoidCallback? onActivate;

  /// Drawn inside the box.
  final Widget? child;

  /// The key of the box of the stop whose id is [id].
  static Key boxKey(String id) => ValueKey<String>('box:$id');

  @override
  State<TestStop> createState() => _TestStopState();
}

class _TestStopState extends State<TestStop> {
  final FocusNode _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: <Type, Action<Intent>>{
        if (widget.onActivate != null)
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onActivate?.call();
              return null;
            },
          ),
      },
      child: FocusStop(
        id: widget.id,
        focusNode: _node,
        order: widget.order,
        child: Focus(
          focusNode: _node,
          autofocus: widget.autofocus,
          child: ListenableBuilder(
            listenable: _node,
            builder: (context, box) => Transform.scale(
              scale: _node.hasFocus ? widget.focusedScale : 1.0,
              child: box,
            ),
            child: SizedBox.fromSize(
              key: TestStop.boxKey(widget.id),
              size: widget.size,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
