import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfMotion;
import 'package:sky_core/sky_core.dart' show AppDestination;

/// What the shell lays behind the system's status bar, over the root page of
/// every tab on a phone and a tablet (plan 3I, Task 3I-13): a shade of the
/// page's own ground, so that the clock and the signs can be read over what has
/// scrolled under them. It is as high as the bar and no higher, 80 % at the
/// window's edge, and runs out in the bar's last fifth, under the clock's feet
/// (the owner, 26 December 2026: it was solid, with 12 dp more below). What
/// passes is still seen, faintly.
///
/// - **It shows while the page is off its top** ([offTop]). At the top there is
///   nothing: a hero's picture reaches the window's edge, and has its own shade
///   there (`NfHero`).
/// - **A view with no bar has none,** as a TV's or a desktop's.
///
/// It lies under the pill and the wordmark, and goes and comes back with them as
/// a page is pushed over the root. It fades, which paints and builds nothing
/// but itself; under Reduce Motion it has no fade, nor has it when the [tab]
/// changes: another page is on show.
///
/// It takes no tap, which reaches the page, and a screen reader hears nothing
/// of it.
class ShellBarBacking extends StatefulWidget {
  /// The backing over [tab].
  const ShellBarBacking({super.key, required this.tab, required this.offTop});

  /// The tab on show.
  final AppDestination tab;

  /// Whether the page is off its top (`ChromeScrollState.offTop`).
  final ValueListenable<bool> offTop;

  @override
  State<ShellBarBacking> createState() => _ShellBarBackingState();
}

/// How dark it is down the bar. White words read 4.5 : 1 over a white picture
/// down to four fifths of it. The clock stands in the bar's middle and is about
/// 10 dp high, the battery 12, so in a bar of 24 dp, the lowest there is, their
/// feet are higher than that.
const List<(double, double)> _stops = [
  (0, .8),
  (.5, .74),
  (.8, .58),
  (.92, .2),
  (1, 0),
];

/// The ground of the system's signs in the page's own colour, [ground], over
/// whatever scrolls by under them.
LinearGradient barBacking(Color ground) => LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [for (final (_, alpha) in _stops) ground.withValues(alpha: alpha)],
  stops: [for (final (at, _) in _stops) at],
);

class _ShellBarBackingState extends State<ShellBarBacking>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(
    vsync: this,
    value: widget.offTop.value ? 1 : 0,
  );

  @override
  void initState() {
    super.initState();
    widget.offTop.addListener(_follow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown.duration = NfMotion.reduced(context)
        ? Duration.zero
        : context.nf.motion.standard;
  }

  @override
  void didUpdateWidget(ShellBarBacking oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.offTop, oldWidget.offTop)) {
      oldWidget.offTop.removeListener(_follow);
      widget.offTop.addListener(_follow);
    }
    if (widget.tab != oldWidget.tab) _shown.value = widget.offTop.value ? 1 : 0;
  }

  @override
  void dispose() {
    widget.offTop.removeListener(_follow);
    _shown.dispose();
    super.dispose();
  }

  /// Runs in a build too, so it only moves [_shown], which paints.
  void _follow() => widget.offTop.value ? _shown.forward() : _shown.reverse();

  @override
  Widget build(BuildContext context) {
    final bar = MediaQuery.viewPaddingOf(context).top;
    if (bar <= 0) return const SizedBox.shrink();
    final tokens = context.nf;
    final ground = tokens.colors.base;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: _shown.drive(CurveTween(curve: tokens.motion.standardCurve)),
          child: SizedBox(
            height: bar,
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: barBacking(ground)),
            ),
          ),
        ),
      ),
    );
  }
}
