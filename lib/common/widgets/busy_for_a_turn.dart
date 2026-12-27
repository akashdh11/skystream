import 'dart:async' show Timer;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext;

/// Keeps a button that shows its own work [busy] for one turn of its spinner at least
/// (the owner, 29 December 2026: Refresh is the loader itself): work that is done at once
/// would only flicker, and nobody would see that the press did something.
class BusyForATurn extends StatefulWidget {
  const BusyForATurn({super.key, required this.busy, required this.builder});

  /// Whether the work goes on.
  final bool busy;

  /// The button, and what else tells of its work, while that goes on or its spinner has
  /// yet to come round.
  final Widget Function(BuildContext context, bool busy) builder;

  @override
  State<BusyForATurn> createState() => _BusyForATurnState();
}

class _BusyForATurnState extends State<BusyForATurn> {
  /// Runs for the spinner's first turn.
  Timer? _turn;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.busy && _turn == null) _begin();
  }

  @override
  void didUpdateWidget(BusyForATurn oldWidget) {
    super.didUpdateWidget(oldWidget);
    // One that begins again within the turn goes on turning.
    if (widget.busy && !oldWidget.busy && !(_turn?.isActive ?? false)) _begin();
  }

  void _begin() => _turn = Timer(context.nf.motion.spinnerTurn, () {
    if (!widget.busy) setState(() {});
  });

  @override
  void dispose() {
    _turn?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.busy || (_turn?.isActive ?? false));
}
