/// A scroll view that tells its measures again as it shows again (plan 3S, Task
/// 3S-14).
library;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

/// Tells the measures of [controller]'s scroll view, which [child] holds, once
/// more as it shows again after something covered it: a page, or a panel in its
/// place. It stayed laid out meanwhile, so it has no new ones to tell, and a
/// phone's pill would stay as the list over it left it, over a page at its top.
///
/// It hears that through the ticker mode's notifier, not as a dependency, so
/// neither the cover nor its going builds [child] again.
class ToldWhenShown extends StatefulWidget {
  const ToldWhenShown({
    super.key,
    required this.controller,
    this.onShown,
    required this.child,
  });

  /// The scroll view's controller.
  final ScrollController controller;

  /// Runs as it shows again, once that frame is laid out: for what was held
  /// back while something covered it.
  final VoidCallback? onShown;

  final Widget child;

  @override
  State<ToldWhenShown> createState() => _ToldWhenShownState();
}

class _ToldWhenShownState extends State<ToldWhenShown> {
  ValueListenable<TickerModeData>? _tickerMode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _listen();
  }

  @override
  void activate() {
    super.activate();
    _listen();
  }

  @override
  void dispose() {
    _tickerMode?.removeListener(_changed);
    super.dispose();
  }

  void _listen() {
    final tickerMode = TickerMode.getValuesNotifier(context);
    if (identical(tickerMode, _tickerMode)) return;
    _tickerMode?.removeListener(_changed);
    _tickerMode = tickerMode..addListener(_changed);
  }

  /// Covered, or shown again: then once that frame is laid out.
  void _changed() {
    if (!(_tickerMode?.value.enabled ?? false)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onShown?.call();
      final controller = widget.controller;
      if (!controller.hasClients) return;
      final position = controller.position;
      final from = position.context.notificationContext;
      if (from == null || !position.hasContentDimensions) return;
      ScrollMetricsNotification(
        metrics: position.copyWith(),
        context: from,
      ).dispatch(from);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
