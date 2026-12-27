import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier, ValueListenable;
import 'package:flutter/widgets.dart'
    show
        Axis,
        BuildContext,
        ScrollMetrics,
        ScrollNotification,
        ScrollUpdateNotification,
        ValueNotifier;

/// How the page under the navigation chrome is scrolling, as far as the chrome
/// cares: the phone pill shrinks, and the landscape pill hides, after 24 dp of
/// travel down, and both come back after as much up and at the top of the page.
/// The wordmark beside a top pill goes once the page has left its top, and
/// comes back there alone ([leftTop]). The status bar is backed while the page is
/// off its top at all ([offTop]).
///
/// ## What counts
///
/// The shell hands it what the lists of the tab's root page tell ([handle]):
/// their scrolls, and their new measures, each as a scroll that moved nothing
/// (`ScrollMetricsNotification.asScrollUpdate`). Only the page's own list
/// counts: a notification counts when it is about a vertical scrollable, and is
/// at depth 0, which means no other scrollable lies between it and the shell. A
/// rail of cards that scrolls sideways, or a list inside a card, never moves the
/// chrome.
///
/// ## The rule
///
/// Both ways take [shrinkAfter], counted from where the page turned, so that
/// what a finger does as it lifts, a pixel or two back, changes nothing (the
/// owner, 27 December 2026: after a short scroll the pill grew again by itself).
/// - **Down.** Once the page is [shrinkAfter] below the highest place it had
///   since the chrome came back, the chrome is [shrunk] and [hidden]: both are
///   set together, and the pill that is drawn reads the one it needs.
/// - **Up.** Once the page is [shrinkAfter] above the lowest place it had since
///   the chrome gave way, both are cleared.
/// - **The top.** A page whose offset is 0 or less, the end of a bounce on iOS
///   included, clears both and the count, whether a scroll took it there or a
///   layout did, as of a new list. A move that ends there never counts, even
///   when it is a move down.
/// - **The page's own range.** Only a scroll between the page's top and its end
///   counts. The rebound from past the end, on iOS or after a list grew
///   shorter, is no move up, and neither is a place that a layout corrected.
///
/// Listeners are told when [shrunk] and [hidden] change, and at no other time,
/// so a page that scrolls makes the shell rebuild its chrome and nothing else.
/// [leftTop], [offTop] and [hides] have listeners of their own.
///
/// ## Away from the top
///
/// A list has left its top once it is [shrinkAfter] from it, however it got
/// there, and until it is back at 0. It is off its top anywhere but at 0: on an
/// upright phone the pages start their first line 8 dp under the status bar, so
/// that line is under the bar long before the 24 dp. A page may have two lists
/// side by side, as Settings in a wide window, so each holds of the page while
/// it does of any of its lists.
///
/// The shell calls [changePage] when the tab changes: the tab it shows is a
/// page of its own, and it starts with the pills as they are at rest, and
/// [leftTop] and [offTop] as that page left them.
class ChromeScrollState extends ChangeNotifier {
  /// A state that gives way after [shrinkAfter] dp down, and comes back after
  /// as much up.
  ChromeScrollState({this.shrinkAfter = 24});

  /// How far the page moves down before the chrome gives way, and up before it
  /// is back. The kit's figure is `NfSizes.shrinkAfter`, which the shell passes,
  /// because the state knows no theme; it is 24 dp when it is not told.
  final double shrinkAfter;

  /// How far the page is from where it turned: below its highest place while the
  /// chrome is there, above its lowest while the chrome has given way.
  double _travel = 0;

  /// Whether the page has gone down far enough: the one fact that [shrunk] and
  /// [hidden] both tell.
  bool _down = false;

  /// Whether the phone pill is shrunk.
  bool get shrunk => _down;

  /// Whether the landscape pill is hidden.
  bool get hidden => _down;

  /// [hidden], for a page whose own pill goes and comes with the landscape pill.
  ValueListenable<bool> get hides => _hides;
  final ValueNotifier<bool> _hides = ValueNotifier(false);

  /// Whether the page has left its top, by [shrinkAfter] at the least.
  ValueListenable<bool> get leftTop => _leftTop;
  late final _Away _leftTop = _Away(from: shrinkAfter);

  /// Whether the page is off its top, however little.
  ValueListenable<bool> get offTop => _offTop;
  final _Away _offTop = _Away(from: 0);

  /// Reads one scroll notification. It always returns false, so the
  /// notification keeps bubbling for whoever else is listening.
  bool handle(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (notification.depth != 0 || metrics.axis != Axis.vertical) return false;
    _leftTop.note(notification.context, metrics.pixels);
    _offTop.note(notification.context, metrics.pixels);
    if (metrics.pixels <= 0) {
      _set(down: false);
      return false;
    }
    if (notification is! ScrollUpdateNotification) return false;
    final by = _within(metrics, notification.scrollDelta ?? 0);
    _travel = math.max(0, _travel + (_down ? -by : by));
    if (_travel >= shrinkAfter) _set(down: !_down);
    return false;
  }

  /// How much of a move by [delta] that ended where [metrics] are lay between
  /// the page's top and its end.
  static double _within(ScrollMetrics metrics, double delta) {
    final end = math.max(0.0, metrics.maxScrollExtent);
    return metrics.pixels.clamp(0.0, end) -
        (metrics.pixels - delta).clamp(0.0, end);
  }

  /// Puts the chrome as it is at rest for the page [to], which shows from now
  /// on in the place of [from]: the pills full size and shown, with no travel
  /// counted, and [leftTop] and [offTop] as [to] last had them, since a page
  /// comes back where it was left. It tells nobody of what stays as it is.
  void changePage({required Object from, required Object to}) {
    _set(down: false);
    _leftTop.changePage(from: from, to: to);
    _offTop.changePage(from: from, to: to);
  }

  @override
  void dispose() {
    _hides.dispose();
    _leftTop.dispose();
    _offTop.dispose();
    super.dispose();
  }

  /// Sets [_down], and starts the count again.
  void _set({required bool down}) {
    _travel = 0;
    if (_down == down) return;
    _down = down;
    _hides.value = down;
    notifyListeners();
  }
}

/// Whether any list of the page on show is away from its top: once it stands
/// [from] dp down, and until it is back at 0.
class _Away extends ValueNotifier<bool> {
  _Away({required this.from}) : super(false);

  /// How far down a list is away, in dp: 0 for anywhere but at its top.
  final double from;

  /// The lists that are away, each by its own context, and null for what a page
  /// that came back is known to have left, until one of its lists tells.
  final Set<BuildContext?> _lists = {};

  /// The pages that were away as another took their place.
  final Set<Object> _pages = {};

  /// Notes that [list] stands at [pixels], and forgets the lists that have
  /// gone.
  void note(BuildContext? list, double pixels) {
    _lists.removeWhere((away) => !(away?.mounted ?? false));
    if (pixels <= 0) {
      _lists.remove(list);
    } else if (pixels >= from) {
      _lists.add(list);
    }
    value = _lists.isNotEmpty;
  }

  /// Takes up the page [to] as it was left, in the place of [from].
  void changePage({required Object from, required Object to}) {
    value ? _pages.add(from) : _pages.remove(from);
    _lists.clear();
    if (_pages.contains(to)) _lists.add(null);
    value = _lists.isNotEmpty;
  }
}
