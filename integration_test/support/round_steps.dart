/// What Explore's and Home's screen suites share of their opt-in steps for
/// plan 3F's device round (Task 3F-18; Rulings 3F-95 and 3F-96). A run takes
/// one in its flow's place when the build passes its define, and the round's
/// script follows the lines it prints, `<suite> {"covered":"<stage>",…}` or
/// `<suite> {"capture":"<stage>",…}`: counts, stop ids, offsets and flags
/// alone. The screen holds after each line, for the round's screenshot and
/// what the round does next.
/// - [expectOptIn] fails a run at once whose defines ask for what it can't
///   give;
/// - [CoveredDrop] waits for what the round does under the title page, and
///   judges and prints each of the covered drop's stages: the walk to a card,
///   Back and the tab return are each suite's own;
/// - [TvCapture] is the capture's three stages along one rail: the walk to
///   its first card is each suite's own.
///
/// Every wait is bounded, and one that runs out names what it waited for and
/// what it saw: never an address, a query or a title.
// The printed lines are what the round reads.
// ignore_for_file: avoid_print
library;

import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FormFactor, NfFocusRing, NfRail, NfSectionHeader;
import 'package:sky_test/sky_test.dart' show findStop, focusedStopId, press;
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded, TitleLoading, TitleViewState;
import 'package:skystream/features/title/title.dart'
    show TitleScreen, titlePageOf;

/// How long the screen holds after a covered drop's line: the round reads
/// `dumpsys meminfo`, then takes a screenshot.
const _coveredHold = Duration(seconds: 6);

/// How long the screen holds after a capture's line: a screenshot.
const _captureHold = Duration(seconds: 3);

/// How long the round's trim is waited for, and each turn of the phone.
const _coveredWait = Duration(seconds: 120);
const _turnWait = Duration(seconds: 30);

/// How long the title page's load is waited for, and a press's move.
const _openBound = Duration(seconds: 60);
const _focusBound = Duration(seconds: 10);

/// How long a stage under the cover waits before its requests are counted, as
/// the suites' own steps that must ask nothing wait.
const _quiet = Duration(seconds: 3);

/// How long a press's scroll is given to end, past the kit's longest glide.
const _rest = Duration(seconds: 1);

/// How long a wait looks before it looks again.
const _step = Duration(milliseconds: 100);

/// Two places are the same within this, in dp.
const _slack = 0.5;

/// The line a TV page's row titles and first cards start on, and its header
/// where it has something there, in dp from the left edge: the rail's room, 40,
/// and the gutter, 48 (Ruling 3F-79).
const _contentLine = 88.0;

/// The most Rights along the rail, and Ups into the hero, a capture presses.
const _railPresses = 6;
const _heroPresses = 4;

/// Fails at once, naming what is wrong, unless a run on [form] can take the
/// step its defines ask for: one of `<suite>_COVERED_DROP` and
/// `<suite>_CAPTURE` at most, the covered drop on a TV or a phone, the capture
/// on a TV (Ruling 3F-95).
void expectOptIn(
  String suite, {
  required bool coveredDrop,
  required bool capture,
  required String form,
}) {
  final drop = '${suite}_COVERED_DROP', shot = '${suite}_CAPTURE';
  if (coveredDrop && capture) {
    fail(
      '$drop and $shot are both set, and a run takes one step: build with one '
      'of them',
    );
  }
  if (coveredDrop && form != 'tv' && form != 'phone') {
    fail('$drop runs on a TV or a phone (Ruling 3F-95), and this is a $form');
  }
  if (capture && form != 'tv') {
    fail('$shot runs on a TV alone (Ruling 3F-95), and this is a $form');
  }
}

/// The covered drop over a tab, a line for each stage, in order: under the
/// title page [ready], [dropped] and, on a phone, [turned] and [upright]; then
/// [back], once [pressBack] has pressed Back, and [returned], once the suite
/// has [left] the tab and come back. [close] ends it, in the step's `finally`.
///
/// [S] is the state of the tab's feed, and [D] the one it takes at a critical
/// memory warning. Whether the tab asked is judged by what the feed was heard
/// to become, never read, since a read of a dropped feed would build it again;
/// and by the servers' counts, which alone can't tell: the app's HTTP cache
/// answers what was asked before, and no server sees it.
final class CoveredDrop<S, D extends S> {
  CoveredDrop(
    this.tester,
    this.container,
    this.feed, {
    required this.suite,
    required this.screen,
    required this.hasAsked,
    required this.requests,
  });

  final WidgetTester tester;
  final ProviderContainer container;

  /// The tab's feed.
  final ProviderListenable<S> feed;

  /// What each line starts with.
  final String suite;

  /// The tab's screen.
  final Type screen;

  /// Whether the feed, built again after its drop, has asked by the time it
  /// takes a state.
  final bool Function(S state) hasAsked;

  /// How many requests the tab's servers have received so far.
  final int Function() requests;

  final _heard = <S>[];
  ProviderSubscription<S>? _weak;

  /// The screen the title page covered. Held weakly, so that it doesn't count
  /// in the memory the round reads after the drop.
  WeakReference<State>? _old;

  /// The requests received as [asked] began to count.
  int _asked = 0;

  /// The tab as it was [left]: its offsets, and how many states were heard.
  late List<double> _before;
  late int _heardBefore;

  /// The requests since `ready` printed, Back was pressed or the tab was
  /// [left], whichever came last.
  int get asked => requests() - _asked;

  /// What the feed became after it dropped, in order.
  Iterable<S> get sinceDrop =>
      _heard.skip(_heard.indexWhere((state) => state is D) + 1);

  /// Waits for the title page the walk opened to be on top and to load, or,
  /// without [loaded], for its load to end however it ends, and for the
  /// page's own requests to be through ([_requestsStill]); then hears the
  /// feed, and only then prints `ready`, so the round's trim can't come
  /// unheard. The listener is a weak one, which neither builds the feed nor
  /// keeps it.
  Future<void> ready({required bool loaded}) async {
    TitleViewState? page() {
      final cover = _cover;
      return cover == null || !_onTop
          ? null
          : container.read(titlePageOf(cover).load);
    }

    await _until(
      tester,
      () => switch (page()) {
        TitleLoaded() => true,
        null || TitleLoading() => false,
        _ => !loaded,
      },
      'the title page over the tab, ${loaded ? 'loaded' : 'its load ended'}',
      within: _openBound,
      saw: () => 'It saw ${page()?.runtimeType ?? 'no title page on top'}',
    );
    await _requestsStill();
    _weak = container.listen<S>(
      feed,
      (_, next) => _heard.add(next),
      weak: true,
    );
    if (_screen case final covered?) _old = WeakReference(covered);
    _asked = requests();
    await _line({
      'covered': 'ready',
      'focus': focusedStopId(),
      'cover': 'title',
      'requests': _asked,
    });
  }

  /// Waits until no request has come for [_quiet]. A series' page counts as
  /// loaded before it asks for its season's episodes, and that ask is the
  /// page's, not the covered tab's.
  Future<void> _requestsStill() async {
    var seen = requests();
    final still = Stopwatch()..start();
    await _until(
      tester,
      () {
        if (requests() != seen) {
          seen = requests();
          still.reset();
        }
        return still.elapsed >= _quiet;
      },
      "the title page's own requests to end",
      within: _openBound,
      saw: () => 'It counted $seen requests',
    );
  }

  /// Waits for the feed to drop at the round's trim, then judges the cover
  /// ([_stillCovered]), and that the tab was rebuilt under it (Ruling 3F-82,
  /// I3): its screen is another one than at `ready`.
  Future<void> dropped() async {
    await _until(
      tester,
      () => _heard.any((state) => state is D),
      "the tab's feed to drop",
      within: _coveredWait,
      saw: () =>
          'No drop heard: was the trim sent and taken? The feed gave '
          '${[for (final state in _heard) state.runtimeType]}',
    );
    await _stillCovered('after the drop');
    final now = _screen;
    expect(
      now != null && !identical(now, _old?.target),
      isTrue,
      reason:
          'the drop builds the tab afresh under the cover (Ruling 3F-82): '
          '${now == null ? 'no single $screen is' : 'the old $screen is still'} '
          'there',
    );
    await _line({'covered': 'dropped', 'cover': 'title', 'requests': asked});
  }

  /// Waits for the round to turn the phone on its side, then judges the cover.
  Future<void> turned() => _turn('turned', Orientation.landscape);

  /// Waits for the round to turn the phone upright again, then judges it.
  Future<void> upright() => _turn('upright', Orientation.portrait);

  Future<void> _turn(String stage, Orientation to) async {
    Orientation? held() => switch (_cover) {
      null => null,
      final cover => FormFactor.of(cover).orientation,
    };
    await _until(
      tester,
      () => held() == to,
      'the phone in ${to.name}',
      within: _turnWait,
      saw: () =>
          'Did the round turn it? It saw '
          '${held()?.name ?? 'no title page on top'}',
    );
    await _stillCovered('after the turn to ${to.name}');
    await _line({'covered': stage, 'requests': asked});
  }

  /// Waits [_quiet], then judges the cover ([_expectCovered]).
  Future<void> _stillCovered(String when) async {
    await _dwell(tester, _quiet);
    _expectCovered(when);
  }

  /// Expects the title page still on top, [when], and nothing asked under it
  /// (Ruling 3F-82, I1): no state heard since the drop has asked
  /// ([hasAsked]), and no request since `ready`.
  void _expectCovered(String when) {
    expect(_onTop, isTrue, reason: '$when the title page is on top');
    for (final (what, count) in [
      ('states heard that have asked', sinceDrop.where(hasAsked).length),
      ('requests', asked),
    ]) {
      expect(
        count,
        0,
        reason:
            '$when the tab has asked nothing under the cover, and holds what '
            'it wants for Back (Ruling 3F-82): this counts the $what',
      );
    }
  }

  /// Judges the cover once more, for an ask in the last line's hold, then
  /// presses Back by [press], the suite's own; [asked] counts from there.
  Future<void> pressBack(Future<void> Function() press) async {
    _expectCovered('right before Back');
    _asked = requests();
    await press();
  }

  /// The tab as Back shows it, fresh: its page at its top, at [first] as Back
  /// first showed it and at [atRest], the offset the line gives, once what Back
  /// asks has landed; and on a TV focus on [entry], where a fresh tab puts it.
  /// That the feed was built again and asked afresh is each suite's to judge
  /// ([sinceDrop]).
  Future<void> back({
    required double first,
    required double atRest,
    String? entry,
  }) async {
    final focus = focusedStopId();
    for (final (look, offset) in [
      ('as Back first shows it', first),
      ('at rest', atRest),
    ]) {
      expect(
        offset,
        moreOrLessEquals(0, epsilon: _slack),
        reason: 'after the drop the tab is at its top $look (Ruling 3F-82)',
      );
    }
    if (entry != null) {
      expect(
        focus,
        entry,
        reason: "after the drop Back puts focus where a fresh tab's goes",
      );
    }
    await _line({
      'covered': 'back',
      if (entry != null) 'focus': focus,
      'offset': atRest,
      'requests': asked,
    });
  }

  /// Notes the tab as the suite is about to leave it, its page's offset and on
  /// a TV the row's at [before]: [returned] judges it from there.
  void left(List<double> before) {
    _before = before;
    _heardBefore = _heard.length;
    _asked = requests();
  }

  /// The tab come back to after Back: the place it was [left] at, off its
  /// start, kept, its offsets now [after], and focus on [card]; and nothing
  /// asked since: no state of the feed heard, and no request.
  Future<void> returned({required List<double> after, String? card}) async {
    final focus = focusedStopId();
    final before = _before;
    final kept = [
      for (final (i, at) in after.indexed) (at - before[i]).abs() <= _slack,
    ];
    if (card != null) {
      expect(
        focus,
        card,
        reason: 'the tab return puts focus back on the card it left',
      );
    }
    expect(
      before,
      everyElement(greaterThan(_slack)),
      reason: 'the tab was left off its start, so the return shows it kept',
    );
    expect(
      kept,
      everyElement(isTrue),
      reason:
          'the tab return keeps the place reached after Back (Ruling 3F-82): '
          '$before, then $after',
    );
    for (final (what, count) in [
      ('states heard', _heard.length - _heardBefore),
      ('requests', asked),
    ]) {
      expect(
        count,
        0,
        reason:
            'the tab return asks nothing, as the feed keeps what landed: this '
            'counts the $what since the tab was left',
      );
    }
    await _line({
      'covered': 'return',
      if (card != null) 'focus': focus,
      'offset_kept': kept.first,
      if (card != null) 'rail_kept': kept.last,
      'requests': asked,
    });
  }

  Future<void> _line(Map<String, Object?> figures) =>
      _print(tester, suite, figures, _coveredHold);

  /// Stops hearing the feed.
  void close() => _weak?.close();

  /// The tab's screen, under the title page or not: null unless there is one.
  State? get _screen =>
      tester.stateList(find.byType(screen, skipOffstage: false)).singleOrNull;

  /// The title page, onstage: none once a page or a tab covers it.
  Element? get _cover => find.byType(TitleScreen).evaluate().firstOrNull;

  /// Whether the title page's route is the current one, its transition done.
  bool get _onTop {
    final cover = _cover;
    final route = cover == null ? null : ModalRoute.of(cover);
    return route != null &&
        route.isCurrent &&
        (route.animation?.isCompleted ?? true);
  }
}

/// The capture's three stages along the rail [rail], `<rail>.0` its first
/// card, which focus is on, the page at rest. Each line prints and holds
/// before its figures are judged, so the round's screenshot shows a stage
/// that fails too. Each place is in dp from the left edge.
final class TvCapture {
  const TvCapture(this.tester, {required this.suite, required this.rail});

  final WidgetTester tester;

  /// What each line starts with.
  final String suite;

  /// The rail's id.
  final String rail;

  /// The rail's title and its first card start on the page's one line, clear
  /// of the pill, and so does the header where it has something at its start,
  /// at [headerStart]. Null for a header whose controls stand at its end.
  Future<void> rows({double? headerStart}) async {
    final card = findStop('$rail.0');
    final title = find.descendant(
      of: find.descendant(of: _rail, matching: find.byType(NfSectionHeader)),
      matching: find.byType(Text),
    );
    final direction = Directionality.of(tester.element(card)).name;
    final starts = {
      'header_start': ?headerStart,
      'title_start': tester.getRect(title.first).left,
      'card_start': tester.getRect(card).left,
    };
    final pill = _pillEnd;
    await _line({
      'capture': 'rows',
      'dir': direction,
      ...starts,
      'pill_end': pill,
    });
    expect(
      direction,
      'ltr',
      reason:
          'the capture measures and presses from the left (Ruling 3F-95): run '
          'the device in a left-to-right language',
    );
    expect(
      starts.values,
      everyElement(moreOrLessEquals(_contentLine, epsilon: _slack)),
      reason:
          "the row's title and its first card, and a header's first control, "
          'start on one line (Ruling 3F-79): $starts',
    );
    expect(
      starts['card_start'],
      greaterThan(pill),
      reason: "the row's first card is clear of the pill (Ruling 3F-79)",
    );
  }

  /// Right along the rail until it scrolls: its first card, still built,
  /// slides under the pill.
  Future<void> scrolled() async {
    double offset() => tester
        .state<ScrollableState>(
          find.descendant(of: _rail, matching: find.byType(Scrollable)).first,
        )
        .position
        .pixels;
    for (var i = 1; i <= _railPresses && offset() <= _slack; i++) {
      await press(tester, 'R');
      await _untilFocus((stop) => stop == '$rail.$i', 'Right to $rail.$i');
      await _dwell(tester, _rest);
    }
    final card = findStop('$rail.0', skipOffstage: false);
    final built = card.evaluate().isNotEmpty;
    final start = built ? tester.getRect(card).left : null;
    final along = offset();
    final pill = _pillEnd;
    await _line({
      'capture': 'scrolled',
      'rail_offset': along,
      'card0_start': start,
      'card0_built': built,
    });
    expect(along, greaterThan(_slack), reason: 'Right scrolls the rail');
    expect(built, isTrue, reason: 'the first card, past the line, is built');
    expect(
      start,
      lessThan(pill),
      reason: 'the first card slides under the pill (Ruling 3F-79)',
    );
  }

  /// Up from the rail into the hero, to its art [art]: where its focus ring
  /// starts, as the ring is drawn, null for none, against the pill. With
  /// [ringAt] it is expected there; else it is recorded for the owner's eye.
  Future<void> hero(String art, {double? ringAt}) async {
    for (var i = 0; i < _heroPresses && focusedStopId() != art; i++) {
      final from = focusedStopId();
      await press(tester, 'U');
      await _untilFocus((stop) => stop != from, 'Up from $from to move focus');
    }
    await _dwell(tester, _rest);
    double? ring;
    for (final element
        in find
            .descendant(of: findStop(art), matching: find.byType(NfFocusRing))
            .evaluate()) {
      final drawn = element.widget as NfFocusRing;
      if (!drawn.visible) continue;
      final box = element.renderObject! as RenderBox;
      final bounds = NfFocusRing.outerBounds(box.size, drawn.placement);
      ring = box.localToGlobal(bounds.topLeft).dx;
    }
    final focus = focusedStopId();
    final pill = _pillEnd;
    await _line({
      'capture': 'hero',
      'focus': focus,
      'ring_start': ring,
      'pill_end': pill,
    });
    expect(focus, art, reason: 'Up from the row enters the hero, to its art');
    if (ringAt == null) return;
    expect(
      ring,
      allOf(moreOrLessEquals(ringAt, epsilon: _slack), greaterThan(pill)),
      reason:
          "the ring lies just outside the hero's card, which starts on the "
          "content's line, and so clear of the pill (plan 3S, decision 6)",
    );
  }

  Future<void> _untilFocus(bool Function(String? stop) there, String what) =>
      _until(
        tester,
        () => there(focusedStopId()),
        what,
        within: _focusBound,
        saw: () => 'Focus is on ${focusedStopId() ?? 'no stop'}',
      );

  Future<void> _line(Map<String, Object?> figures) =>
      _print(tester, suite, figures, _captureHold);

  Finder get _rail =>
      find.byWidgetPredicate((widget) => widget is NfRail && widget.id == rail);

  /// Where the shell's rail, drawn as a pill, ends.
  double get _pillEnd =>
      tester.getRect(find.byKey(const ValueKey<String>('nf.railBody'))).right;
}

/// Prints [figures] as [suite]'s line, then pumps for [hold], so the round's
/// screenshot shows the screen the line found.
Future<void> _print(
  WidgetTester tester,
  String suite,
  Map<String, Object?> figures,
  Duration hold,
) async {
  print('$suite ${jsonEncode(figures)}');
  await _dwell(tester, hold);
}

/// Pumps every 100 ms, in real time, until [done] holds. At [within] it fails,
/// naming [what] it waited for, then what it [saw], a sentence. Not the suites'
/// `pumpUntil`, whose failure gives the texts on screen, titles among them.
Future<void> _until(
  WidgetTester tester,
  bool Function() done,
  String what, {
  required Duration within,
  required String Function() saw,
}) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed >= within) {
      fail(
        'Timed out after ${within.inSeconds} s waiting for $what. ${saw()}.',
      );
    }
    await tester.pump(_step);
  }
}

/// Pumps every 100 ms for [time].
Future<void> _dwell(WidgetTester tester, Duration time) async {
  final clock = Stopwatch()..start();
  while (clock.elapsed < time) {
    await tester.pump(_step);
  }
}
