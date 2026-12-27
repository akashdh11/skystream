// Plan 4A (Task 4A-2b; contract 1): what a press on a list of links is for,
// while the links under it change. Without a screen: the list's own tests press
// the real cards.
import 'dart:ui' show Offset, Rect;

import 'package:clock/clock.dart' show Clock, withClock;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/sources/source_places.dart';
import 'package:skystream/common/sources/source_presses.dart';
import 'package:skystream/common/sources/source_row.dart';

/// Links that can all be saved, in cards of 100 with 10 under each, from [head]
/// down: card i starts at head + 110 i. Each is drawn by an element of its own,
/// but for those that [drawnBy] names one for.
SourceLayout _cards(
  List<int> ids, {
  double head = 0,
  Map<int, Object> drawnBy = const {},
}) => _laidOut(
  [
    SourceSection(
      id: 'all',
      rows: [
        for (final id in ids)
          SourceRow(id: id, title: '$id', download: SourceDownload.offered),
      ],
    ),
  ],
  head: head,
  drawnBy: drawnBy,
);

SourceLayout _laidOut(
  List<SourceSection> sections, {
  double head = 0,
  Map<int, Object> drawnBy = const {},
}) => SourceLayout(
  SourcePlaces(
    sourceEntriesOf(sections, waiting: true),
    heightOf: (_) => 100,
    gap: 10,
    elementOf: (key) => drawnBy[key] ?? key,
  ),
  head: head,
  foot: 0,
);

/// The middle of the first card of a list that is at its top.
const _first = Offset(50, 50);

SourceChoice _play(Object key) => (key: key, download: false);
SourceChoice _save(Object key) => (key: key, download: true);

void main() {
  final start = DateTime.utc(2026, 12, 22, 12);
  late DateTime now;
  late SourcePresses presses;
  setUp(() {
    now = start;
    presses = SourcePresses()
      ..buttons[SourceSectionTone.plain] = const Rect.fromLTRB(
        300,
        30,
        340,
        70,
      );
  });

  /// What [run] says [ms] after the start.
  T at<T>(int ms, T Function() run) {
    now = start.add(Duration(milliseconds: ms));
    return withClock(Clock(() => now), run);
  }

  /// A tap in no time on [list], which no widget took.
  SourceChoice? tap(
    int ms,
    SourceLayout list, {
    Offset point = _first,
    double offset = 0,
  }) => at(ms, () {
    presses
      ..down(1, point, list, offset)
      ..up(1);
    return presses.tapped(list, offset);
  });

  /// A key on what [element] draws in [list].
  SourceChoice? key(
    int ms,
    Object element,
    SourceLayout list, {
    bool button = false,
  }) => at(ms, () {
    final entry = list.places.entries[list.places.indexOfElement(element)!];
    return presses.pressed(element, (
      key: entry.key,
      download: button,
    ), list.places);
  });

  group('a tap', () {
    test('picks what stood there before a change, for half a second', () {
      final after = _cards([9, 1, 2]);
      at(0, () => presses.note(_cards([1, 2])));
      expect(tap(0, after), _play(1));
      expect(tap(499, after), _play(1));
      expect(tap(500, after), _play(9));
    });

    test('picks what stood there half a second ago, of several changes', () {
      final after = _cards([4, 3, 2, 1]);
      at(0, () => presses.note(_cards([1, 2, 3, 4])));
      at(200, () => presses.note(_cards([2, 1, 3, 4])));
      at(400, () => presses.note(_cards([3, 2, 1, 4])));
      expect(tap(450, after), _play(1));
      expect(tap(550, after), _play(2));
      expect(tap(750, after), _play(3));
      expect(tap(900, after), _play(4));
    });

    test('counts back how far those changes scrolled the list', () {
      // Link 1 stayed under the finger, until the last change put 9 there.
      final after = _cards([5, 6, 4, 9, 1, 2, 3]);
      at(0, () => presses.note(_cards([1, 2, 3, 7, 8]), moved: 110));
      at(200, () => presses.note(_cards([4, 1, 2, 3, 7, 8]), moved: 220));
      expect(tap(300, after, offset: 330), _play(1));
      expect(tap(600, after, offset: 330), _play(1));
      expect(tap(900, after, offset: 330), _play(9));
    });

    test('picks what is there now when what stood there has gone', () {
      at(0, () => presses.note(_cards([1, 2])));
      expect(tap(100, _cards([9, 2])), _play(9));
    });

    test('that was held down while links came in picks what it went down on, '
        'whichever widget took it', () {
      final before = _cards([1, 2]);
      final after = _cards([9, 1, 2]);
      at(0, () => presses.down(1, _first, before, 0));
      at(100, () => presses.note(before));
      at(900, () {
        presses.up(1);
        expect(presses.tapped(after, 0), _play(1));
        expect(presses.pressed(9, _play(9), after.places), _play(1));
      });
    });

    test('that went down on another row than is there now picks it, also when '
        'that row was new itself', () {
      // 9 came in just before the finger went down: 1 was read there. Then 8
      // takes the place as well.
      final after = _cards([8, 9, 1]);
      at(0, () => presses.note(_cards([1])));
      at(100, () => presses.down(1, _first, _cards([9, 1]), 0));
      at(200, () => presses.note(_cards([9, 1])));
      at(300, () {
        presses.up(1);
        expect(presses.tapped(after, 0), _play(1));
      });
    });

    test('is for what the widget under it says while nothing changes', () {
      final list = _cards([1, 2]);
      at(0, () => presses.note(_cards([2, 1])));
      at(500, () {
        presses
          ..down(1, _first, list, 0)
          ..up(1);
        expect(presses.pressed(2, _save(2), list.places), _save(2));
      });
    });

    test('that went down over the rows picks none that comes under it, nor one '
        'that came there just before', () {
      final before = _cards([1], head: 110);
      final after = _cards([9, 1]);
      at(0, () => presses.down(1, _first, before, 0));
      at(100, () => presses.note(before));
      at(200, () {
        presses.up(1);
        expect(presses.tapped(after, 0), isNull);
        expect(presses.pressed(9, _play(9), after.places), isNull);
      });
      // They still aim at the chip that was there.
      expect(tap(300, after), isNull);
      expect(tap(600, after), _play(9));
    });

    test('for something that has gone picks nothing of another sort', () {
      const onButton = Offset(320, 50);
      SourceLayout only(int id, {bool? open}) => _laidOut([
        SourceSection(
          id: 'down',
          heading: '1 unavailable',
          rows: [SourceRow(id: id, title: '$id')],
          open: open,
        ),
      ]);
      // Link 3 had no button where 9 has one now.
      final bare = _laidOut(const [
        SourceSection(
          id: 'all',
          rows: [SourceRow(id: 3, title: '3')],
        ),
      ]);
      at(0, () => presses.note(bare));
      expect(tap(100, _cards([9, 2]), point: onButton), isNull);
      expect(tap(100, _cards([9, 2])), _play(9));
      // The line of a section, and then a link; and the other way round.
      at(1000, () => presses.note(only(1, open: false)));
      expect(tap(1100, _cards([9, 2])), isNull);
      at(2000, () => presses.note(_cards([1, 2])));
      expect(tap(2100, only(9, open: false)), isNull);
      expect(tap(2600, only(9, open: false)), _play('fold.down'));
    });

    test('on a still card picks the link that has taken its place, but none '
        'that does while it is held down', () {
      final still = _laidOut(const []);
      final after = _cards([1, 2]);
      at(0, () => presses.down(1, _first, still, 0));
      at(100, () => presses.note(still));
      at(200, () => presses.up(1));
      expect(presses.tapped(after, 0), isNull);
      expect(tap(300, after), _play(1));
    });

    test('on a heading picks nothing, and on the line of a section that '
        'line', () {
      SourceSection section({bool? open}) => SourceSection(
        id: 'down',
        heading: '1 unavailable',
        rows: const [SourceRow(id: 1, title: '1')],
        open: open,
      );
      expect(tap(0, _laidOut([section()])), isNull);
      expect(tap(0, _laidOut([section(open: true)])), _play('fold.down'));
    });

    test('on the button to save a link is for that link, and for none when it '
        'has gone', () {
      const onButton = Offset(320, 50);
      at(0, () => presses.note(_cards([1, 2])));
      expect(tap(100, _cards([9, 1, 2]), point: onButton), _save(1));
      expect(tap(100, _cards([9, 2]), point: onButton), _save(9));
      at(100, () {
        presses
          ..down(1, onButton, _cards([9, 2]), 0)
          ..up(1);
        // The card under it, but not its button, took it.
        expect(presses.pressed(9, _play(9), _cards([9, 2]).places), isNull);
      });
    });

    test('at the place of that button plays a link that has none', () {
      final list = _laidOut(const [
        SourceSection(
          id: 'all',
          rows: [SourceRow(id: 3, title: '3')],
        ),
      ]);
      expect(tap(0, list, point: const Offset(320, 50)), _play(3));
    });

    test('is nothing when no finger went down on a row, as when it only '
        'stopped the list, or when it was given up', () {
      final list = _cards([1, 2]);
      presses.up(1);
      expect(presses.tapped(list, 0), isNull);
      presses
        ..down(2, _first, list, 0)
        ..cancel(2)
        ..up(2);
      expect(presses.tapped(list, 0), isNull);
    });
  });

  group('a key', () {
    /// Link 1 had the focus, on the element that draws 9 from the change on.
    final before = _cards([1, 2]);
    final after = _cards([9, 1, 2], drawnBy: const {9: 1, 1: 'new'});

    test('picks what the row with the focus said before a change, for half a '
        'second', () {
      at(0, () {
        presses
          ..focusOn(1)
          ..note(before);
      });
      expect(key(0, 1, after), _play(1));
      expect(key(499, 1, after), _play(1));
      expect(key(500, 1, after), _play(9));
    });

    test('picks what the row says now when the focus came to it since', () {
      at(0, () {
        presses
          ..focusOn(2)
          ..note(before);
      });
      at(10, () => presses.focusOn(1));
      expect(key(20, 1, after), _play(9));
      // It was told of the same row again, and what changes from now on counts.
      at(30, () {
        presses
          ..focusOn(1)
          ..note(after);
      });
      final last = _cards(
        [8, 9, 1, 2],
        drawnBy: const {8: 1, 9: 'newer', 1: 'new'},
      );
      expect(key(40, 1, last), _play(9));
    });

    test('picks what the row says now when the focus left it and came '
        'back', () {
      at(0, () {
        presses
          ..focusOn(1)
          ..note(before);
      });
      at(10, () => presses.focusOn(null));
      at(20, () => presses.focusOn(1));
      expect(key(30, 1, after), _play(9));
    });

    test('goes by the change also when the focus went to another part of the '
        'row since', () {
      at(0, () {
        presses
          ..focusOn(1)
          ..note(before);
      });
      at(10, () => presses.focusOn(1));
      expect(key(20, 1, after, button: true), _save(1));
    });

    test('that a screen reader gives a row without the focus goes by the '
        'change', () {
      at(0, () => presses.note(before));
      at(10, () => presses.focusOn('new'));
      expect(key(20, 1, after), _play(1));
    });

    test('picks the link there now where the row is new, or what it said has '
        'gone', () {
      at(0, () {
        presses
          ..focusOn(1)
          ..note(before);
      });
      expect(key(100, 'new', after), _play(1));
      expect(key(100, 1, _cards([9, 2], drawnBy: const {9: 1})), _play(9));
    });

    test('is still for a button that has just gone, until the focus comes to '
        'the row anew', () {
      at(0, () {
        presses
          ..focusOn(1)
          ..note(before, lost: 1)
          ..note(before);
      });
      expect(key(10, 1, before), _save(1));
      // Its link has gone, and another one is not to be played for it.
      expect(key(10, 1, _cards([9, 2], drawnBy: const {9: 1})), isNull);
      expect(key(10, 2, before), _play(2));
      expect(key(500, 1, before), _play(1));

      at(1000, () => presses.note(before, lost: 1));
      at(1010, () => presses.focusOn(2));
      at(1020, () => presses.focusOn(1));
      expect(key(1030, 1, before), _play(1));
    });

    test('on a button to save a link is for the one it was for', () {
      at(0, () {
        presses
          ..focusOn(1)
          ..note(before);
      });
      expect(key(100, 1, after, button: true), _save(1));
    });

    test(
      'is no tap: the press that came up last is over with its event',
      () async {
        final list = _cards([1, 2]);
        at(0, () {
          presses
            ..down(1, _first, list, 0)
            ..note(list)
            ..up(1);
        });
        await null;
        expect(at(10, () => presses.tapped(list, 0)), isNull);
        expect(key(600, 2, list), _play(2));
      },
    );
  });
}
