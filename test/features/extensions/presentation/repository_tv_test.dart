// A repository's page under a TV's remote (plan 6C-11): the key table of its
// head and its rows, where the arrows come in, what is read in a panel, and
// where the focus is while its buttons work.
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show SafeStartDecision;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/hub_tv.dart'
    show HubTvText;

import '../../../support/app_golden.dart';
import '../domain/support/hub_shelf.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart' show hubGroup, rowStop;
import '../support/hub_remote.dart';
import '../support/repository_world.dart';

const String _section = 'settings-list.skystream';
final String _group = '$hubGroup-${tokenOf('one')}';
final String _more = '$_group.more';
final String _way = '$_group.way';
final String _all = '$_group.install-all';
final String _refresh = '$_group.refresh';
final String _remove = '$_group.remove';
final String _search = '$_group.search';

/// The chips over a long list, of which one that names no kind has the first.
final String _chip = '$_group.filters.all';

String _row(String id) => '$_group.${listedKey('one', id)}.open';

List<String> _names(int count) => [
  for (var i = 0; i < count; i++) 'a${'$i'.padLeft(3, '0')}',
];

/// Ninety lines on a TV, so that a few screens of it are left out.
final String _long = [
  for (var i = 1; i <= 60; i++) 'Sentence $i of what this repository says.',
].join(' ');

/// The page of the repository "one" of [world], open from its row on the hub.
Future<HubRemote> _open(
  WidgetTester tester,
  RepositoryWorld world, {
  TextDirection direction = TextDirection.ltr,
  SafeStartDecision decision = SafeStartDecision.normal,
  Locale? locale,
}) async {
  final remote = await HubRemote.open(
    tester,
    world.stage,
    textDirection: direction,
    decision: decision,
    locale: locale == null ? null : ValueNotifier(locale),
  );
  await remote.press(direction == TextDirection.ltr ? 'R' : 'L');
  await remote.place(rowStop(tokenOf('one')));
  await remote.press('O');
  expect(find.byType(RepositoryPage), findsOneWidget);
  return remote;
}

/// Everything a head can have: a long description, a list that couldn't be read
/// with a way on, a search and the chips.
RepositoryWorld _whole() => RepositoryWorld({'one': _names(14)})
  ..words = {'one': _long}
  ..faults = {'one': faultOf(CatalogFaultCode.needsPerson, host: 'one.test')}
  ..tell();

void main() {
  setUpAll(loadAppTestFonts);

  group('the key table', () {
    for (final direction in TextDirection.values) {
      testWidgets('of a head with all it can have, ${direction.name}', (
        tester,
      ) async {
        final remote = await _open(tester, _whole(), direction: direction);
        final (start, end) = direction == TextDirection.ltr
            ? ('L', 'R')
            : ('R', 'L');
        final rows = [for (final id in _names(14)) _row(id)];
        // Each stop, and where ↑, ↓, ← and → lead from it.
        for (final (stop, up, down, back, on) in [
          (_more, _more, _way, _section, _more),
          (_way, _more, _all, _section, _way),
          (_all, _way, _search, _section, _refresh),
          (_refresh, _way, _search, _all, _remove),
          (_remove, _way, _search, _refresh, _remove),
          (_search, _all, _chip, _section, _search),
          (_chip, _search, rows[0], _section, _chip),
          (rows[0], _chip, rows[1], _section, '${rows[0]}.control'),
          (
            '${rows[0]}.control',
            _chip,
            '${rows[1]}.control',
            rows[0],
            '${rows[0]}.control',
          ),
          (rows[1], rows[0], rows[2], _section, '${rows[1]}.control'),
        ]) {
          for (final (key, to) in [
            ('U', up),
            ('D', down),
            (start, back),
            (end, on),
          ]) {
            // ↑ from under the line of buttons goes to the one that was left.
            if (stop == _search && key == 'U') await remote.place(_all);
            await remote.place(stop);
            expect(await remote.to(key), to, reason: '$key from $stop');
          }
        }
        // The last row stays.
        await remote.place(rows[0]);
        await remote.hold('D', repeats: 16);
        await remote.settle();
        expect(remote.at, rows[13]);
        expect(await remote.to('U'), rows[12]);
        await remote.hold('U', repeats: 12);
        await remote.settle();
      });
    }

    for (final (count, isSearched) in [(14, true), (3, false)]) {
      testWidgets('the line of buttons is one step, and ↑ from the '
          '${isSearched ? 'search' : 'first row'} comes back to the one that '
          'was left', (tester) async {
        final names = _names(count);
        final remote = await _open(tester, RepositoryWorld({'one': names}));
        final below = isSearched ? _search : _row(names.first);
        for (final button in [_all, _refresh, _remove]) {
          await remote.place(button);
          expect(await remote.to('D'), below, reason: '↓ from $button');
          expect(await remote.to('U'), button, reason: '↑ back to it');
        }
      });
    }

    testWidgets('at a safe start there is Remove, and the rows ask nothing', (
      tester,
    ) async {
      final remote = await _open(
        tester,
        RepositoryWorld({'one': _names(3)}),
        decision: hubSafeStart,
      );
      expect(remote.at, _row('a000'));
      expect(await remote.to('R'), _row('a000'));
      expect(await remote.to('U'), _remove);
      expect(await remote.to('R'), _remove);
      expect(await remote.to('L'), _section);
    });
  });

  group('the arrows come in', () {
    testWidgets('on the first row', (tester) async {
      final remote = await _open(tester, _whole());
      expect(remote.at, _row('a000'));
      expect(await remote.to('L'), _section);
      expect(await remote.to('R'), _row('a000'));
    });

    testWidgets('on what helps, when no list is there', (tester) async {
      final world = RepositoryWorld({'one': null})
        ..faults = {'one': faultOf(CatalogFaultCode.timeout)}
        ..tell();
      final remote = await _open(tester, world);
      // The page fetches its list by itself first.
      for (var i = 0; i < 5; i++) {
        for (final pass in world.stage.passes.toList()) {
          pass.end();
        }
        await remote.settle();
      }
      // Once more, now that it is known.
      expect(await remote.to('B'), rowStop(tokenOf('one')));
      await remote.press('O');
      expect(remote.at, _way);
      expect(await remote.to('D'), _refresh);
      expect(await remote.to('R'), _remove);
      expect(await remote.to('U'), _way);
    });

    testWidgets('on Refresh while an unread list is fetched, and then stay '
        'there', (tester) async {
      final world = RepositoryWorld({'one': null});
      final remote = await _open(tester, world);
      expect(remote.at, _refresh);
      world
        ..lists = {'one': _names(14)}
        ..tell();
      await remote.settle();
      expect(remote.at, _refresh);
      world.stage.pass.end();
      await remote.settle();
      expect(remote.at, _refresh);
      expect(await remote.to('L'), _all);
      expect(await remote.to('R'), _refresh);
      expect(await remote.to('D'), _search);
      expect(await remote.to('D'), _chip);
      expect(await remote.to('D'), _row('a000'));
    });

    for (final (name, key) in [
      ('on the first row once it is there', null),
      ('where a key has taken the focus', 'R'),
    ]) {
      testWidgets('$name, when the shelf was only reading the list, as right '
          'after the repository was added', (tester) async {
        final world = RepositoryWorld({'one': null})
          ..coming = {'one'}
          ..tell();
        final remote = await _open(tester, world);
        final went = key == null ? null : await remote.to(key);
        world
          ..coming = {}
          ..lists = {'one': _names(14)}
          ..tell();
        await remote.settle();
        expect(remote.at, went ?? _row('a000'));
        expect(
          world.stage.passes.where((pass) => pass.isReading),
          isEmpty,
          reason: 'nothing is fetched for a list that is there',
        );
      });
    }

    testWidgets(
      'on Refresh while the hub reads its lists, and then stay there',
      (tester) async {
        final world = RepositoryWorld({'one': null});
        final remote = await HubRemote.open(tester, world.stage);
        // The hub is chosen now, and has the unread lists read.
        await remote.press('R');
        await remote.settle();
        // It has found one: from now on the reading is told of.
        world.stage.pass.checked(0, 1);
        await remote.settle();
        await remote.place(rowStop(tokenOf('one')));
        await remote.press('O');
        await remote.settle();
        expect(remote.at, _refresh);
        world
          ..lists = {'one': _names(14)}
          ..tell();
        await remote.settle();
        expect(remote.at, _refresh);
      },
    );
  });

  group('its buttons keep the focus', () {
    testWidgets('"Install all" as it becomes Stop, is stopped, goes on and has '
        'no more to do', (tester) async {
      final names = _names(4);
      final world = RepositoryWorld({'one': names})..hold(names);
      final remote = await _open(tester, world);
      String label() => tester
          .widget<NfButton>(
            find.byWidgetPredicate((it) => it is NfButton && it.stopId == _all),
          )
          .label;
      await remote.place(_all);
      expect(label(), 'Install all (4)');
      expect(await remote.to('O'), _all);
      expect(label(), 'Stop');
      expect(await remote.to('O'), _all);
      expect(label(), 'Install all (2)');
      for (final id in ['a000', 'a001']) {
        world.release(id);
        await remote.settle();
        expect(remote.at, _all);
      }
      expect(await remote.to('O'), _all);
      expect(label(), 'Stop');
      for (final id in ['a002', 'a003']) {
        world.release(id);
        await remote.settle();
        expect(remote.at, _all);
      }
      expect(label(), 'All installed');
      // It says why it can't be pressed, so it is still a stop.
      expect(await remote.to('D'), _row('a000'));
      expect(await remote.to('U'), _all);
    });

    testWidgets('Refresh while it checks', (tester) async {
      final world = RepositoryWorld({'one': _names(3)});
      final remote = await _open(tester, world);
      await remote.place(_refresh);
      expect(await remote.to('O'), _refresh);
      final passes = world.stage.passes.length;
      expect(passes, greaterThan(0));
      expect(await remote.to('O'), _refresh);
      expect(world.stage.passes, hasLength(passes), reason: 'it runs already');
      world.stage.pass.end();
      await remote.settle();
      expect(remote.at, _refresh);
      expect(await remote.to('L'), _all);
    });

    testWidgets('a reason that comes and goes over the line, which stays where '
        'the person is', (tester) async {
      final world = RepositoryWorld({'one': _names(3)});
      final remote = await _open(tester, world);
      await remote.place(_remove);
      world
        ..faults = {
          'one': faultOf(CatalogFaultCode.needsPerson, host: 'one.test'),
        }
        ..tell();
      await remote.settle();
      expect(remote.at, _remove);
      expect(await remote.to('U'), _way);
      world
        ..faults = {}
        ..tell();
      await remote.settle();
      expect(remote.at, isIn([_all, _refresh, _remove]));
    });
  });

  testWidgets('"Read more" opens all of it as one stop that the arrows go '
      'through to its last line', (tester) async {
    final remote = await _open(tester, _whole());
    await remote.place(_more);
    expect(await remote.to('O'), '$_group.description');
    ScrollPosition scroll() => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(HubTvText),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    expect(scroll().pixels, 0);
    expect(scroll().maxScrollExtent, greaterThan(0));
    var presses = 0;
    while (scroll().pixels < scroll().maxScrollExtent) {
      final before = scroll().pixels;
      expect(await remote.to('D'), '$_group.description');
      expect(scroll().pixels, greaterThan(before));
      expect(++presses, lessThan(200));
    }
    // It ends there, and the way back up is as long.
    expect(await remote.to('D'), '$_group.description');
    await remote.hold('U', repeats: presses);
    await remote.settle();
    expect(scroll().pixels, 0);
    expect(await remote.to('B'), _more);
    expect(find.byType(RepositoryPage), findsOneWidget);
  });

  for (final locale in const [Locale('en'), Locale('hi'), Locale('kn')]) {
    testWidgets('$locale: each stop comes whole into sight, '
        'and no arrow is lost', (tester) async {
      final remote = await _open(tester, _whole(), locale: locale);
      final found = <String>{remote.at};
      // Up to the first of the head, along each line, and down to the rows.
      Future<void> along() async {
        for (var i = 0; i < 6; i++) {
          found.add(await remote.to('R'));
        }
      }

      for (var i = 0; i < 6; i++) {
        found.add(await remote.to('U'));
      }
      expect(remote.at, _more);
      for (var i = 0; i < 6 && remote.at != _row('a000'); i++) {
        await along();
        found.add(await remote.to('D'));
      }
      expect(
        found,
        containsAll([_more, _way, _all, _search, _chip, _row('a000')]),
      );
      // Where the line has no room, Refresh and Remove are in one menu.
      expect(
        found,
        anyOf(containsAll([_refresh, _remove]), contains('$_group.options')),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('at rest nothing moves', (tester) async {
    final remote = await _open(tester, _whole());
    await remote.settle();
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
