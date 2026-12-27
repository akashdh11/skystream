import 'dart:async' show Timer, ZoneSpecification, runZoned;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show describeIdentity;
import 'package:flutter/rendering.dart' show RenderParagraph, debugPrintLayouts;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3C, Task 3C-5 (Ruling 3C-20; IX-15, R3-44, R3-45): tabs and segments.
// On a TV a tab is selected once focus has rested on it 150 ms; a segment
// needs OK; off a TV a tap or an activation key selects, and focus never does.

const Color _text1 = Color(0xFFF5F5F5);
const Color _text2 = Color(0xFFABABAB);
const Color _surface4 = Color(0xFF232323);
const Color _outline = Color(0xFF3D3D3D);
const Color _accent = Color(0xFFE6E6E6);
const Color _black = Color(0xFF000000);

/// The accent at 16 %, `accentSoft`: the selected tab's capsule.
const int _accentSoft = 0x29E6E6E6;

/// Explore's filters (R3-45), as tabs `a`, `b` and `c`.
const List<NfTab> _filters = [
  NfTab(id: 'a', label: 'Genre'),
  NfTab(id: 'b', label: 'Year'),
  NfTab(id: 'c', label: 'Rating'),
];

/// The filters and one more, `d`.
const List<NfTab> _fourFilters = [
  ..._filters,
  NfTab(id: 'd', label: 'Language'),
];

/// Library's tabs, the first with a count.
const List<NfTab> _library = [
  NfTab(id: 'downloads', label: 'Downloads', count: 3),
  NfTab(id: 'bookmarks', label: 'Bookmarks'),
];

/// Explore's modes (R3-44).
const List<NfTab> _modes = [
  NfTab(id: 'tmdb', label: 'TMDB'),
  NfTab(id: 'anime', label: 'Anime'),
  NfTab(id: 'stremio', label: 'Stremio'),
];

/// Filters' tabs with a dot on the first and, before its count, on the last.
const List<NfTab> _dotted = [
  NfTab(id: 'a', label: 'Genre', dotLabel: 'filter set'),
  NfTab(id: 'b', label: 'Year'),
  NfTab(id: 'c', label: 'Rating', count: 3, dotLabel: 'filter set'),
];

/// Filters' tabs with a longer one, [long], at [at] among the three short
/// ones: first at 0, last at 3.
List<NfTab> _around(String long, int at) =>
    [..._filters]..insert(at, NfTab(id: 'long', label: long));

/// The phones on which a row of [_around] does not fit, with the long label
/// that is too long for an equal share there; at 411 dp only while it is
/// selected, and so heavier.
const List<(double, String)> _phones = [
  (320, 'Language'),
  (360, 'Language'),
  (411, 'Language'),
  (421, 'Title language'),
];

/// Two segments, the second needing more than twice the first's width.
const List<NfTab> _twoModes = [
  NfTab(id: 'a', label: 'Anime'),
  NfTab(id: 'long', label: 'Movies and series'),
];

/// What the gutters of a phone's sheet take of its width: Filters' tabs lie in
/// the rest.
const double _gutters = 40;

void _noSelect(String id) {}

/// The tab whose stop is [stopId]: its `NfInteractive`.
Finder _stop(String stopId) => find.byWidgetPredicate(
  (w) => w is NfInteractive && w.stopId == stopId,
  description: 'the tab $stopId',
);

/// The box that paints [of]'s fill: the tab's own, not its count's.
Finder _surfaceOf(Finder of) => find
    .descendant(of: of, matching: find.byKey(const ValueKey('nf.surface')))
    .first;

/// The outline of the segments' pill.
final Finder _pill = find.byKey(const ValueKey('nf.pill'));

/// The dots that [of] draws: its discs.
Finder _dotOf(Finder of) => find.descendant(
  of: of,
  matching: find.byWidgetPredicate(
    (w) => switch (w) {
      DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle)) => true,
      _ => false,
    },
    description: 'a dot',
  ),
);

/// The colour of the one dot of [of].
Color? _dotColor(WidgetTester tester, Finder of) =>
    (tester.widget<DecoratedBox>(_dotOf(of)).decoration as BoxDecoration).color;

/// The style of the one `Text` that says [text].
TextStyle _style(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

/// The paragraph that lays out the one `Text` that says [text].
RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text));

/// The labels among [tabs] that are cut.
List<String> _cut(WidgetTester tester, List<NfTab> tabs) => [
  for (final tab in tabs)
    if (_paragraph(tester, tab.label).didExceedMaxLines) tab.label,
];

/// Where each of [tabs] lies in its row, in the tabs' order: how far its box is
/// from the start of the row, and how wide.
List<(double, double)> _places(WidgetTester tester, List<NfTab> tabs) {
  final row = tester.getRect(find.byType(NfTabs));
  final rtl =
      Directionality.of(tester.element(find.byType(NfTabs))) ==
      TextDirection.rtl;
  return [
    for (final tab in tabs)
      if (tester.getRect(_stop('tabs.${tab.id}')) case final box)
        (rtl ? row.right - box.right : box.left - row.left, box.width),
  ];
}

/// Expects [places] to be the boxes [widths] wide, one after the other from the
/// start of the row.
void _expectPlaces(
  List<(double, double)> places,
  List<double> widths, {
  required String reason,
}) {
  var start = 0.0;
  for (final (i, (at, width)) in places.indexed) {
    expect(at, closeTo(start, .001), reason: '$reason: tab $i starts');
    expect(width, closeTo(widths[i], .001), reason: '$reason: tab $i, wide');
    start += widths[i];
  }
}

/// How wide each of [tabs] is, selected, in a row with room for all: what it
/// needs whichever is selected, since a selected label is the heavier one and
/// a selected segment has the check too.
Future<List<double>> _needs(
  WidgetTester tester,
  List<NfTab> tabs, {
  NfTabsStyle style = NfTabsStyle.tabs,
  double textScale = 1,
}) async {
  final needs = <double>[];
  for (final tab in tabs) {
    await pumpKit(
      tester,
      Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: NfTabs(
            id: 'tabs',
            tabs: tabs,
            selected: tab.id,
            style: style,
            onSelected: _noSelect,
          ),
        ),
      ),
      textScale: textScale,
    );
    needs.add(tester.getSize(_stop('tabs.${tab.id}')).width);
  }
  return needs;
}

/// How often each label of [tabs] is laid out while [body] runs.
Future<List<int>> _layouts(
  WidgetTester tester,
  List<NfTab> tabs,
  Future<void> Function() body,
) async {
  final laidOut = <String>[];
  final original = debugPrint;
  debugPrint = (message, {wrapWidth}) {
    if (message != null && message.startsWith('Laying out')) {
      laidOut.add(message);
    }
  };
  debugPrintLayouts = true;
  try {
    await body();
  } finally {
    debugPrintLayouts = false;
    debugPrint = original;
  }
  return [
    for (final tab in tabs)
      laidOut.where((line) => line.contains(_hashOf(tester, tab.label))).length,
  ];
}

/// How the framework names the paragraph that lays out [text].
String _hashOf(WidgetTester tester, String text) =>
    describeIdentity(_paragraph(tester, text));

/// The check of the tab [of], if it draws one.
Finder _checkOf(Finder of) =>
    find.descendant(of: of, matching: find.byIcon(NfIcons.check));

/// Presses Tab, with Shift held when [shift], and draws the frame.
Future<void> _tabKey(WidgetTester tester, {bool shift = false}) async {
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pump();
}

/// Sends one key, as [press] does, but draws only the frame after it: no time
/// passes, so a test can count the milliseconds from the key itself.
Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key, platform: 'android');
  await tester.pump();
}

/// Runs [body] in a zone that records in [into] every timer made while it runs.
///
/// The test sends its keys and draws its frames from inside the zone, and the
/// test framework hands a key event to the app, and the focus changes it makes
/// to the widgets, in the zone that sends it: so a timer that a widget starts
/// when focus reaches it is recorded too, and a test can say whether it was
/// cancelled (`Timer.isActive`) while the widget is still mounted.
Future<void> _recordingTimers(List<Timer> into, Future<void> Function() body) =>
    runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          final timer = parent.createTimer(zone, duration, callback);
          into.add(timer);
          return timer;
        },
      ),
    );

/// How many of [timers] are still pending.
int _active(List<Timer> timers) => timers.where((t) => t.isActive).length;

/// Brings the app back to the foreground when the test ends, a step at a time
/// from wherever it is, so no later test starts in the background.
void _resumeAtTearDown(WidgetTester tester) {
  final binding = tester.binding;
  addTearDown(() {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      if (binding.lifecycleState == AppLifecycleState.resumed) break;
      binding.handleAppLifecycleStateChanged(state);
    }
  });
}

void main() {
  testWidgets(
    'the tabs are one Tab stop, entered from outside on the selected tab',
    (tester) async {
      for (final style in NfTabsStyle.values) {
        final why = style.name;
        final chosen = <String>[];
        await pumpKit(
          tester,
          _Screen(chosen: chosen, style: style, selected: 'b'),
          preset: FormFactorPreset.desktop,
        );
        // One stop a tab, '<id>.<tab id>', in the tabs' order.
        expect(
          [
            for (final stop in tester.widgetList<FocusStop>(
              find.descendant(
                of: find.byType(NfTabs),
                matching: find.byType(FocusStop),
              ),
            ))
              stop.id,
          ],
          ['tabs.a', 'tabs.b', 'tabs.c'],
          reason: why,
        );
        expect(focusedStopId(), 'content', reason: why);
        await _tabKey(tester, shift: true);
        expect(focusedStopId(), 'tabs.b', reason: '$why: Shift+Tab');
        await _tabKey(tester, shift: true);
        expect(focusedStopId(), 'above', reason: '$why: Shift+Tab past them');
        await _tabKey(tester);
        expect(focusedStopId(), 'tabs.b', reason: '$why: Tab');
        await press(tester, 'R');
        expect(focusedStopId(), 'tabs.c', reason: '$why: Right');
        await _tabKey(tester);
        expect(focusedStopId(), 'content', reason: '$why: the next Tab leaves');
        // From outside by an arrow: the selected tab, not c where Right left
        // focus.
        await press(tester, 'U');
        expect(focusedStopId(), 'tabs.b', reason: '$why: Up from the content');
        // And by a request to enter the group, which is named by the tabs' id.
        await press(tester, 'R');
        await press(tester, 'D');
        expect(focusedStopId(), 'content', reason: why);
        expect(
          FocusEngine.of(tester.element(find.byType(NfTabs)))
              .requestEntry('tabs'),
          isTrue,
          reason: '$why: a request to enter the group',
        );
        await tester.pump();
        expect(focusedStopId(), 'tabs.b', reason: '$why: the request');
        expect(chosen, isEmpty, reason: '$why: focus selects nothing');
      }
    },
  );

  testWidgets(
    'on a TV a tab is selected once focus rests on it 150 ms, and not at 149 ms',
    (tester) async {
      final chosen = <String>[];
      await pumpKit(
        tester,
        _Screen(chosen: chosen),
        preset: FormFactorPreset.tv,
      );
      // Into the tabs, on the selected one, whose rest selects nothing again.
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await tester.pump(const Duration(seconds: 1));
      expect(chosen, isEmpty, reason: 'a second on the selected tab');
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedStopId(), 'tabs.b');
      await tester.pump(const Duration(milliseconds: 149));
      expect(chosen, isEmpty, reason: '149 ms');
      await tester.pump(const Duration(milliseconds: 1));
      expect(chosen, ['b'], reason: '150 ms');
      expect(tester.widget<NfInteractive>(_stop('tabs.b')).selected, isTrue);
      // Selected once: resting on it longer selects it no more.
      await tester.pump(const Duration(seconds: 1));
      expect(
        [chosen, focusedStopId()],
        [
          ['b'],
          'tabs.b',
        ],
      );
    },
  );

  testWidgets(
    'moving on within 150 ms selects nothing, and leaves no timer behind',
    (tester) async {
      final chosen = <String>[];
      final timers = <Timer>[];
      await pumpKit(
        tester,
        _Screen(chosen: chosen, tabs: _fourFilters),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await _recordingTimers(timers, () async {
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.b');
        await tester.pump(const Duration(milliseconds: 100));
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.c', reason: 'on, 100 ms after b');
        // Read before b's 150 ms are up, when a timer of b's that was left
        // running would still be pending.
        expect(_active(timers), 1, reason: "c's rest alone: b's is cancelled");
        await tester.pump(const Duration(milliseconds: 149));
        expect(chosen, isEmpty, reason: '149 ms on c');
        // Down with no onEnter: the engine moves focus to the content.
        await _key(tester, LogicalKeyboardKey.arrowDown);
        expect(focusedStopId(), 'content', reason: 'off, 149 ms after c');
      });
      // The recorder saw the timers that b and c armed, and both are gone.
      expect(timers, hasLength(2), reason: "b's rest and c's, and no other");
      expect(_active(timers), 0, reason: 'a timer is still pending');
      await tester.pump(const Duration(seconds: 1));
      expect(chosen, isEmpty);
    },
  );

  testWidgets(
    'back on the tab before, by a key that comes ahead of the frame that shows '
    'the other: it is selected again after its own 150 ms',
    (tester) async {
      final chosen = <String>[];
      await pumpKit(
        tester,
        _Screen(chosen: chosen),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      await _key(tester, LogicalKeyboardKey.arrowRight);
      // Time passes and no frame is drawn, as on a TV that is busy.
      await tester.binding.delayed(const Duration(milliseconds: 152));
      expect(chosen, ['b']);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(focusedStopId(), 'tabs.a');
      expect(tester.widget<NfInteractive>(_stop('tabs.b')).selected, isTrue);
      await tester.pump(const Duration(milliseconds: 149));
      expect(chosen, ['b'], reason: '149 ms');
      await tester.pump(const Duration(milliseconds: 1));
      expect(chosen, ['b', 'a'], reason: '150 ms');
      await tester.pump(const Duration(seconds: 1));
      expect(chosen, ['b', 'a']);
      expect(tester.widget<NfInteractive>(_stop('tabs.a')).selected, isTrue);
    },
  );

  testWidgets('a selection that the screen moves by itself starts no rest on '
      'the tab that focus is on', (tester) async {
    final chosen = <String>[];
    var selected = 'a';
    late StateSetter set;
    await pumpKit(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          set = setState;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfTabs(
                id: 'tabs',
                tabs: _filters,
                selected: selected,
                onSelected: chosen.add,
              ),
              const TestStop('content', autofocus: true, size: Size(240, 40)),
            ],
          );
        },
      ),
      preset: FormFactorPreset.tv,
    );
    await press(tester, 'U');
    expect(focusedStopId(), 'tabs.a');
    set(() => selected = 'b');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(chosen, isEmpty);
    expect(focusedStopId(), 'tabs.a');
  });

  testWidgets(
    'OK on a TV tab selects it at once and calls onEnter; Down calls onEnter',
    (tester) async {
      final chosen = <String>[];
      var entered = 0;
      await pumpKit(
        tester,
        _Screen(chosen: chosen, onEnter: () => entered++),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      final timers = <Timer>[];
      await _recordingTimers(timers, () async {
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.b');
        // OK at once, where the rest would take 150 ms.
        await _key(tester, LogicalKeyboardKey.select);
        expect(
          [chosen, entered],
          [
            ['b'],
            1,
          ],
          reason: 'OK',
        );
        // 120 ms on, past the press look's 100 ms timer and inside the 150 a
        // rest left running would wait: OK has ended the rest.
        await tester.pump(const Duration(milliseconds: 120));
        expect(_active(timers), 0, reason: "OK ends b's rest");
      });
      await tester.pump(const Duration(seconds: 1));
      expect(
        [chosen, entered],
        [
          ['b'],
          1,
        ],
        reason: 'the rest selects it no more',
      );
      // OK on the selected tab enters, and selects nothing again.
      await press(tester, 'O');
      expect(
        [chosen, entered],
        [
          ['b'],
          2,
        ],
        reason: 'OK on the selected tab',
      );
      // Down calls onEnter, and the engine moves nothing: onEnter is where
      // the screen moves focus into the content.
      await press(tester, 'D');
      expect(
        [chosen, entered, focusedStopId()],
        [
          ['b'],
          3,
          'tabs.b',
        ],
        reason: 'Down',
      );
      // With no onEnter, Down is the engine's: the content below.
      await pumpKit(
        tester,
        _Screen(chosen: chosen),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await press(tester, 'D');
      expect(focusedStopId(), 'content', reason: 'Down with no onEnter');
    },
  );

  testWidgets('a TV segment is selected with OK alone, never on focus rest', (
    tester,
  ) async {
    final chosen = <String>[];
    final timers = <Timer>[];
    var entered = 0;
    await pumpKit(
      tester,
      _Screen(
        chosen: chosen,
        style: NfTabsStyle.segmented,
        onEnter: () => entered++,
      ),
      preset: FormFactorPreset.tv,
    );
    await _recordingTimers(timers, () async {
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await press(tester, 'R');
      expect(focusedStopId(), 'tabs.b');
      await tester.pump(const Duration(seconds: 1));
    });
    expect(chosen, isEmpty, reason: 'a second of rest on b');
    expect(timers, isEmpty, reason: 'no rest timer is armed for a segment');
    await press(tester, 'O');
    expect(chosen, ['b'], reason: 'OK');
    // A segment enters nothing: Down is the engine's, onEnter or not.
    await press(tester, 'D');
    expect([focusedStopId(), entered], ['content', 0]);
  });

  testWidgets(
    'off a TV focus alone selects nothing; a tap, Enter or Space selects',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        for (final style in NfTabsStyle.values) {
          final why = '${preset.name} ${style.name}';
          final chosen = <String>[];
          final timers = <Timer>[];
          var entered = 0;
          await pumpKit(
            tester,
            _Screen(chosen: chosen, style: style, onEnter: () => entered++),
            preset: preset,
          );
          await _recordingTimers(timers, () async {
            await press(tester, 'U');
            expect(focusedStopId(), 'tabs.a', reason: why);
            await press(tester, 'R');
            expect(focusedStopId(), 'tabs.b', reason: why);
            await tester.pump(const Duration(seconds: 1));
          });
          expect(chosen, isEmpty, reason: '$why: a second of focus');
          expect(timers, isEmpty, reason: '$why: no rest timer');
          await _key(tester, LogicalKeyboardKey.enter);
          expect(chosen, ['b'], reason: '$why: Enter');
          await press(tester, 'R');
          expect(focusedStopId(), 'tabs.c', reason: why);
          await _key(tester, LogicalKeyboardKey.space);
          expect(chosen, ['b', 'c'], reason: '$why: Space');
          // On the control, whose ink takes the tap, and not on its label.
          await tester.tap(_stop('tabs.a'));
          await tester.pump();
          expect(chosen, ['b', 'c', 'a'], reason: '$why: a tap');
          // A tap on the selected tab selects nothing again.
          await tester.tap(_stop('tabs.a'));
          await tester.pump();
          expect(chosen, [
            'b',
            'c',
            'a',
          ], reason: '$why: a tap on the selected');
          // Off a TV nothing enters: Down is the engine's.
          await press(tester, 'D');
          expect(entered, 0, reason: '$why: onEnter');
        }
      }
    },
  );

  testWidgets(
    'the selected tab shows the accentSoft capsule at 600; the selected segment shows its check, and surface4 with the accent check on a TV',
    (tester) async {
      for (final (preset, tab, chip, hairline, check) in [
        (FormFactorPreset.phonePortrait, 40.0, 32.0, 1.0, 18.0),
        (FormFactorPreset.desktop, 40.0, 32.0, 1.0, 18.0),
        // buttonM 60 px, chip 56, the hairline 1.5 and the check 25.
        (FormFactorPreset.tv, 30.0, 28.0, 0.75, 12.5),
      ]) {
        final why = preset.name;
        final tv = preset == FormFactorPreset.tv;
        await pumpKit(tester, const _Both(), preset: preset);
        // The tabs: the selected one on the accentSoft capsule, its label at
        // 600 in text-1; the other bare, at 500 in text-2.
        final downloads = _stop('library.downloads');
        final bookmarks = _stop('library.bookmarks');
        final capsule =
            tester.widget<DecoratedBox>(_surfaceOf(downloads)).decoration
                as BoxDecoration;
        expectColor(capsule.color!, _accentSoft, reason: why);
        expect(
          [
            capsule.borderRadius,
            tester.getSize(_surfaceOf(downloads)).height,
            _style(tester, 'Downloads').fontWeight,
            _style(tester, 'Downloads').color,
            surfaceColor(tester, bookmarks),
            _style(tester, 'Bookmarks').fontWeight,
            _style(tester, 'Bookmarks').color,
          ],
          [
            BorderRadius.circular(tab / 2),
            tab,
            FontWeight.w600,
            _text1,
            null,
            FontWeight.w500,
            _text2,
          ],
          reason: why,
        );
        // The count, an NfCountBadge after the label.
        final badge = find.descendant(
          of: downloads,
          matching: find.byType(NfCountBadge),
        );
        expect(tester.widget<NfCountBadge>(badge).count, 3, reason: why);
        expect(
          tester.getRect(badge).left >=
              tester.getRect(find.text('Downloads')).right,
          isTrue,
          reason: '$why: the count after the label',
        );
        // The segments: the selected one text-1 with a black label and the
        // check, and on a TV surface4 with the accent check.
        final anime = _stop('modes.anime');
        final tmdb = _stop('modes.tmdb');
        final mark = tester.widget<Icon>(_checkOf(anime));
        expect(
          [
            surfaceColor(tester, anime),
            mark.color,
            mark.size,
            _style(tester, 'Anime').color,
            _style(tester, 'Anime').fontWeight,
            tester.getSize(_surfaceOf(anime)).height,
          ],
          [
            tv ? _surface4 : _text1,
            tv ? _accent : _black,
            check,
            tv ? _text1 : _black,
            FontWeight.w600,
            chip,
          ],
          reason: why,
        );
        expect(
          [
            surfaceColor(tester, tmdb),
            _checkOf(tmdb).evaluate().length,
            _style(tester, 'TMDB').color,
            _style(tester, 'TMDB').fontWeight,
          ],
          // An unselected segment's label is 400 (IX-24).
          [null, 0, _text1, FontWeight.w400],
          reason: '$why: a segment that is not selected',
        );
        // The layer over the white segment is black, so a hover or a press
        // shows on it (1C Ruling 58); the others take the kit's own.
        expect(
          [
            for (final control in [anime, tmdb, downloads, bookmarks])
              tester.widget<NfInteractive>(control).layerColor,
          ],
          [_black, null, null, null],
          reason: '$why: the layers',
        );
        // One outlined pill round them, fully round, chip high.
        final pill =
            tester.widget<DecoratedBox>(_pill).decoration as BoxDecoration;
        expect(
          [
            pill.color,
            pill.border,
            pill.borderRadius,
            tester.getSize(_pill).height,
          ],
          [
            null,
            Border.all(color: _outline, width: hairline),
            BorderRadius.circular(chip / 2),
            chip,
          ],
          reason: why,
        );
      }
    },
  );

  testWidgets(
    'keyboard focus shows the inset ring; a focused TV tab is white with no scale',
    (tester) async {
      for (final style in NfTabsStyle.values) {
        final why = style.name;
        await pumpKit(
          tester,
          _Screen(style: style),
          preset: FormFactorPreset.desktop,
        );
        expect(ringVisible(tester, _stop('tabs.a')), isFalse, reason: why);
        await press(tester, 'U');
        expect(focusedStopId(), 'tabs.a', reason: why);
        final ring = tester.widget<NfFocusRing>(
          find.descendant(
            of: _stop('tabs.a'),
            matching: find.byType(NfFocusRing),
          ),
        );
        expect(
          [ring.visible, ring.placement, ringVisible(tester, _stop('tabs.b'))],
          [true, NfRingPlacement.inset, false],
          reason: '$why: keyboard focus',
        );
      }
      for (final style in NfTabsStyle.values) {
        final why = '${style.name} on a TV';
        await pumpKit(
          tester,
          _Screen(style: style),
          preset: FormFactorPreset.tv,
        );
        // The selected tab, focused as focus enters, then the next one.
        await press(tester, 'U');
        await press(tester, 'R');
        expect(focusedStopId(), 'tabs.b', reason: why);
        final b = _stop('tabs.b');
        expect(
          [
            surfaceColor(tester, b),
            _style(tester, 'Year').color,
            visualScale(tester, b),
            find.descendant(of: b, matching: find.byType(AnimatedScale)),
            ringVisible(tester, b),
          ],
          [_text1, _black, 1.0, findsNothing, false],
          reason: why,
        );
      }
      // A focused selected segment on a TV: white, its label and check black.
      await pumpKit(
        tester,
        const _Screen(style: NfTabsStyle.segmented),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      expect(
        [
          surfaceColor(tester, _stop('tabs.a')),
          _style(tester, 'Genre').color,
          tester.widget<Icon>(_checkOf(_stop('tabs.a'))).color,
        ],
        [_text1, _black, _black],
      );
    },
  );

  testWidgets('the arrows walk the tabs from the right in RTL', (tester) async {
    for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
      for (final style in NfTabsStyle.values) {
        final why = '${preset.name} ${style.name}';
        await pumpKit(
          tester,
          _Screen(style: style),
          preset: preset,
          direction: TextDirection.rtl,
        );
        final a = tester.getRect(_stop('tabs.a'));
        final b = tester.getRect(_stop('tabs.b'));
        final c = tester.getRect(_stop('tabs.c'));
        expect(
          [a.left > b.left, b.left > c.left],
          [true, true],
          reason: '$why: the first tab on the right',
        );
        await press(tester, 'U');
        expect(focusedStopId(), 'tabs.a', reason: why);
        await press(tester, 'L');
        expect(focusedStopId(), 'tabs.b', reason: '$why: Left');
        await press(tester, 'L');
        expect(focusedStopId(), 'tabs.c', reason: '$why: Left again');
        await press(tester, 'L');
        expect(focusedStopId(), 'tabs.c', reason: '$why: at the end it stays');
        await press(tester, 'R');
        expect(focusedStopId(), 'tabs.b', reason: '$why: Right');
      }
    }
    // In RTL the count sits left of its label, and a segment's check right.
    await pumpKit(tester, const _Both(), direction: TextDirection.rtl);
    expect(
      tester
              .getRect(
                find.descendant(
                  of: _stop('library.downloads'),
                  matching: find.byType(NfCountBadge),
                ),
              )
              .right <=
          tester.getRect(find.text('Downloads')).left,
      isTrue,
      reason: 'the count at the end',
    );
    expect(
      tester.getRect(_checkOf(_stop('modes.anime'))).left >=
          tester.getRect(find.text('Anime')).right,
      isTrue,
      reason: 'the check at the start',
    );
  });

  // Plan 3F (Ruling 3F-62): tabs that leave at their end, as Explore's
  // segments hand Right from the last one to Filters beside them; by default
  // focus stays on the last tab.
  testWidgets(
    'tabs that leave at their end hand the press past the last tab to the '
    'line around them, Left in RTL, and by default keep it',
    (tester) async {
      for (final style in NfTabsStyle.values) {
        for (final direction in TextDirection.values) {
          for (final leaves in [false, true]) {
            final why =
                '${style.name}, ${direction.name}, '
                '${leaves ? 'leaving at their end' : 'by default'}';
            final end = direction == TextDirection.rtl ? 'L' : 'R';
            await pumpKit(
              tester,
              _Line(style: style, leavesAtEnd: leaves),
              preset: FormFactorPreset.tv,
              direction: direction,
            );
            await press(tester, 'U');
            expect(focusedStopId(), 'tabs.a', reason: why);
            await press(tester, '$end $end');
            expect(focusedStopId(), 'tabs.c', reason: why);
            await press(tester, end);
            expect(
              focusedStopId(),
              leaves ? 'after' : 'tabs.c',
              reason: '$why: past the last tab',
            );
            expect(
              tester.widget<FocusGroup>(
                find.byWidgetPredicate(
                  (w) => w is FocusGroup && w.id == 'tabs',
                ),
              ),
              isA<FocusGroup>().having(
                (group) => group.leavesAtEnd,
                'leavesAtEnd',
                leaves,
              ),
              reason: '$why: the tabs group says so',
            );
          }
        }
      }
    },
  );

  testWidgets(
    'under Reduce Motion rest-select still waits 150 ms, and nothing moves',
    (tester) async {
      controllersAtFullLength();
      final chosen = <String>[];
      await pumpKit(
        tester,
        _Screen(chosen: chosen),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedStopId(), 'tabs.b');
      // The focus move moves nothing over 80 ms of frames.
      expect(await movingBoxes(tester), isEmpty, reason: 'the focus move');
      await tester.pump(const Duration(milliseconds: 69));
      expect(chosen, isEmpty, reason: '149 ms');
      await tester.pump(const Duration(milliseconds: 1));
      expect(chosen, ['b'], reason: '150 ms');
      expect(await movingBoxes(tester), isEmpty, reason: 'the selection');
      // A segment chosen with OK, and keyboard focus off a TV, move nothing.
      await pumpKit(
        tester,
        _Screen(chosen: chosen, style: NfTabsStyle.segmented),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await press(tester, 'U');
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _key(tester, LogicalKeyboardKey.select);
      expect(chosen, ['b', 'b'], reason: 'OK on the segment');
      expect(await movingBoxes(tester), isEmpty, reason: 'the segment');
      await pumpKit(
        tester,
        _Screen(chosen: chosen),
        preset: FormFactorPreset.desktop,
        reduceMotion: true,
      );
      await _key(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedStopId(), 'tabs.a');
      expect(await movingBoxes(tester), isEmpty, reason: 'the keyboard ring');
    },
  );

  kitGolden(
    'nf_tabs',
    () => const _Specimen(),
  ); // tabs with a count, and segments, each with one selected

  // Beyond the brief: the values Ruling 3C-20 leaves to the kit, and what the
  // tabs owe a thumb, a screen reader, a narrow row and a list that changes.

  testWidgets(
    'a tab is buttonM high, padded 16 (12 on a TV), its count chipGap after its label; a segment is chip high, padded chipPadding, its check chipGap before its label',
    (tester) async {
      for (final (preset, tab, ends, chip, reach, gap) in [
        (FormFactorPreset.phonePortrait, 40.0, 16.0, 32.0, 14.0, 8.0),
        (FormFactorPreset.desktop, 40.0, 16.0, 32.0, 14.0, 8.0),
        // buttonM 60 px, the tab's ends 24 (Ruling 3C-48, as the picker
        // pill's), chip 56, chipPadding 24 and chipGap 12.
        (FormFactorPreset.tv, 30.0, 12.0, 28.0, 12.0, 6.0),
      ]) {
        final why = preset.name;
        await pumpKit(tester, const _Both(), preset: preset);
        final downloads = tester.getRect(
          _surfaceOf(_stop('library.downloads')),
        );
        final label = tester.getRect(find.text('Downloads'));
        final badge = tester.getRect(
          find.descendant(
            of: _stop('library.downloads'),
            matching: find.byType(NfCountBadge),
          ),
        );
        final bookmarks = tester.getRect(
          _surfaceOf(_stop('library.bookmarks')),
        );
        expect(
          [
            downloads.height,
            label.left - downloads.left,
            badge.left - label.right,
            downloads.right - badge.right,
            bookmarks.height,
            tester.getRect(find.text('Bookmarks')).left - bookmarks.left,
            bookmarks.right - tester.getRect(find.text('Bookmarks')).right,
          ],
          [tab, ends, gap, ends, tab, ends, ends],
          reason: '$why: the tabs',
        );
        final anime = tester.getRect(_surfaceOf(_stop('modes.anime')));
        final check = tester.getRect(_checkOf(_stop('modes.anime')));
        final animeLabel = tester.getRect(find.text('Anime'));
        final tmdb = tester.getRect(_surfaceOf(_stop('modes.tmdb')));
        expect(
          [
            anime.height,
            check.left - anime.left,
            animeLabel.left - check.right,
            anime.right - animeLabel.right,
            tmdb.height,
            tester.getRect(find.text('TMDB')).left - tmdb.left,
            tmdb.right - tester.getRect(find.text('TMDB')).right,
          ],
          [chip, reach, gap, reach, chip, reach, reach],
          reason: '$why: the segments',
        );
        // The pill lies round the segments, from the first to the last, on
        // their line.
        final pill = tester.getRect(_pill);
        final stremio = tester.getRect(_surfaceOf(_stop('modes.stremio')));
        expect(
          [pill.left, pill.right, pill.top, pill.bottom],
          [tmdb.left, stremio.right, anime.top, anime.bottom],
          reason: '$why: the pill',
        );
      }
    },
  );

  testWidgets(
    'on a phone each tab and segment lies in a 48 dp tap target, its surface in the middle with the ink on it; a desktop and a TV have none',
    (tester) async {
      for (final (preset, tab, chip, target) in [
        (FormFactorPreset.phonePortrait, 40.0, 32.0, 48.0),
        (FormFactorPreset.desktop, 40.0, 32.0, null),
        (FormFactorPreset.tv, 30.0, 28.0, null),
      ]) {
        final why = preset.name;
        await pumpKit(tester, const _Both(), preset: preset);
        for (final (stop, surface) in [
          ('library.downloads', tab),
          ('library.bookmarks', tab),
          ('modes.tmdb', chip),
          ('modes.anime', chip),
          ('modes.stremio', chip),
        ]) {
          final control = _stop(stop);
          final box = tester.getRect(control);
          final drawn = tester.getRect(_surfaceOf(control));
          expect(
            [box.height, drawn.height, drawn.center.dy],
            [target ?? surface, surface, box.center.dy],
            reason: '$why $stop',
          );
          // The ink and the ring follow the surface inside the target.
          final ink = tester
              .widget<NfInteractive>(control)
              .shape
              .getOuterPath(Rect.fromLTWH(0, 0, box.width, box.height))
              .getBounds();
          expect(ink, drawn.shift(-box.topLeft), reason: '$why $stop: ink');
        }
      }
    },
  );

  testWidgets(
    'each tab is one button that says whether it is selected, named by its label and its count',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(tester, const _Both(), preset: FormFactorPreset.desktop);
      for (final (stop, label, selected) in [
        ('library.downloads', 'Downloads\n3', true),
        ('library.bookmarks', 'Bookmarks', false),
        ('modes.tmdb', 'TMDB', false),
        ('modes.anime', 'Anime', true),
      ]) {
        expect(
          tester.getSemantics(_stop(stop)),
          isSemantics(
            isButton: true,
            label: label,
            hasSelectedState: true,
            isSelected: selected,
            hasTapAction: true,
            isFocusable: true,
          ),
          reason: stop,
        );
      }
      handle.dispose();
    },
  );

  testWidgets(
    'a held Down on a TV tab enters once, and its repeats move nothing; with Shift held it enters nothing',
    (tester) async {
      var entered = 0;
      await pumpKit(
        tester,
        _Screen(onEnter: () => entered++),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await hold(tester, 'D', repeats: 4);
      expect([entered, focusedStopId()], [1, 'tabs.a'], reason: 'held');
      // With a modifier Down steers nothing, and enters nothing either.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await _key(tester, LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect([entered, focusedStopId()], [1, 'tabs.a'], reason: 'Shift');
    },
  );

  testWidgets(
    'a pending rest ends with no timer when OK chooses its tab, when the screen selects it, when it goes, and when the tabs leave the tree',
    (tester) async {
      final tabs = ValueNotifier<List<NfTab>>(_filters);
      final selected = ValueNotifier<String>('a');
      addTearDown(tabs.dispose);
      addTearDown(selected.dispose);
      final chosen = <String>[];
      final timers = <Timer>[];
      // The screen keeps the selection, and changes the tabs, itself.
      await pumpKit(
        tester,
        ListenableBuilder(
          listenable: Listenable.merge([tabs, selected]),
          builder: (context, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 24,
              children: [
                NfTabs(
                  id: 'tabs',
                  tabs: tabs.value,
                  selected: selected.value,
                  onSelected: chosen.add,
                ),
                const TestStop('content', autofocus: true, size: Size(240, 40)),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await _recordingTimers(timers, () async {
        // OK at once on b, and the screen keeps a selected, as one that loads
        // before it switches would: b is asked for once, and its rest is over.
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.b');
        await _key(tester, LogicalKeyboardKey.select);
        expect(chosen, ['b'], reason: 'OK');
        // Past the press look's 100 ms timer, inside the rest's 150.
        await tester.pump(const Duration(milliseconds: 120));
        expect(_active(timers), 0, reason: 'OK ended the rest');
        await tester.pump(const Duration(seconds: 1));
        expect(chosen, ['b'], reason: 'asked for once');
        chosen.clear();
        // 50 ms into b's rest, the screen selects b itself.
        await _key(tester, LogicalKeyboardKey.arrowLeft);
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.b');
        await tester.pump(const Duration(milliseconds: 50));
        expect(_active(timers), 1, reason: 'b rests');
        selected.value = 'b';
        await tester.pump();
        expect(_active(timers), 0, reason: 'the screen selected b');
        // 50 ms into c's rest, every tab goes, and focus leaves the tabs.
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.c');
        await tester.pump(const Duration(milliseconds: 50));
        expect(_active(timers), 1, reason: 'c rests');
        tabs.value = const [];
        await tester.pump();
        expect(_active(timers), 0, reason: 'c is gone');
      });
      await tester.pump(const Duration(seconds: 1));
      expect([chosen, tester.takeException()], [isEmpty, null]);
      // 50 ms into a rest, the tabs leave the tree.
      timers.clear();
      tabs.value = _filters;
      await pumpKit(
        tester,
        _Screen(chosen: chosen),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      await _recordingTimers(timers, () async {
        await _key(tester, LogicalKeyboardKey.arrowRight);
        await tester.pump(const Duration(milliseconds: 50));
        expect(_active(timers), 1, reason: 'b rests');
        await pumpKit(tester, const SizedBox());
        expect(_active(timers), 0, reason: 'the tabs left the tree');
      });
      await tester.pump(const Duration(seconds: 1));
      expect(chosen, isEmpty);
    },
  );

  testWidgets(
    'in a narrow box at 200 % text a label is cut, never a count or a check, and nothing overflows',
    (tester) async {
      const long = [
        NfTab(id: 'downloads', label: 'Downloads in progress', count: 120),
        NfTab(id: 'bookmarks', label: 'Bookmarks you kept'),
      ];
      const longModes = [
        NfTab(id: 'tmdb', label: 'The Movie Database'),
        NfTab(id: 'anime', label: 'Anime and more'),
      ];
      await pumpKit(
        tester,
        const Center(
          child: SizedBox(
            key: ValueKey('narrow'),
            width: 200,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfTabs(
                  id: 'library',
                  tabs: long,
                  selected: 'downloads',
                  onSelected: _noSelect,
                ),
                NfTabs(
                  id: 'modes',
                  tabs: longModes,
                  selected: 'tmdb',
                  style: NfTabsStyle.segmented,
                  onSelected: _noSelect,
                ),
              ],
            ),
          ),
        ),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      for (final label in [
        'Downloads in progress',
        'Bookmarks you kept',
        'The Movie Database',
        'Anime and more',
      ]) {
        expect(
          _paragraph(tester, label).didExceedMaxLines,
          isTrue,
          reason: label,
        );
      }
      final narrow = tester.getRect(find.byKey(const ValueKey('narrow')));
      for (final (what, end) in [
        ('the count', find.text('99+')),
        ('the check', find.byIcon(NfIcons.check)),
      ]) {
        final drawn = tester.getRect(end);
        expect(
          [
            drawn.width > 0,
            drawn.left >= narrow.left,
            drawn.right <= narrow.right,
          ],
          [true, true, true],
          reason: what,
        );
      }
      expect(_paragraph(tester, '99+').didExceedMaxLines, isFalse);
      // At 200 % the label's line is 36 dp: the segments grow to it, and the
      // tabs keep their 40.
      expect(
        [
          tester.getSize(_surfaceOf(_stop('modes.tmdb'))).height,
          tester.getSize(_pill).height,
          tester.getSize(_surfaceOf(_stop('library.downloads'))).height,
        ],
        [36, 36, 40],
      );
    },
  );

  // Task 3S-2, with the program lead's four conditions: tabs and segments that
  // do not fit share the width by need, where each had an equal share.
  group('a row that does not fit', () {
    testWidgets(
      'cuts no label while there is room for all, wherever the longest is',
      (tester) async {
        for (final (room, style, tabs) in [
          for (final (phone, long) in _phones.skip(1))
            for (final at in [0, 2, 3])
              (phone - _gutters, NfTabsStyle.tabs, _around(long, at)),
          (320 - _gutters, NfTabsStyle.segmented, _twoModes),
        ]) {
          final needs = await _needs(tester, tabs, style: style);
          expect(
            needs.reduce(math.max),
            greaterThan(room / tabs.length),
            reason: 'one needs more than an equal share of $room',
          );
          for (final direction in TextDirection.values) {
            for (final tab in tabs) {
              final why =
                  '${[for (final tab in tabs) tab.label]} in $room, '
                  '${direction.name}, ${tab.id} selected';
              await pumpKit(
                tester,
                _boxed(room, _Row(tabs, tab.id, style)),
                direction: direction,
              );
              expect(_cut(tester, tabs), isEmpty, reason: why);
              _expectPlaces(_places(tester, tabs), needs, reason: why);
              if (style == NfTabsStyle.segmented) {
                expect(
                  tester.getSize(_pill).width,
                  closeTo(needs.reduce((sum, need) => sum + need), .001),
                  reason: '$why: the pill lies round them',
                );
              }
            }
          }
        }
      },
    );

    testWidgets('choosing a tab moves nothing', (tester) async {
      for (final style in NfTabsStyle.values) {
        for (final direction in TextDirection.values) {
          for (final (room, scale, tabs) in [
            for (final (phone, long) in _phones)
              for (final scale in [1.0, 2.0])
                for (final at in [0, 2, 3])
                  (phone - _gutters, scale, _around(long, at)),
            // From where each fits an equal share while it isn't selected.
            for (final room in [320.0, 300.0, 270.0, 240.0, 200.0])
              if (style == NfTabsStyle.segmented) (room, 1.0, _twoModes),
          ]) {
            final why =
                '${style.name}, ${[for (final tab in tabs) tab.label]} in '
                '$room, $scale, ${direction.name}';
            final chosen = <String>[];
            await pumpKit(
              tester,
              _boxed(room, _Screen(tabs: tabs, style: style, chosen: chosen)),
              direction: direction,
              textScale: scale,
            );
            final widths = [
              for (final (_, width) in _places(tester, tabs)) width,
            ];
            for (final tab in [...tabs.skip(1), tabs.first]) {
              if (tab.id == chosen.lastOrNull) continue;
              await tester.tap(_stop('tabs.${tab.id}'));
              await tester.pump();
              if (tab.id != 'a') expect(chosen.last, tab.id, reason: why);
              _expectPlaces(
                _places(tester, tabs),
                widths,
                reason: '$why: ${tab.id} chosen',
              );
            }
            expect(tester.takeException(), isNull, reason: why);
          }
        }
      }
    });

    testWidgets(
      'the longest label gives way first, down to the next longest, and once '
      'all have to each has an equal share',
      (tester) async {
        // The longest alone: at 320 dp, and at 421 for the segments, whose
        // checks need more.
        for (final (style, room) in [
          (NfTabsStyle.tabs, 320 - _gutters),
          (NfTabsStyle.segmented, 421 - _gutters),
        ]) {
          for (final at in [0, 2, 3]) {
            final why = '${style.name}, the longest at $at';
            final tabs = _around('Title language', at);
            final needs = await _needs(tester, tabs, style: style);
            final others = [...needs]..removeAt(at);
            final rest = room - others.reduce((sum, need) => sum + need);
            expect(rest, greaterThan(others.reduce(math.max)), reason: why);
            await pumpKit(tester, _boxed(room, _Row(tabs, 'long', style)));
            expect(_cut(tester, tabs), ['Title language'], reason: why);
            _expectPlaces(
              _places(tester, tabs),
              [...others]..insert(at, rest),
              reason: why,
            );
          }
        }
        // At 200 % text the three longest, to one width; Year stays whole.
        final tabs = _around('Title language', 3);
        final needs = await _needs(tester, tabs, textScale: 2);
        final level = (421 - _gutters - needs[1]) / 3;
        await pumpKit(tester, _boxed(421 - _gutters, _Row(tabs)), textScale: 2);
        expect(_cut(tester, tabs), ['Genre', 'Rating', 'Title language']);
        _expectPlaces(_places(tester, tabs), [
          level,
          needs[1],
          level,
          level,
        ], reason: 'three give way');
        // At 320 dp all four.
        for (final style in NfTabsStyle.values) {
          await pumpKit(
            tester,
            _boxed(320 - _gutters, _Row(tabs, 'a', style)),
            textScale: 2,
          );
          expect(_cut(tester, tabs), hasLength(4), reason: style.name);
          _expectPlaces(_places(tester, tabs), [
            70,
            70,
            70,
            70,
          ], reason: '${style.name}: an equal share');
        }
      },
    );

    testWidgets(
      'one that only just fits is laid out as one with room to spare: each tab '
      'as wide as it draws, its label once',
      (tester) async {
        final tabs = _around('Title language', 1);
        for (final style in NfTabsStyle.values) {
          final needs = await _needs(tester, tabs, style: style);
          for (final tab in tabs) {
            final why = '${style.name}, ${tab.id} selected';
            final rows = <List<(double, double)>>[];
            for (final share in [200.0, needs.reduce(math.max) + .5]) {
              expect(
                await _layouts(
                  tester,
                  tabs,
                  () => pumpKit(
                    tester,
                    _boxed(share * tabs.length, _Row(tabs, tab.id, style)),
                    preset: FormFactorPreset.phoneLandscape,
                  ),
                ),
                [1, 1, 1, 1],
                reason: '$why, $share each',
              );
              rows.add(_places(tester, tabs));
            }
            expect(rows.last, rows.first, reason: why);
          }
        }
      },
    );

    testWidgets('no label is cut for less than a dp', (tester) async {
      final tabs = _around('Title language', 3);
      final needs = await _needs(tester, tabs);
      final all = needs.reduce((sum, need) => sum + need);
      for (final (lack, cut) in [
        (.9, isEmpty),
        (1.1, ['Title language']),
      ]) {
        await pumpKit(tester, _boxed(all - lack, _Row(tabs, 'long')));
        expect(_cut(tester, tabs), cut, reason: '$lack dp short');
      }
    });

    testWidgets(
      'no tab gets narrower than its 48 dp target while there is room for four',
      (tester) async {
        const tabs = [
          NfTab(id: 'a', label: 'A'),
          NfTab(id: 'b', label: 'B'),
          NfTab(id: 'long', label: 'Title language'),
          NfTab(id: 'c', label: 'C'),
        ];
        for (final (room, widths) in [
          (200.0, [48.0, 48.0, 56.0, 48.0]),
          (192.0, [48.0, 48.0, 48.0, 48.0]),
          // Less than four targets: an equal share, as ever.
          (188.0, [47.0, 47.0, 47.0, 47.0]),
        ]) {
          await pumpKit(tester, _boxed(room, const _Row(tabs)));
          expect(_cut(tester, tabs), ['Title language'], reason: '$room');
          _expectPlaces(_places(tester, tabs), widths, reason: '$room');
        }
      },
    );

    testWidgets(
      'a label is laid out once, and a second time only where it gives way; '
      'focus and a pointer lay out none again',
      (tester) async {
        // Each fits an equal share, as ever.
        expect(
          await _layouts(
            tester,
            _filters,
            () => pumpKit(tester, _boxed(300, const _Row(_filters))),
          ),
          [1, 1, 1],
          reason: 'a row that fits',
        );
        final tabs = _around('Title language', 2);
        for (final (style, room) in [
          (NfTabsStyle.tabs, 320 - _gutters),
          (NfTabsStyle.segmented, 421 - _gutters),
        ]) {
          expect(
            await _layouts(
              tester,
              tabs,
              () => pumpKit(tester, _boxed(room, _Row(tabs, 'long', style))),
            ),
            [1, 1, 2, 1],
            reason: '${style.name}: the longest gives way',
          );
          expect(
            await _layouts(tester, tabs, () async {
              await hover(tester, _stop('tabs.b'));
              await tester.pumpAndSettle();
            }),
            [0, 0, 0, 0],
            reason: '${style.name}: a pointer over a tab',
          );
        }
        // Focus fills a TV's segment white and turns its label black.
        await pumpKit(
          tester,
          _boxed(240, _Screen(tabs: tabs, style: NfTabsStyle.segmented)),
          preset: FormFactorPreset.tv,
        );
        expect(_cut(tester, tabs), isNotEmpty);
        expect(
          await _layouts(tester, tabs, () async {
            await press(tester, 'U R');
            await tester.pumpAndSettle();
          }),
          [0, 0, 0, 0],
          reason: 'focus on a TV',
        );
        expect(focusedStopId(), 'tabs.b');
      },
    );

    testWidgets(
      'keeps its tap targets, its focus order and what a screen reader hears',
      (tester) async {
        final handle = tester.ensureSemantics();
        final tabs = _around('Title language', 1);
        for (final style in NfTabsStyle.values) {
          for (final direction in TextDirection.values) {
            final why = '${style.name}, ${direction.name}';
            final chosen = <String>[];
            await pumpKit(
              tester,
              _boxed(
                320 - _gutters,
                _Screen(tabs: tabs, style: style, chosen: chosen),
              ),
              direction: direction,
            );
            // The whole box of each takes the tap, corner to corner.
            for (final (i, tab) in [...tabs.skip(1), tabs.first].indexed) {
              final box = tester.getRect(_stop('tabs.${tab.id}'));
              expect(box.height, 48, reason: why);
              await tester.tapAt(
                i.isEven
                    ? box.topLeft + const Offset(1, 1)
                    : box.bottomRight - const Offset(1, 1),
              );
              await tester.pump();
              expect(chosen.last, tab.id, reason: '$why: a corner');
              expect(
                tester.getSemantics(_stop('tabs.${tab.id}')),
                isSemantics(
                  isButton: true,
                  label: tab.label,
                  hasSelectedState: true,
                  isSelected: true,
                  hasTapAction: true,
                ),
                reason: '$why: the whole label is heard',
              );
            }
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: why,
            );
            // From the first to the last by the arrows, and no further.
            await pumpKit(
              tester,
              _boxed(240, _Screen(tabs: tabs, style: style)),
              preset: FormFactorPreset.desktop,
              direction: direction,
            );
            expect(_cut(tester, tabs), isNotEmpty, reason: why);
            await press(tester, 'U');
            for (final tab in tabs) {
              expect(focusedStopId(), 'tabs.${tab.id}', reason: why);
              await press(tester, direction == TextDirection.rtl ? 'L' : 'R');
            }
            expect(focusedStopId(), 'tabs.c', reason: '$why: the last');
          }
        }
        handle.dispose();
      },
    );

    testWidgets(
      'a host that asks first how wide the tabs want to be cuts none, and one '
      'that asks for their size gets the size they have',
      (tester) async {
        for (final style in NfTabsStyle.values) {
          final tabs = _around('Title language', 1);
          final needs = await _needs(tester, tabs, style: style);
          final all = needs.reduce((sum, need) => sum + need);
          for (final room in [600.0, 381.0, 280.0, 240.0]) {
            for (final tab in tabs) {
              final why = '${style.name}, $room, ${tab.id} selected';
              await pumpKit(
                tester,
                _boxed(room, IntrinsicWidth(child: _Row(tabs, tab.id, style))),
                preset: FormFactorPreset.phoneLandscape,
              );
              final row = tester.renderObject<RenderBox>(find.byType(NfTabs));
              expect(
                row.size.width,
                closeTo(math.min(all, room), .001),
                reason: why,
              );
              if (all <= room) {
                expect(_cut(tester, tabs), isEmpty, reason: why);
              }
              expect(row.getDryLayout(row.constraints), row.size, reason: why);
              // The label's own line, in the middle of the row.
              final year = _paragraph(tester, 'Year');
              expect(
                row.getDryBaseline(row.constraints, TextBaseline.alphabetic),
                closeTo(
                  row.globalToLocal(year.localToGlobal(Offset.zero)).dy +
                      year.getDryBaseline(
                        year.constraints,
                        TextBaseline.alphabetic,
                      )!,
                  .001,
                ),
                reason: why,
              );
            }
          }
        }
      },
    );
  });

  kitGolden(
    'nf_tabs_narrow',
    () => const _NarrowSpecimen(),
  ); // rows that do not fit: by need, one label cut, all cut

  // Task 3S-2 (decision 10; M2): a dot on a tab that holds something.
  group('a dot', () {
    testWidgets(
      "follows the label, 6 dp across in the accent, ahead of a count; on a TV's white it is black",
      (tester) async {
        for (final (preset, ends, gap, countGap) in [
          (FormFactorPreset.phonePortrait, 16.0, 6.0, 8.0),
          (FormFactorPreset.desktop, 16.0, 6.0, 8.0),
          // The board's gap of 10 px.
          (FormFactorPreset.tv, 12.0, 5.0, 6.0),
        ]) {
          for (final direction in TextDirection.values) {
            for (final selected in ['a', 'c']) {
              final why = '${preset.name} ${direction.name}, $selected';
              await pumpKit(
                tester,
                Center(child: _Row(_dotted, selected)),
                preset: preset,
                direction: direction,
              );
              expect(_dotOf(_stop('tabs.b')), findsNothing, reason: why);
              for (final (id, label, count) in [
                ('a', 'Genre', null),
                ('c', 'Rating', find.byType(NfCountBadge)),
              ]) {
                final tab = _stop('tabs.$id');
                final parts = [
                  find.text(label),
                  _dotOf(tab),
                  ?count,
                ].map(tester.getRect).toList();
                final box = tester.getRect(_surfaceOf(tab));
                // From the start of the tab to its end.
                final marks = direction == TextDirection.ltr
                    ? [
                        box.left,
                        for (final part in parts) ...[part.left, part.right],
                        box.right,
                      ]
                    : [
                        -box.right,
                        for (final part in parts) ...[-part.right, -part.left],
                        -box.left,
                      ];
                expect(
                  [
                    for (var i = 0; i < marks.length; i += 2)
                      marks[i + 1] - marks[i],
                  ],
                  [
                    for (final wide in [
                      ends,
                      gap,
                      if (count != null) countGap,
                      ends,
                    ])
                      moreOrLessEquals(wide, epsilon: .001),
                  ],
                  reason: '$why: $label',
                );
                expect(
                  [parts[1].size, parts[1].center.dy, _dotColor(tester, tab)],
                  [const Size(6, 6), box.center.dy, _accent],
                  reason: '$why: $label',
                );
              }
            }
          }
        }
        // Focused on a TV, the face is white and its dot black.
        await pumpKit(
          tester,
          const _Screen(tabs: _dotted),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'U');
        expect(focusedStopId(), 'tabs.a');
        expect(
          [
            surfaceColor(tester, _stop('tabs.a')),
            _dotColor(tester, _stop('tabs.a')),
            _dotColor(tester, _stop('tabs.c')),
          ],
          [_text1, _black, _accent],
        );
      },
    );

    testWidgets(
      'is heard after the label in its own words, and a tab with none says nothing of it',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final direction in TextDirection.values) {
          await pumpKit(
            tester,
            const Center(child: _Row(_dotted)),
            direction: direction,
          );
          expect(
            [
              for (final tab in _dotted)
                tester.getSemantics(_stop('tabs.${tab.id}')).label,
            ],
            ['Genre\nfilter set', 'Year', 'Rating\nfilter set\n3'],
            reason: direction.name,
          );
          expect(
            tester.getSemantics(_stop('tabs.a')),
            isSemantics(isButton: true, isSelected: true, hasTapAction: true),
          );
        }
        handle.dispose();
      },
    );

    testWidgets('no segment has one, drawn or heard', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        const Center(child: _Row(_dotted, 'a', NfTabsStyle.segmented)),
      );
      expect(_dotOf(find.byType(NfTabs)), findsNothing);
      expect(tester.getSemantics(_stop('tabs.a')).label, 'Genre');
      handle.dispose();
    });

    testWidgets(
      'in a row that does not fit it keeps its place and its size, and the label gives way',
      (tester) async {
        const tabs = [
          ..._filters,
          NfTab(id: 'd', label: 'Title language', dotLabel: 'filter set'),
        ];
        final needs = await _needs(tester, tabs);
        final all = needs.reduce((sum, need) => sum + need);
        for (final direction in TextDirection.values) {
          // Room for all; for all but the dot, which cuts its own tab alone; and
          // for none.
          for (final (room, cut) in [
            (all, <String>[]),
            (all - 12, ['Title language']),
            (200.0, [for (final tab in tabs) tab.label]),
          ]) {
            final why = '$room, ${direction.name}';
            await pumpKit(
              tester,
              _boxed(room, const _Row(tabs, 'd')),
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            expect(_cut(tester, tabs), cut, reason: why);
            final tab = tester.getRect(_surfaceOf(_stop('tabs.d')));
            final dot = tester.getRect(_dotOf(_stop('tabs.d')));
            expect(
              [
                dot.size,
                direction == TextDirection.ltr
                    ? tab.right - dot.right
                    : dot.left - tab.left,
              ],
              [const Size(6, 6), moreOrLessEquals(16, epsilon: .001)],
              reason: why,
            );
          }
        }
      },
    );

    test('it is never without words', () {
      NfTab tab(String? dot) => NfTab(id: 'a', label: 'Genre', dotLabel: dot);
      expect(() => tab(''), throwsAssertionError);
      expect(() => tab(null), returnsNormally);
    });
  });

  kitGolden(
    'nf_tabs_dot',
    () => const _DotSpecimen(),
  ); // a dot on the selected tab and on another, and beside a count

  testWidgets(
    "the dot's golden specimen is drawn on every preset, in both directions, inside the window, and rests",
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          final shot = await pumpSpecimen(
            tester,
            const _DotSpecimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: why);
          expect(_dotOf(find.byType(NfTabs)), findsNWidgets(3), reason: why);
          final window =
              tester.view.physicalSize / tester.view.devicePixelRatio;
          expect(
            (Offset.zero & window).intersect(tester.getRect(shot)),
            tester.getRect(shot),
            reason: why,
          );
          await tester.binding.delayed(const Duration(seconds: 2));
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        }
      }
    },
  );

  testWidgets(
    'the golden specimen is drawn on every preset, in both directions, with no overflow, holds what the golden shows, and rests',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          final shot = await pumpSpecimen(
            tester,
            const _Specimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: why);
          expect(
            [
              find.byType(NfTabs),
              find.byType(NfInteractive),
              find.byType(NfCountBadge),
              find.text('3'),
              find.byIcon(NfIcons.check),
              _pill,
            ].map((f) => f.evaluate().length),
            [2, 5, 1, 1, 1, 1],
            reason: why,
          );
          expect(
            [
              for (final tab in tester.widgetList<NfInteractive>(
                find.byType(NfInteractive),
              ))
                tab.selected,
            ],
            [true, false, false, true, false],
            reason: '$why: one selected in each',
          );
          final window =
              tester.view.physicalSize / tester.view.devicePixelRatio;
          expect(
            (Offset.zero & window).intersect(tester.getRect(shot)),
            tester.getRect(shot),
            reason: '$why: inside the window',
          );
          await tester.binding.delayed(const Duration(seconds: 2));
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        }
      }
    },
  );

  // Fix round 1 (Ruling 3C-48): Down chooses the tab as OK does; OK and Down
  // select before they enter; the rest waits while the tabs are off show; a
  // focused TV tab's count is drawn on white.

  testWidgets(
    'Down within 150 ms of reaching a tab selects it, then calls onEnter, and leaves no timer',
    (tester) async {
      final log = <String>[];
      final timers = <Timer>[];
      await pumpKit(
        tester,
        _Screen(log: log, onEnter: () {}),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await _recordingTimers(timers, () async {
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.b');
        await tester.pump(const Duration(milliseconds: 50));
        // Down 50 ms into b's rest: b is chosen, so the screen enters b's
        // content, not a's.
        await _key(tester, LogicalKeyboardKey.arrowDown);
        expect(log, ['select b', 'enter while b selected'], reason: 'Down');
        expect(_active(timers), 0, reason: "Down ended b's rest");
      });
      await tester.pump(const Duration(seconds: 1));
      expect(log, [
        'select b',
        'enter while b selected',
      ], reason: 'b is chosen once');
      // Down on the selected tab enters it, and selects nothing again.
      log.clear();
      await press(tester, 'D');
      expect(log, ['enter while b selected'], reason: 'Down on the selected');
    },
  );

  testWidgets(
    'OK selects a TV tab before it calls onEnter, so the screen enters the content of the tab focus is on',
    (tester) async {
      final log = <String>[];
      await pumpKit(
        tester,
        _Screen(log: log, onEnter: () {}),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedStopId(), 'tabs.b');
      await _key(tester, LogicalKeyboardKey.select);
      expect(log, ['select b', 'enter while b selected']);
    },
  );

  testWidgets(
    'under TickerMode off a rest waits, and the tab focus is on gets a fresh 150 ms once ticking is on again',
    (tester) async {
      final chosen = <String>[];
      final timers = <Timer>[];
      final ticking = ValueNotifier<bool>(true);
      addTearDown(ticking.dispose);
      // A page that its shell keeps mounted under another, as an inactive tab
      // of an IndexedStack is kept.
      await pumpKit(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: ticking,
          builder: (context, on, page) => TickerMode(enabled: on, child: page!),
          child: _Screen(chosen: chosen),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await _recordingTimers(timers, () async {
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.b');
        await tester.pump(const Duration(milliseconds: 50));
        // 50 ms into b's rest the page goes off show: the rest waits.
        ticking.value = false;
        await tester.pump();
        expect(_active(timers), 0, reason: 'off show');
        await tester.pump(const Duration(seconds: 1));
        expect(chosen, isEmpty, reason: 'a second off show');
        // Focus moves on while it is off show: c arms nothing yet.
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.c');
        expect(_active(timers), 0, reason: 'c, off show');
        // On show again: c, where focus is, gets a fresh 150 ms.
        ticking.value = true;
        await tester.pump();
        expect(_active(timers), 1, reason: 'on show again');
        await tester.pump(const Duration(milliseconds: 149));
        expect(chosen, isEmpty, reason: '149 ms after it showed');
        await tester.pump(const Duration(milliseconds: 1));
        expect(chosen, ['c'], reason: '150 ms after it showed');
      });
    },
  );

  testWidgets(
    'in the background a rest waits, and the tab focus is on gets a fresh 150 ms on resume',
    (tester) async {
      final chosen = <String>[];
      final timers = <Timer>[];
      final binding = tester.binding;
      _resumeAtTearDown(tester);
      await pumpKit(
        tester,
        _Screen(chosen: chosen),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await _recordingTimers(timers, () async {
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(focusedStopId(), 'tabs.b');
        await tester.pump(const Duration(milliseconds: 50));
        // Home, 50 ms into b's rest: the rest waits from the first step out
        // of the foreground, as the hero's pause reads it (Ruling 3C-5).
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        expect(_active(timers), 0, reason: 'inactive');
        binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await binding.delayed(const Duration(seconds: 1));
        expect(chosen, isEmpty, reason: 'a second in the background');
        binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        expect(_active(timers), 0, reason: 'not resumed yet');
        // Resumed: b, where focus still is, gets a fresh 150 ms.
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        expect(_active(timers), 1, reason: 'resumed');
        await tester.pump(const Duration(milliseconds: 149));
        expect(chosen, isEmpty, reason: '149 ms after the resume');
        await tester.pump(const Duration(milliseconds: 1));
        expect(chosen, ['b'], reason: '150 ms after the resume');
      });
    },
  );

  // Ruling 3C-67 (the parked 3C-50; the 3C-5 re-review's probe P14): the
  // tabs read the app's lifecycle as they are mounted, so tabs built while
  // the app is not in front arm no rest until it is (Ruling 3C-48, m2).
  testWidgets(
    'tabs mounted while the app is not in front choose nothing until it is, and the tab focus is on gets 150 ms on resume',
    (tester) async {
      final chosen = <String>[];
      final binding = tester.binding;
      _resumeAtTearDown(tester);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await pumpKit(
        tester,
        _Screen(chosen: chosen),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      expect(focusedStopId(), 'tabs.a');
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedStopId(), 'tabs.b');
      await binding.delayed(const Duration(seconds: 1));
      expect(chosen, isEmpty, reason: 'a second, not in front');
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 149));
      expect(chosen, isEmpty, reason: '149 ms after the resume');
      await tester.pump(const Duration(milliseconds: 1));
      expect(chosen, ['b'], reason: '150 ms after the resume');
    },
  );

  testWidgets(
    'tabs that leave the tree with a rest pending hear no more of their ticker mode or of the app\'s lifecycle',
    (tester) async {
      final timers = <Timer>[];
      final ticking = ValueNotifier<bool>(true);
      final present = ValueNotifier<bool>(true);
      addTearDown(ticking.dispose);
      addTearDown(present.dispose);
      final binding = tester.binding;
      _resumeAtTearDown(tester);
      // The page's TickerMode stays when the tabs go.
      await pumpKit(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: ticking,
          builder: (context, on, page) => TickerMode(enabled: on, child: page!),
          child: ValueListenableBuilder<bool>(
            valueListenable: present,
            builder: (context, shown, _) =>
                shown ? const _Screen() : const SizedBox.shrink(),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'U');
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedStopId(), 'tabs.b');
      // The tabs go 50 ms into b's rest, with b still focused as they go.
      await tester.pump(const Duration(milliseconds: 50));
      present.value = false;
      await tester.pump();
      expect(find.byType(NfTabs), findsNothing);
      await _recordingTimers(timers, () async {
        ticking.value = false;
        await tester.pump();
        ticking.value = true;
        await tester.pump();
        binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
      });
      expect(timers, isEmpty, reason: 'nothing of the tabs armed a rest');
    },
  );

  testWidgets(
    'a focused TV tab draws its count on white, black with text-1 digits, at the same size; at rest the count is black on the accent',
    (tester) async {
      // The badge alone, in both forms.
      await pumpKit(
        tester,
        const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              NfCountBadge(count: 3),
              NfCountBadge(count: 7, onWhite: true),
            ],
          ),
        ),
      );
      final plain = find.byType(NfCountBadge).at(0);
      final onWhite = find.byType(NfCountBadge).at(1);
      expect(
        [
          surfaceColor(tester, plain),
          _style(tester, '3').color,
          surfaceColor(tester, onWhite),
          _style(tester, '7').color,
          tester.getSize(onWhite),
        ],
        [_accent, _black, _black, _text1, tester.getSize(plain)],
        reason: 'the badge',
      );
      // On a TV tab: on the accent at rest, on white while the tab has focus.
      await pumpKit(
        tester,
        const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              NfTabs(
                id: 'library',
                tabs: _library,
                selected: 'bookmarks',
                onSelected: _noSelect,
              ),
              TestStop('content', autofocus: true, size: Size(240, 40)),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final downloads = _stop('library.downloads');
      final badge = find.descendant(
        of: downloads,
        matching: find.byType(NfCountBadge),
      );
      final rest = tester.getSize(badge);
      expect(
        [surfaceColor(tester, badge), _style(tester, '3').color],
        [_accent, _black],
        reason: 'at rest',
      );
      await press(tester, 'U');
      await press(tester, 'L');
      expect(focusedStopId(), 'library.downloads');
      expect(
        [
          surfaceColor(tester, downloads),
          surfaceColor(tester, badge),
          _style(tester, '3').color,
          tester.getSize(badge),
        ],
        [_text1, _black, _text1, rest],
        reason: 'focused',
      );
      // The golden's specimen, on every preset, in both directions.
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          await pumpSpecimen(
            tester,
            const _OnWhiteSpecimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: why);
          expect(
            [
              for (final badge in tester.widgetList<NfCountBadge>(
                find.byType(NfCountBadge),
              ))
                (badge.count, badge.onWhite),
            ],
            [(3, true), (120, true)],
            reason: why,
          );
          await tester.binding.delayed(const Duration(seconds: 2));
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        }
      }
    },
  );

  kitGolden(
    'nf_count_badge_on_white',
    () => const _OnWhiteSpecimen(),
  ); // counts of 3 and 120 on the white of a TV's focus

  group('tabs that are too many for their box', () {
    final selected = ValueNotifier('a');
    final again = <String>[];

    Future<void> pump(
      WidgetTester tester, {
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
      TextDirection direction = TextDirection.ltr,
      double width = 200,
      String open = 'a',
      bool tightens = false,
    }) {
      selected.value = open;
      again.clear();
      return pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: width,
            child: ValueListenableBuilder(
              valueListenable: selected,
              builder: (context, tab, _) => NfTabs(
                id: 'many',
                tabs: _fourFilters,
                selected: tab,
                onSelected: (tab) => selected.value = tab,
                onReselected: () => again.add(selected.value),
                scrolls: true,
                tightens: tightens,
              ),
            ),
          ),
        ),
        preset: preset,
        direction: direction,
      );
    }

    /// How far the first label lies from the start of its tab.
    double reach(WidgetTester tester) =>
        tester.getTopLeft(find.text('Genre')).dx -
        tester.getTopLeft(_stop('many.a')).dx;

    /// How wide the box has to be for all of them as they are drawn.
    Future<double> whole(WidgetTester tester) async {
      await pump(tester, width: 390);
      return tester.getTopRight(_stop('many.d')).dx -
          tester.getTopLeft(_stop('many.a')).dx;
    }

    testWidgets('scroll whole, and the selected one comes into view', (
      tester,
    ) async {
      await pump(tester);
      expect(_paragraph(tester, 'Language').didExceedMaxLines, isFalse);
      expect(_stop('many.d').hitTestable(), findsNothing);
      selected.value = 'd';
      await tester.pumpAndSettle();
      expect(_stop('many.d').hitTestable(), findsOneWidget);
      expect(_stop('many.a').hitTestable(), findsNothing);
    });

    testWidgets('open on the selected one, also from right to left', (
      tester,
    ) async {
      for (final direction in TextDirection.values) {
        await tester.pumpWidget(const SizedBox());
        await pump(tester, direction: direction, open: 'd');
        expect(_stop('many.d').hitTestable(), findsOneWidget);
        expect(_stop('many.a').hitTestable(), findsNothing);
      }
    });

    testWidgets('scroll by a remote that walks them', (tester) async {
      await pump(tester, preset: FormFactorPreset.tv, width: 130);
      stopNode('many.a')!.requestFocus();
      await tester.pumpAndSettle();
      await press(tester, 'RRR', between: const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(selected.value, 'd');
      expect(_stop('many.d').hitTestable(), findsOneWidget);
    });

    testWidgets('stand still in a box that is wide enough', (tester) async {
      await pump(tester, width: 390);
      final before = tester.getTopLeft(find.text('Genre'));
      selected.value = 'd';
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Genre')), before);
    });

    testWidgets('lie closer where that lets all of them stand in the box', (
      tester,
    ) async {
      final needed = await whole(tester);
      expect(reach(tester), 16);
      await pump(tester, width: needed - 20);
      expect(
        _stop('many.d').hitTestable(at: Alignment.centerRight),
        findsNothing,
      );

      await pump(tester, width: needed - 20, tightens: true);
      expect(reach(tester), inInclusiveRange(8, 13));
      final box = tester.getRect(find.byType(NfTabs));
      expect(box.width, needed - 20);
      for (final id in ['a', 'b', 'c', 'd']) {
        final tab = tester.getRect(_stop('many.$id'));
        expect(tab.left, greaterThanOrEqualTo(box.left));
        expect(tab.right, lessThanOrEqualTo(box.right));
        expect(tab.width, greaterThanOrEqualTo(48));
      }
      // Another one's bolder label moves nothing out of it.
      final held = reach(tester);
      selected.value = 'd';
      await tester.pumpAndSettle();
      expect(reach(tester), held);
      expect(
        tester.getTopRight(_stop('many.d')).dx,
        lessThanOrEqualTo(box.right),
      );
    });

    testWidgets('keep their room where closer is not enough or not needed', (
      tester,
    ) async {
      final needed = await whole(tester);
      await pump(tester, width: needed + 20, tightens: true);
      expect(reach(tester), 16);
      await pump(tester, tightens: true);
      expect(reach(tester), 16);
      expect(_stop('many.d').hitTestable(), findsNothing);
      selected.value = 'd';
      await tester.pumpAndSettle();
      expect(_stop('many.d').hitTestable(), findsOneWidget);
    });

    testWidgets('never lie closer on a TV', (tester) async {
      await pump(tester, preset: FormFactorPreset.tv, width: 390);
      final apart = reach(tester);
      final needed =
          tester.getTopRight(_stop('many.d')).dx -
          tester.getTopLeft(_stop('many.a')).dx;
      await pump(
        tester,
        preset: FormFactorPreset.tv,
        width: needed - 10,
        tightens: true,
      );
      expect(reach(tester), apart);
    });

    testWidgets('say when the selected one is pressed again', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Genre'));
      expect(again, ['a']);
      await tester.tap(find.text('Year'));
      expect(again, ['a']);
      expect(selected.value, 'b');
    });
  });
}

/// The on-white golden's specimen (Ruling 3C-48): count badges of 3 and of
/// 120, which reads 99+, in their on-white form, on the `#F5F5F5` of a focused
/// TV control.
class _OnWhiteSpecimen extends StatelessWidget {
  const _OnWhiteSpecimen();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(color: _text1),
    child: Padding(
      padding: EdgeInsets.all(16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          NfCountBadge(count: 3, onWhite: true),
          NfCountBadge(count: 120, onWhite: true),
        ],
      ),
    ),
  );
}

/// A screen with tabs, as a screen keeps them: a stop above them, the tabs,
/// and below them the content, a stop that has focus first. A choice selects
/// the tab, as the screen's state would, and is recorded in [chosen] when one
/// is given. [log], when given, records each choice, `'select <id>'`, and each
/// call of [onEnter] with the tab the screen has selected as it comes,
/// `'enter while <id> selected'`.
class _Screen extends StatefulWidget {
  const _Screen({
    this.chosen,
    this.log,
    this.style = NfTabsStyle.tabs,
    this.tabs = _filters,
    this.selected = 'a',
    this.onEnter,
  });

  final List<String>? chosen;
  final List<String>? log;
  final NfTabsStyle style;
  final List<NfTab> tabs;
  final String selected;
  final VoidCallback? onEnter;

  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> {
  late String _selected = widget.selected;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 24,
      children: [
        const TestStop('above', size: Size(240, 40)),
        NfTabs(
          id: 'tabs',
          tabs: widget.tabs,
          selected: _selected,
          style: widget.style,
          onEnter: switch (widget.onEnter) {
            final onEnter? => () {
              widget.log?.add('enter while $_selected selected');
              onEnter();
            },
            null => null,
          },
          onSelected: (id) {
            widget.chosen?.add(id);
            widget.log?.add('select $id');
            setState(() => _selected = id);
          },
        ),
        const TestStop('content', autofocus: true, size: Size(240, 40)),
      ],
    ),
  );
}

/// [child] at the start of a box [width] wide, as a sheet holds its tabs.
Widget _boxed(double width, Widget child) => Center(
  child: SizedBox(
    width: width,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: child,
    ),
  ),
);

/// The tabs alone: `tabs` of [tabs] in [style], with [selected] selected.
class _Row extends StatelessWidget {
  const _Row(this.tabs, [this.selected = 'a', this.style = NfTabsStyle.tabs]);

  final List<NfTab> tabs;
  final String selected;
  final NfTabsStyle style;

  @override
  Widget build(BuildContext context) => NfTabs(
    id: 'tabs',
    tabs: tabs,
    selected: selected,
    style: style,
    onSelected: _noSelect,
  );
}

/// Tabs `tabs` in [style], `a` selected, leaving at their end when
/// [leavesAtEnd], else built without the option, at the kit's default, with
/// a stop `after` beside them in one band, `line`, as Explore's header keeps
/// its segments and Filters (Ruling 3F-62), over a stop `content` that has
/// focus first.
class _Line extends StatelessWidget {
  const _Line({required this.style, required this.leavesAtEnd});

  final NfTabsStyle style;
  final bool leavesAtEnd;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 24,
      children: [
        FocusGroup(
          id: 'line',
          kind: FocusGroupKind.band,
          entry: FocusEntry.first,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Without the option the tabs are built as any other screen
              // builds them, so the case reads the kit's own default.
              if (leavesAtEnd)
                NfTabs(
                  id: 'tabs',
                  tabs: _filters,
                  selected: 'a',
                  style: style,
                  leavesAtEnd: true,
                  onSelected: _noSelect,
                )
              else
                NfTabs(
                  id: 'tabs',
                  tabs: _filters,
                  selected: 'a',
                  style: style,
                  onSelected: _noSelect,
                ),
              const TestStop('after', size: Size(80, 40)),
            ],
          ),
        ),
        const TestStop('content', autofocus: true, size: Size(240, 40)),
      ],
    ),
  );
}

/// Library's tabs, Downloads selected with a count of 3, over Explore's modes
/// as segments, Anime selected. Nothing has focus.
class _Both extends StatelessWidget {
  const _Both();

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 24,
      children: [
        NfTabs(
          id: 'library',
          tabs: _library,
          selected: 'downloads',
          onSelected: _noSelect,
        ),
        NfTabs(
          id: 'modes',
          tabs: _modes,
          selected: 'anime',
          style: NfTabsStyle.segmented,
          onSelected: _noSelect,
        ),
      ],
    ),
  );
}

/// The golden's specimen (Ruling 3C-20): Library's tabs, Downloads selected
/// with its count, and Explore's modes as segments, Anime selected. At rest:
/// nothing has focus and no pointer is over it.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        NfTabs(
          id: 'golden.library',
          tabs: _library,
          selected: 'downloads',
          onSelected: _noSelect,
        ),
        NfTabs(
          id: 'golden.modes',
          tabs: _modes,
          selected: 'anime',
          style: NfTabsStyle.segmented,
          onSelected: _noSelect,
        ),
      ],
    ),
  );
}

/// The dot golden's specimen (Task 3S-2): Filters' tabs with a dot on the
/// selected one and on one that is not, and before a count.
class _DotSpecimen extends StatelessWidget {
  const _DotSpecimen();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        NfTabs(
          id: 'golden.filters',
          tabs: [
            NfTab(id: 'genre', label: 'Genre', dotLabel: 'filter set'),
            NfTab(id: 'year', label: 'Year'),
            NfTab(id: 'rating', label: 'Rating', dotLabel: 'filter set'),
          ],
          selected: 'genre',
          onSelected: _noSelect,
        ),
        NfTabs(
          id: 'golden.downloads',
          tabs: [
            NfTab(
              id: 'downloads',
              label: 'Downloads',
              count: 3,
              dotLabel: 'one failed',
            ),
            NfTab(id: 'bookmarks', label: 'Bookmarks'),
          ],
          selected: 'bookmarks',
          onSelected: _noSelect,
        ),
      ],
    ),
  );
}

/// The narrow golden's specimen (Task 3S-2): Filters' tabs and two segments in
/// boxes that hold all their labels by need, all but the longest, and fewer.
class _NarrowSpecimen extends StatelessWidget {
  const _NarrowSpecimen();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        // A TV's labels are smaller.
        for (final room
            in context.nf.device == DeviceClass.tv
                ? const [240.0, 210.0, 170.0]
                : const [320.0, 280.0, 240.0])
          SizedBox(
            width: room,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                NfTabs(
                  id: 'golden.filters.$room',
                  tabs: _fourFilters,
                  selected: 'a',
                  onSelected: _noSelect,
                ),
                NfTabs(
                  id: 'golden.modes.$room',
                  tabs: _twoModes,
                  selected: 'long',
                  style: NfTabsStyle.segmented,
                  onSelected: _noSelect,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
