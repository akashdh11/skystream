// Plan 4A (Task 4A-2b, contract 1): everything in any order, by chance but the
// same on every run: links that come, go and are ranked again, chips, keys, the
// wheel, a finger, other heights and a refresh. Whatever happens, the card with
// the focus rests whole on the screen, and a press picks what the person read.
//
// A failure names its run and all that was done in it.
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, focusedStopId, hold, press;

import '../../support/app_golden.dart';
import 'source_list_support.dart';

const _runs = 8;
const _steps = 40;

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in const [
    FormFactorPreset.tv,
    FormFactorPreset.desktop,
    FormFactorPreset.phonePortrait,
  ]) {
    testWidgets('whatever happens on $preset, the card with the focus rests '
        'whole on the screen and a press picks what was read', (tester) async {
      for (var run = 1; run <= _runs; run++) {
        await _Run(tester, preset, run).go();
      }
    });
  }
}

class _Run {
  _Run(this.tester, this.preset, this.number) : _chance = math.Random(number);

  final WidgetTester tester;
  final FormFactorPreset preset;
  final int number;
  final math.Random _chance;
  final List<String> _done = [];
  late ListPageState page;

  /// The links that work, the best first, and those that are down.
  final List<int> _ready = [1, 2, 3, 4, 5, 6];
  final List<int> _down = [];
  int _next = 7;

  /// Whether a key has moved the person on since the list began.
  bool _moved = false;

  /// Whether the card with the focus may be out of sight: until a key shows the
  /// focus, which a TV always does, and from a turn of the wheel or a press of
  /// the mouse until the focus goes to another card.
  late bool _away = preset != FormFactorPreset.tv;

  bool get _open => page.sections.any((section) => section.open ?? false);

  Future<void> go() async {
    page = await pumpPage(
      tester,
      ListPage(sections: _sections(open: false), height: 520),
      preset: preset,
    );
    final tv = preset == FormFactorPreset.tv;
    final phone = preset == FormFactorPreset.phonePortrait;
    for (var step = 0; step < _steps; step++) {
      await _any([
        ...[_links, _links, _links, _over, _height, _wait, _rest],
        if (_chance.nextInt(4) == 0) _refresh,
        if (!phone) ...[_steer, _steer, _hold, _ok, _ok],
        if (!phone && !tv) _wheel,
        if (phone) _drag,
        if (!tv) ...[_tap, _tap],
      ])();
      final error = tester.takeException();
      expect(error, isNull, reason: _story);
      if (tv) expect(focusedStopId(), isNotNull, reason: _story);
    }
    await _rest();
  }

  String get _story => 'run $number: ${_done.join('; ')}';

  T _any<T>(List<T> of) => of[_chance.nextInt(of.length)];

  // -------------------------------------------------------- what may happen

  List<SourceSection> _sections({required bool open}) => panel(
    [for (final id in _ready) link(id, download: SourceDownload.offered)],
    down: [for (final id in _down) link(id, reason: 'Down')],
    open: open,
  );

  Future<void> _links() {
    final what = _any([
      'a better link',
      'eight better links',
      if (_ready.length > 2) ...['one goes', 'another rank', 'one is down'],
      if (_down.isNotEmpty) 'open or closed',
    ]);
    final one = _ready.isEmpty ? 0 : _chance.nextInt(_ready.length);
    switch (what) {
      case 'a better link':
        _ready.insert(0, _next++);
      case 'eight better links':
        _ready.insertAll(0, [for (var i = 0; i < 8; i++) _next++]);
      case 'one goes':
        _ready.removeAt(one);
      case 'another rank':
        _ready.shuffle(_chance);
      case 'one is down':
        _down.insert(0, _ready.removeAt(one));
    }
    final open = _open != (what == 'open or closed');
    _done.add('$what: $_ready, down $_down');
    return change(tester, page, () {
      page.sections = _sections(open: open);
      page.waiting = false;
    });
  }

  Future<void> _refresh() async {
    _done.add('a refresh');
    _ready.clear();
    _down.clear();
    _moved = false;
    await change(tester, page, () {
      page.sections = const [];
      page.waiting = true;
    });
    await _wait();
    await _links();
  }

  Future<void> _over() {
    final height = _any(const [0.0, 28.0, 90.0, 300.0]);
    _done.add('$height over them');
    return change(
      tester,
      page,
      () => page.leading = [
        const TestStop('chip', size: Size(80, 28)),
        SizedBox(height: height),
      ],
    );
  }

  Future<void> _height() {
    final height = _any(const [330.0, 420.0, 520.0]);
    _done.add('$height high');
    return change(tester, page, () => page.height = height);
  }

  Future<void> _steer() => _key(
    _any(const ['D', 'D', 'U', 'R', 'L']),
    (key) => press(
      tester,
      key,
      between: Duration(milliseconds: _any(const [16, 60, 120])),
    ),
  );

  Future<void> _hold() => _key(
    _any(const ['D', 'U']),
    (key) => hold(tester, key, repeats: 1 + _chance.nextInt(9)),
  );

  /// Presses [key], and says whether the focus went to another row.
  Future<bool> _key(String key, Future<void> Function(String key) press) async {
    _done.add(key);
    final was = _rowOf(focusedStopId());
    await press(key);
    _moved = true;
    if (_rowOf(focusedStopId()) == was) return false;
    _away = false;
    return true;
  }

  Future<void> _wheel() async {
    final by = _any(const [-240.0, 60.0, 240.0]);
    _done.add('the wheel by $by');
    _away = true;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: viewOf(tester).center,
        scrollDelta: Offset(0, by),
      ),
    );
    await tester.pump();
  }

  Future<void> _drag() async {
    final by = _any(const [-300.0, 80.0, 300.0]);
    _done.add('a finger by $by');
    await tester.drag(find.byType(SourceList), Offset(0, by));
    await tester.pump();
  }

  Future<void> _wait() =>
      tester.pump(Duration(milliseconds: _any(const [16, 90, 250])));

  // -------------------------------------------------------------- the checks

  /// Lets everything come to rest and get old, and looks at the card with the
  /// focus.
  Future<void> _rest() async {
    _done.add('rest');
    var pumps = 0;
    do {
      expect(pumps++, lessThan(20), reason: 'it scrolls for ever; $_story');
      await tester.pump(const Duration(milliseconds: 500));
    } while (scrollOf(tester).isScrollingNotifier.value);
    final row = _rowOf(focusedStopId());
    if (_away || row == null) return;
    final view = viewOf(tester);
    final card = _places()[row];
    expect(card, isNotNull, reason: '$row is out of sight; $_story');
    expect(card!.top, greaterThan(view.top - 0.1), reason: _story);
    expect(card.bottom, lessThan(view.bottom + 0.1), reason: _story);
    // Until the person moves, all that is over the first card shows, if it fits.
    final chip = find.byType(TestStop).evaluate().length > 1
        ? tester.getRect(find.byType(TestStop).last)
        : null;
    if (chip != null && !_moved && card.bottom - chip.top < view.height - 60) {
      expect(chip.top, view.top, reason: _story);
    }
  }

  /// OK, with up to three changes and keys in the half second before it.
  Future<void> _ok() async {
    await _rest();
    // Off a TV the first key shows the focus.
    if (_away) await _steer();
    String? read;
    var save = false;
    for (var i = _chance.nextInt(4); i > 0; i--) {
      if (_chance.nextBool()) {
        if (!await _key(_any(const ['D', 'U', 'R']), _quick)) continue;
        // Whoever goes to another row reads what it says now.
        read = null;
        save = false;
      } else {
        final was = focusedStopId();
        read ??= was;
        await _links();
        // Its button may go, and leave the focus to the row.
        save = save || _isButton(was) && !_isButton(focusedStopId());
      }
    }
    final lit = focusedStopId();
    if (_rowOf(lit) == null) return;
    save = save || _isButton(lit);
    final row = _rowOf(read);
    final want = row == null || !_isThere(row)
        ? save && !_isButton(lit) ||
                  row != null && (row == _fold) != (_rowOf(lit) == _fold)
              ? null
              : lit
        : !save || row == _fold
        ? row
        : _ready.contains(int.parse(row.split('.').last))
        ? '$row.download'
        : null;
    await _expectDone('OK on $lit', [want], () => _quick('O'));
  }

  Future<void> _quick(String key) =>
      press(tester, key, between: const Duration(milliseconds: 16));

  /// A tap or a click, maybe right after a change, and maybe held while more
  /// changes come.
  Future<void> _tap() async {
    await _rest();
    final before = _places();
    if (_chance.nextBool()) await _links();
    final view = viewOf(tester);
    final cards = [
      for (final MapEntry(:key, value: card) in _places().entries)
        if (view.contains(card.center)) (row: key, at: card.center),
    ];
    if (cards.isEmpty) return;
    final (:row, :at) = _any(cards);
    // Clear of the buttons, which stand at a card's end.
    final point = Offset(view.left + 30, at.dy);
    String? lying(Map<String, Rect> cards) => cards.entries
        .where((at) => at.value.top <= point.dy && point.dy < at.value.bottom)
        .firstOrNull
        ?.key;
    final read = lying(before) ?? row;
    _away = true;
    final finger = await tester.startGesture(
      point,
      kind: preset == FormFactorPreset.desktop
          ? PointerDeviceKind.mouse
          : PointerDeviceKind.touch,
    );
    for (var i = _chance.nextInt(3); i > 0; i--) {
      await _links();
    }
    await _expectDone(
      'a press on $row',
      // Where what was read has gone, it is the one it went down on, or the one
      // that lies there now, if that is a link where it was one, and nothing if
      // it isn't.
      _isThere(read)
          ? [read]
          : [
              for (final now in [if (_isThere(row)) row, lying(_places())])
                now != null && (now == _fold) == (read == _fold) ? now : null,
            ],
      () async {
        await finger.up();
        await tester.pump();
      },
    );
    await finger.removePointer();
  }

  /// Fails unless [press] does what one of [want] says: the stop whose row or
  /// button it was for, or null for nothing.
  Future<void> _expectDone(
    String what,
    List<String?> want,
    Future<void> Function() press,
  ) async {
    _done.add(what);
    for (final list in [page.picks, page.saved, page.toggled]) {
      list.clear();
    }
    final story = _story;
    await press();
    final done = [
      for (final id in page.picks) 'links.$id',
      for (final id in page.saved) 'links.$id.download',
      for (final id in page.toggled) 'links.$id',
    ];
    expect(done.length, lessThan(2), reason: story);
    expect(want, contains(done.firstOrNull), reason: story);
  }

  // --------------------------------------------------------------- the list

  static const _fold = 'links.unavailable';

  /// Where every card and the line of the section that opens stand on the
  /// screen, by the names of their stops.
  Map<String, Rect> _places() => {
    for (final id in builtCards(tester))
      'links.$id': tester.getRect(cardOf(id)),
    if (find.byType(SourceFoldLine).evaluate().isNotEmpty)
      _fold: tester.getRect(find.byType(SourceFoldLine)),
  };

  /// Whether [row] is in the list, on the screen or not.
  bool _isThere(String row) =>
      _ready.any((id) => row == 'links.$id') ||
      (_open && _down.any((id) => row == 'links.$id')) ||
      (_down.isNotEmpty && row == _fold);

  static bool _isButton(String? stop) => stop?.endsWith('.download') ?? false;

  /// The row of [stop], which may be its button; null for what is no row.
  static String? _rowOf(String? stop) =>
      stop == null || !stop.startsWith('links.') || stop == 'links.waiting'
      ? null
      : stop.replaceFirst('.download', '');
}
