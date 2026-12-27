import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfMotion;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/common/navigation/landscape_pill.dart';
import 'package:skystream/common/navigation/pill_line_start.dart';
import 'package:skystream/common/widgets/wordmark.dart';

/// The app's wordmark at the start of the line on which the shell's top pill
/// lies, over every tab of a sideways phone, a tablet and a desktop (plan 3I,
/// decision 25). An upright phone has Home's own, and a TV none.
///
/// - **Its room** is what the pill leaves beside it, worked out from the window
///   and never measured ([beforeTopPill]): it stands there whole, else as its
///   mark alone, else not at all.
/// - **It shows while the page is at its top,** as the headers beside it do,
///   which scroll away with the page ([leftTop]). It comes back at the top
///   alone, and not on the way up, as the pill does.
/// - **It gives way to a page's own part** in the same place ([lineStart]), as
///   Home's status on a sideways phone, and to Home's own wordmark in a split
///   screen: at once, so that no frame has both.
///
/// Its coming and going paints again and builds nothing. Under Reduce Motion it
/// has no fade, nor has it when the [tab] changes: another page is on show.
///
/// It is no stop and no button, a tap there reaches the page, and a screen
/// reader hears nothing of it: the app's name is no news on every tab.
class ShellWordmark extends StatefulWidget {
  /// The wordmark over [tab], [start] in from the window's side.
  const ShellWordmark({
    super.key,
    required this.tab,
    required this.start,
    required this.leftTop,
    required this.lineStart,
  });

  /// The tab on show.
  final AppDestination tab;

  /// How far in from the window's side it starts.
  final double start;

  /// Whether the page has left its top (`ChromeScrollState.leftTop`).
  final ValueListenable<bool> leftTop;

  /// Who has the place.
  final PillLineStart lineStart;

  @override
  State<ShellWordmark> createState() => _ShellWordmarkState();
}

class _ShellWordmarkState extends State<ShellWordmark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(
    vsync: this,
    value: _shows ? 1 : 0,
  );

  bool get _shows => !widget.leftTop.value && !widget.lineStart.taken;

  @override
  void initState() {
    super.initState();
    widget.leftTop.addListener(_follow);
    widget.lineStart.addListener(_follow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown.duration = NfMotion.reduced(context)
        ? Duration.zero
        : context.nf.motion.standard;
  }

  @override
  void didUpdateWidget(ShellWordmark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.leftTop, oldWidget.leftTop)) {
      oldWidget.leftTop.removeListener(_follow);
      widget.leftTop.addListener(_follow);
    }
    if (!identical(widget.lineStart, oldWidget.lineStart)) {
      oldWidget.lineStart.removeListener(_follow);
      widget.lineStart.addListener(_follow);
    }
    if (widget.tab != oldWidget.tab) _shown.value = _shows ? 1 : 0;
  }

  @override
  void dispose() {
    widget.leftTop.removeListener(_follow);
    widget.lineStart.removeListener(_follow);
    _shown.dispose();
    super.dispose();
  }

  /// Runs in a build too, so it only moves [_shown], which paints.
  void _follow() {
    if (widget.lineStart.taken) {
      _shown.value = 0;
    } else if (_shows) {
      _shown.forward();
    } else {
      _shown.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = beforeTopPill(context) - widget.start;
    final whole = Wordmark.widthOf(context) <= room;
    if (!whole && Wordmark.markWidth > room) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: _shown.drive(
            CurveTween(curve: context.nf.motion.standardCurve),
          ),
          child: Wordmark(markOnly: !whole),
        ),
      ),
    );
  }
}
