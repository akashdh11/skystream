// Plan 4A (Task 4A-2b; contract 1): where everything in a list of links
// stands, worked out before anything is built, and where the list goes as that
// changes. Plain sums: the list's own tests see them on the screen.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/sources/source_places.dart';
import 'package:skystream/common/sources/source_row.dart';

SourceRow _row(int id) => SourceRow(id: id, title: 'Link $id');

SourceSection _section(
  String id,
  List<int> rows, {
  String? heading,
  bool? open,
}) => SourceSection(
  id: id,
  heading: heading,
  rows: [for (final row in rows) _row(row)],
  open: open,
);

/// Cards 100 high, everything else 20, and 10 under each.
SourcePlaces _places(List<SourceSection> sections, {bool waiting = false}) =>
    SourcePlaces(
      sourceEntriesOf(sections, waiting: waiting),
      heightOf: (entry) => switch (entry) {
        SourceCardEntry() || SourceGhostEntry() => 100,
        _ => 20,
      },
      gap: 10,
      elementOf: (key) => key,
    );

List<Object> _keys(List<SourceSection> sections, {bool waiting = false}) => [
  for (final entry in sourceEntriesOf(sections, waiting: waiting)) entry.key,
];

void main() {
  group('the run of entries', () {
    test('a heading stands over its rows, and a row by its number', () {
      expect(
        _keys([
          _section('top', [7], heading: 'Top pick'),
          _section('ready', [3, 9], heading: 'Ready to play (2)'),
          _section('rest', [4]),
        ]),
        ['heading.top', 7, 'heading.ready', 3, 9, 4],
      );
    });

    test('a closed section is its line alone, an open one its line and its '
        'rows', () {
      expect(
        _keys([
          _section('unavailable', [3, 9], heading: '2 down', open: false),
        ]),
        ['fold.unavailable'],
      );
      expect(
        _keys([
          _section('unavailable', [3, 9], heading: '2 down', open: true),
        ]),
        ['fold.unavailable', 3, 9],
      );
    });

    test('a section with no row shows nothing, its heading included', () {
      expect(_keys([_section('ready', [], heading: 'Ready (0)')]), isEmpty);
      expect(
        _keys([_section('down', [], heading: '0 down', open: false)]),
        isEmpty,
      );
    });

    test('three placeholders wait for the first link, and go with it', () {
      expect(_keys([], waiting: true), ['waiting.0', 'waiting.1', 'waiting.2']);
      expect(
        _keys([
          _section('top', [7]),
        ], waiting: true),
        [7],
      );
    });
  });

  group('the places', () {
    final places = _places([
      _section('top', [7], heading: 'Top pick'),
      _section('ready', [3, 9], heading: 'Ready to play (2)'),
    ]);

    test('each starts where the one above it ends, with the gap', () {
      expect(
        [for (var i = 0; i < places.length; i++) places.startOf(i)],
        [0, 30, 140, 170, 280],
      );
      expect(places.extent, 390);
      expect(places.heightOf(1), 100);
    });

    test('an offset finds its entry, the gap under one counted to it, and '
        'past either end the first and the last', () {
      expect(
        [
          for (final offset in [-5.0, 0.0, 29.9, 30.0, 139.0, 140.0, 279.0])
            places.indexAt(offset),
        ],
        [0, 0, 0, 1, 1, 2, 3],
      );
      expect(places.indexAt(5000), 4);
    });

    test('an entry is found by its key', () {
      expect(places.indexOf(9), 4);
      expect(places.indexOf('heading.ready'), 2);
      expect(places.indexOf(12), isNull);
    });
  });

  group('what a spot lies on', () {
    final layout = SourceLayout(
      _places([
        _section('top', [7], heading: 'Top pick'),
        _section('ready', [3]),
      ]),
      head: 50,
      foot: 0,
    );

    test('a card from its top to its bottom, under what scrolls over it', () {
      // Heading 50 to 70, card 7 from 80 to 180, card 3 from 190 to 290.
      expect(layout.entryAt(80)?.key, 7);
      expect(layout.entryAt(179)?.key, 7);
      expect(layout.entryAt(190)?.key, 3);
    });

    test('nothing in a gap, over the first entry or past the last', () {
      for (final y in [-3.0, 0.0, 49.0, 185.0, 295.0, 900.0]) {
        expect(layout.entryAt(y), isNull, reason: '$y');
      }
    });
  });

  group('where the focus has the list scroll to', () {
    // Ten cards of 100 with 10 between, under a head of 50 and a heading of
    // 20 with its gap: card i starts at 80 + 110 i, and all is 1180 high.
    final layout = SourceLayout(
      _places([
        _section('all', [for (var i = 0; i < 10; i++) i], heading: 'All'),
      ]),
      head: 50,
      foot: 0,
    );
    double? reveal(int card, double at, {double view = 400}) =>
        layout.revealOf(card + 1, at: at, view: view, edge: 20);

    test('nowhere while the card and the edges of its neighbours show', () {
      expect(reveal(1, 100), isNull);
      expect(reveal(2, 100), isNull);
    });

    test('to the middle when the card, or the edge of the next one, does '
        'not', () {
      // Card 3 ends at 510 and the next one's edge at 540; the view at 500.
      expect(reveal(3, 100), 460 - 200);
      expect(reveal(3, 140), isNull);
      // Card 1 starts at 190, with the edge over it at 160.
      expect(reveal(1, 170), 240 - 200);
      expect(reveal(6, 0), 790 - 200);
    });

    test('to the very top for the first card, whose heading and the room over '
        'it show with it', () {
      expect(reveal(0, 300), 0);
      expect(reveal(0, 0), isNull);
    });

    test('over a first card with more above it than fits, as much of that as '
        'the card and the next edge leave', () {
      final tall = SourceLayout(layout.places, head: 350, foot: 0);
      // The card from 380 to 480, the next one's edge at 510.
      expect(tall.revealOf(1, at: 0, view: 400, edge: 20), 110);
    });

    test('to the end for the last card, and never past it', () {
      expect(layout.length, 1180);
      expect(reveal(9, 0), 1180 - 400);
    });

    test("in a view lower than a card, to the card's own top", () {
      expect(reveal(4, 0, view: 60), 520);
    });

    test('back into the list from past its start or its end', () {
      expect(reveal(1, -40), 0);
      final short = SourceLayout(
        _places([
          _section('all', [1, 2]),
        ]),
        head: 0,
        foot: 0,
      );
      expect(short.revealOf(0, at: 90, view: 400, edge: 20), 0);
    });
  });

  group('where the list goes as things change', () {
    /// Cards 100 high with 10 under each, from [head] down: card i starts at
    /// head + 110 i. [drawnBy] names the element of a card that isn't drawn by
    /// one of its own.
    SourceLayout list(
      List<int> rows, {
      double head = 0,
      Map<int, Object> drawnBy = const {},
    }) => SourceLayout(
      SourcePlaces(
        sourceEntriesOf([_section('all', rows)], waiting: true),
        heightOf: (_) => 100,
        gap: 10,
        elementOf: (key) => drawnBy[key] ?? key,
      ),
      head: head,
      foot: 0,
    );
    final ten = [for (var i = 0; i < 10; i++) i];

    /// In a view 400 high, once the person has moved, unless it says otherwise.
    SourceStand settle(
      SourceLayout? was,
      SourceLayout now, {
      required double at,
      double? here,
      double viewWas = 400,
      double view = 400,
      double lead = 0,
      double tail = 0,
      bool moved = true,
      Object? lit,
      Object? opensOn,
      double pulled = 0,
    }) => now.settle(
      was,
      (at: at, lead: lead, tail: tail),
      here: here ?? at,
      viewWas: viewWas,
      view: view,
      edge: 20,
      moved: moved,
      lit: lit,
      opensOn: opensOn,
      pulled: pulled,
    );

    /// A list at [at] that keeps no blank room.
    SourceStand stands(double at) => (at: at, lead: 0, tail: 0);

    test('its first rows open it on the one it is to open on, else on the one '
        'with the focus, else at its top', () {
      // Card 5 from 600 to 700, in the middle of the view.
      final now = list(ten, head: 50);
      for (final was in [null, list([], head: 50)]) {
        expect(settle(was, now, at: 0, opensOn: 5, lit: 7), stands(450));
        expect(settle(was, now, at: 0, opensOn: 99, lit: 5), stands(450));
        expect(settle(was, now, at: 0), stands(0));
      }
    });

    group('until the person moves,', () {
      final was = list(ten, head: 12);
      final now = list(ten, head: 40);

      test('what comes in over the first row shows at once; from then on that '
          'row stays where it is', () {
        expect(settle(was, now, at: 0, moved: false, lit: 0), stands(0));
        expect(settle(was, now, at: 0, lit: 0), stands(28));
      });

      test('a better link shows in the first place, with everything over '
          'it', () {
        final better = list([20, ...ten], head: 40, drawnBy: {20: 0, 0: 20});
        expect(settle(was, better, at: 0, moved: false, lit: 0), stands(0));
      });

      test('the first row stays whole under more than fits over it', () {
        // From 390 to 490, with the next one's edge at 520.
        final tall = list(ten, head: 390);
        expect(settle(was, tall, at: 0, moved: false, lit: 0), stands(120));
      });

      test('a list that was scrolled without a key stays where it is', () {
        expect(settle(was, now, at: 5, moved: false, lit: 0), stands(33));
      });

      test('and one with no focus in it stays at its top', () {
        expect(settle(was, now, at: 0, moved: false), stands(0));
      });
    });

    group('the row with the focus', () {
      test('stays where it is on the screen, and whoever takes it over stands '
          'there', () {
        final was = list(ten);
        expect(
          settle(was, list([20, 21, ...ten]), at: 150, lit: 3),
          stands(370),
        );
        // Card 3 has gone, and 4 has its place and its element.
        final gone = list([0, 1, 2, 4, 5, 6, 7, 8, 9], drawnBy: {4: 3});
        expect(settle(was, gone, at: 150, lit: 3), stands(150));
      });

      test('gets the blank room it needs for that, over it and under it', () {
        // From 220 on the screen, and the only one left.
        expect(settle(list([0, 1, 2]), list([2]), at: 0, lit: 2), (
          at: -220.0,
          lead: 220.0,
          tail: 290.0,
        ));
        expect(settle(list(ten), list([0, 1, 2, 3, 4]), at: 440, lit: 4), (
          at: 440.0,
          lead: 0.0,
          tail: 290.0,
        ));
      });

      test('that was the last one leaves the focus to the one over it, which '
          'stays where it is', () {
        // Card 9 has gone, and its element draws 8.
        final gone = list([0, 1, 2, 3, 4, 5, 6, 7, 8], drawnBy: {8: 9});
        expect(settle(list(ten), gone, at: 700, lit: 9), (
          at: 700.0,
          lead: 0.0,
          tail: 110.0,
        ));
      });

      test('that was whole stays whole, also in a lower view', () {
        // From 330 to 430 in a view that ended at 530 and now does at 430: it
        // goes to the middle, to show the next one's edge as well.
        final all = list(ten);
        expect(
          settle(all, all, at: 130, viewWas: 400, view: 300, lit: 3),
          stands(230),
        );
      });

      test('has none of that once it has been scrolled out of sight', () {
        final now = list([20, ...ten]);
        // Card 0 has the focus. The first row on the screen is 2.
        expect(settle(list(ten), now, at: 215, lit: 0), stands(325));
        expect(settle(list(ten), now, at: 215, lit: 9), stands(325));
      });

      test('has it from where the list is on its way to', () {
        // Card 6 from 660 to 760 is out of sight, and will be in the middle.
        expect(
          settle(list(ten), list([20, 21, ...ten]), at: 510, here: 100, lit: 6),
          stands(730),
        );
        // The list needs room to go on from where it is, past its new end.
        expect(settle(list(ten), list([0, 1]), at: 0, here: 300, lit: 0), (
          at: 0.0,
          lead: 0.0,
          tail: 480.0,
        ));
        // And past its new start.
        expect(
          settle(
            list([8, 9, 0, 1, 2]),
            list([0, 1, 2]),
            at: 150,
            here: 0,
            lit: 0,
          ),
          (at: -70.0, lead: 220.0, tail: 70.0),
        );
      });
    });

    group('with no row to hold,', () {
      test('a list at its very top stays there', () {
        expect(
          settle(list(ten), list([20, ...ten], head: 40), at: 0),
          stands(0),
        );
      });

      test('a part of what is over the rows stays where it is', () {
        for (final at in [1.0, 40.0, 107.0]) {
          expect(
            settle(list(ten, head: 108), list([20, ...ten], head: 136), at: at),
            stands(at),
            reason: '$at',
          );
        }
      });

      test('the rows stay where they are when that part has gone', () {
        expect(
          settle(list(ten, head: 108), list(ten, head: 60), at: 100),
          stands(52),
        );
        expect(
          settle(list(ten, head: 108), list(ten, head: 60), at: 60),
          stands(60),
        );
      });

      test('the first row that shows and is still there stays where it '
          'is', () {
        // At 150 that is card 1, from 110 to 210, or 2 when that has gone. In
        // the gap under 1 it is 2.
        final was = list(ten);
        expect(settle(was, list([20, ...ten]), at: 150), stands(260));
        expect(
          settle(was, list([20, 21, 0, 2, 3, 4, 5, 6]), at: 150),
          stands(260),
        );
        expect(
          settle(was, list([20, 21, 0, 2, 1, 3, 4, 5]), at: 215),
          stands(325),
        );
      });

      test('a heading is no row, and none of those below the view is '
          'followed', () {
        SourceLayout ready(List<int> rows) => SourceLayout(
          _places([
            _section('top', [0], heading: 'Top pick'),
            _section('ready', rows, heading: 'Ready'),
          ]),
          head: 0,
          foot: 0,
        );
        // The heading from 140 to 160, card 1 from 170.
        final was = ready([1, 2, 3, 4, 5, 6]);
        expect(settle(was, ready([9, 1, 2, 3, 4, 5, 6]), at: 145), stands(255));
        // Cards 1 to 4 show and go; 5 comes to another place under them.
        expect(
          settle(was, ready([11, 12, 13, 14, 15, 5, 6]), at: 145),
          stands(145),
        );
      });

      test('one that got shorter ends where its last row does, but for how '
          'far a finger pulls it', () {
        final was = list(ten), now = list([0, 1, 2, 3, 4, 5]);
        expect(settle(was, now, at: 500), stands(260));
        expect(settle(was, now, at: 730, pulled: 30), stands(290));
        expect(settle(was, now, at: -30, pulled: -30), stands(-30));
        expect(settle(was, list([0, 1]), at: 500), stands(0));
      });
    });

    group('while nothing changes,', () {
      final short = list([0]);

      test('blank room goes as soon as it is scrolled out of view, and none is '
          'added', () {
        expect(settle(short, short, at: -100, lead: 220, tail: 290), (
          at: -100.0,
          lead: 100.0,
          tail: 290.0,
        ));
        expect(settle(short, short, at: 0, lead: 100, tail: 290), stands(0));
        final all = list(ten);
        expect(settle(all, all, at: -40), stands(-40));
      });

      test('a list stays where it is, whatever has the focus and past its ends '
          'too', () {
        final all = list(ten);
        expect(settle(all, all, at: 760), stands(760));
        expect(settle(all, all, at: 0, moved: false, lit: 9), stands(0));
      });

      test('a trace of an offset is none', () {
        expect(settle(short, short, at: 1e-12, tail: 290), stands(0));
      });
    });
  });
}
