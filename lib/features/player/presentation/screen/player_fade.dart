import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfMotion;

/// [child] while it is [shown], with 200 ms of fading before and after where it
/// [moves]. Once it has gone it isn't in the tree.
class PlayerFade extends StatefulWidget {
  const PlayerFade({
    super.key,
    required this.shown,
    required this.moves,
    this.isNew = false,
    this.onGone,
    required this.child,
  });

  /// Whether anything fades on [device]: not on a TV, not on a [weak] computer,
  /// and not for somebody who has asked for less motion.
  static bool on(
    BuildContext context,
    DeviceClass device, {
    required bool weak,
  }) =>
      device != DeviceClass.tv &&
      !holdsStill(device, weak: weak) &&
      !NfMotion.reduced(context);

  /// Whether [device] is too [weak] to move anything over a film. A phone and a
  /// tablet never are: there the system puts the film and the app together.
  static bool holdsStill(DeviceClass device, {required bool weak}) =>
      weak && (device == DeviceClass.tv || device == DeviceClass.desktop);

  final bool shown;
  final bool moves;

  /// Whether it fades in too where it is [shown] from the first: it wasn't there
  /// before.
  final bool isNew;

  /// It has faded out, and nothing is left of it.
  final VoidCallback? onGone;
  final Widget child;

  @override
  State<PlayerFade> createState() => _PlayerFadeState();
}

class _PlayerFadeState extends State<PlayerFade>
    with SingleTickerProviderStateMixin {
  late final _opacity = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: widget.shown && !_fadesIn ? 1 : 0,
  )..addStatusListener(_onStatus);

  bool get _fadesIn => widget.isNew && widget.shown && widget.moves;

  @override
  void initState() {
    super.initState();
    if (_fadesIn) _opacity.forward();
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || !mounted) return;
    setState(() {});
    widget.onGone?.call();
  }

  @override
  void didUpdateWidget(PlayerFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shown == widget.shown) return;
    if (!widget.moves) {
      // Its status tells nobody anything new: this is a build already.
      _opacity
        ..removeStatusListener(_onStatus)
        ..value = widget.shown ? 1 : 0
        ..addStatusListener(_onStatus);
    } else if (widget.shown) {
      _opacity.forward();
    } else {
      _opacity.reverse();
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.shown && _opacity.isDismissed) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: !widget.shown,
      child: ExcludeFocus(
        excluding: !widget.shown,
        child: FadeTransition(opacity: _opacity, child: widget.child),
      ),
    );
  }
}
