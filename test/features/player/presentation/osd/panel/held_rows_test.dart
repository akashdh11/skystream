// The list of the options panel on mpv's screen: which rows show, and what stays
// where it is while others come, go and grow.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/osd/panel/held_rows.dart';
import 'package:skystream/features/player/presentation/osd/panel/side_scroll.dart';

/// A list in a view 300 high, of rows 50 high unless [heights] says otherwise.
class _List {
  _List(int count, {String? opensOn}) {
    rows = [for (var i = 0; i < count; i++) '$i'];
    held.update(rows, opensOn: opensOn);
  }

  final held = HeldRows();
  late List<String> rows;
  final heights = <String, double>{};
  String? focused;

  /// How many heights the last [lay] has asked for.
  int measured = 0;

  void update(List<String> keys) => held.update(rows = keys);

  /// Which rows show, each with its upper edge.
  Map<String, double> lay() {
    measured = 0;
    final shown = held.lay(
      view: 300,
      above: 8,
      below: 8,
      edge: 20,
      heightOf: (index) {
        measured++;
        return heights[rows[index]] ?? 50;
      },
      focused: focused,
    );
    return {for (final row in shown) rows[row.index]: row.top};
  }
}

void main() {
  test('five hundred rows cost what the ones in view cost', () {
    final list = _List(500, opensOn: '250');
    expect(list.lay(), hasLength(lessThanOrEqualTo(8)));
    expect(list.measured, lessThanOrEqualTo(9));
    list.held.scrollBy(100);
    list.lay();
    expect(list.measured, lessThanOrEqualTo(9));
    // The end of it, which the rows in view are left for.
    list.held.show('499');
    expect(list.lay().keys.last, '499');
    expect(list.measured, lessThanOrEqualTo(2 * 9));
  });

  group('it opens', () {
    test('at the top', () {
      expect(_List(20).lay(), {
        '0': 8,
        '1': 58,
        '2': 108,
        '3': 158,
        '4': 208,
        '5': 258,
      });
    });

    test('on the row that holds, in the middle', () {
      expect(_List(20, opensOn: '10').lay()['10'], 125);
    });

    test('and no lower than its first row, nor higher than its last', () {
      expect(_List(20, opensOn: '1').lay()['0'], 8);
      expect(_List(20, opensOn: '18').lay()['19'], 300 - 8 - 50);
      // A short one stands at the top.
      expect(_List(3, opensOn: '2').lay(), {'0': 8, '1': 58, '2': 108});
      expect(_List(0).lay(), isEmpty);
    });

    test('again with its next rows after it was empty', () {
      final list = _List(0)..lay();
      list.held.update(
        list.rows = [for (var i = 0; i < 20; i++) '$i'],
        opensOn: '10',
      );
      expect(list.lay()['10'], 125);
    });
  });

  group('the wheel', () {
    test('goes on by its step and stops at both ends', () {
      final list = _List(20)..lay();
      list.held.scrollBy(100);
      expect(list.lay()['2'], 8);
      list.held.scrollBy(-1000);
      expect(list.lay()['0'], 8);
      list.held.scrollBy(100000);
      expect(list.lay()['19'], 242);
      // Not the distance beyond the end has to be gone back.
      list.held.scrollBy(-50);
      expect(list.lay()['19'], 292);
    });

    test('several steps between two pictures count all', () {
      final list = _List(20)..lay();
      list.held
        ..scrollBy(100)
        ..scrollBy(100);
      expect(list.lay()['4'], 8);
    });
  });

  group('the focus', () {
    test('brings the next row in with an edge of the one after it', () {
      final list = _List(20)..lay();
      list
        ..focused = '4'
        ..held.show('4');
      // 208 to 258: with 20 of the next one it is in view already.
      expect(list.lay()['4'], 208);
      list
        ..focused = '5'
        ..held.show('5');
      expect(list.lay()['5'], 300 - 20 - 50);
      list
        ..focused = '0'
        ..held.show('0');
      expect(list.lay()['0'], 8);
    });

    test('finds a row that the wheel has left far away', () {
      final list = _List(200)..lay();
      list.held.show('150');
      expect(list.lay()['150'], 125);
    });

    test('shows the beginning of a row higher than the view', () {
      final list = _List(20)
        ..heights['3'] = 500
        ..lay();
      list.held.show('3');
      expect(list.lay()['3'], 20);
    });
  });

  group('what a person looks at stays', () {
    test('the row with the focus, while one over it grows', () {
      final list = _List(40, opensOn: '20')..focused = '20';
      final before = list.lay()['20'];
      list.heights['18'] = 90;
      expect(list.lay()['20'], before);
      list.update(['new', ...list.rows]);
      expect(list.lay()['20'], before);
    });

    test('else the first row that starts in the view', () {
      final list = _List(40, opensOn: '20');
      final before = list.lay();
      final first = before.entries.firstWhere((row) => row.value >= 0);
      list
        ..heights[before.keys.first] = 90
        ..update(['new', ...list.rows]);
      expect(list.lay()[first.key], first.value);
    });

    test('a list at its top shows what comes in over it', () {
      final list = _List(20)..lay();
      list.update(['new', ...list.rows]);
      expect(list.lay()['new'], 8);
    });

    test('a row that has gone leaves its place to the next one', () {
      final list = _List(40, opensOn: '20')..focused = '20';
      final before = list.lay()['20'];
      list
        ..update([...list.rows]..remove('20'))
        ..focused = '21';
      expect(list.held.heirOf('20', [for (var i = 0; i < 40; i++) '$i']), '21');
      expect(list.lay()['21'], before);
    });

    test('and the last one to the one before', () {
      final list = _List(4)
        ..focused = '3'
        ..lay();
      list.update(['0', '1', '2']);
      expect(list.held.heirOf('3', ['0', '1', '2', '3']), '2');
      expect(list.lay(), {'0': 8, '1': 58, '2': 108});
    });

    test('nothing is left of a list whose rows have all gone', () {
      final list = _List(4)..lay();
      list.update(['a', 'b']);
      expect(list.lay(), {'a': 8, 'b': 58});
    });
  });

  group('a strip of tabs', () {
    const tabs = {'a': 100.0, 'b': 100.0, 'c': 100.0, 'd': 100.0};

    test('stands still where there is room', () {
      final strip = SideScroll()..show('d');
      expect(strip.lay(tabs, gap: 10, room: 500), {
        'a': 0,
        'b': 110,
        'c': 220,
        'd': 330,
      });
    });

    test('brings one to the middle, and ends where it ends', () {
      final strip = SideScroll()..show('b');
      expect(strip.lay(tabs, room: 200)['b'], 50);
      strip.show('d');
      expect(strip.lay(tabs, room: 200)['d'], 100);
      strip.by(-1000);
      expect(strip.lay(tabs, room: 200)['a'], 0);
    });

    test('says how much of it lies past either end', () {
      final strip = SideScroll()..show('b');
      strip.lay(tabs, room: 200);
      expect((strip.before, strip.after), (50, 150));
      strip
        ..show('d')
        ..lay(tabs, room: 200);
      expect((strip.before, strip.after), (200, 0));
      strip.lay(tabs, room: 500);
      expect((strip.before, strip.after), (0, 0));
    });

    test('holds one in the middle as its place gets smaller, until somebody '
        'moves on', () {
      final strip = SideScroll()..show('b');
      Map<String, double> lay(double room) =>
          strip.lay(tabs, room: room, holds: true);
      expect(lay(200)['b'], 50);
      expect(lay(120)['b'], 10);
      strip.by(20);
      expect(lay(120)['b'], -10);
      expect(lay(200)['b'], -10);
    });
  });
}
