// Stremio's page under a TV's remote (plan 6G-4): each arrow from each stop, the
// way from one tab to the other, a list of 2,000 held through from end to end, the
// page opened at Discover, also while that loads, and where the focus is while
// something works, goes or comes.
import 'dart:async' show Completer, unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart'
    show TextDirection, debugOnRebuildDirtyWidget;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show SafeStartDecision, SettingsPage;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' as keys show press;
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart'
    show StremioTab;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/stremio_lines.dart';
import 'package:skystream/features/extensions/presentation/stremio_row.dart';

import '../../../support/app_golden.dart';
import '../domain/support/hub_shelf.dart' show faultOf;
import '../support/hub_fakes.dart';
import '../support/hub_keys.dart';
import '../support/hub_remote.dart';
import '../support/stremio_stage.dart';

const _section = 'settings-list.stremio';
const _search = '$stremioGroup.search';
const _check = '$stremioGroup.check';
const _add = '$stremioGroup.add';
const _retry = '$stremioGroup.${StremioLine.retry}';
const _mine = '$stremioTabs.addons';
const _discover = '$stremioTabs.discover';

/// Two hours ago, and a bit: a test's clock may start before this is read.
final DateTime _today = DateTime.now().subtract(
  const Duration(hours: 2, minutes: 5),
);

final _nimbus = StagedAddon('Nimbus', checkedAt: _today);
final _orbit = StagedAddon('Orbit', on: false, checkedAt: _today);
final _quill = StagedAddon(
  'Quill',
  checkedAt: _today,
  fault: faultOf(CatalogFaultCode.timeout, host: 'quill.test'),
);
const _reef = StagedAddon('Reef', description: 'Films of the sea.');
const _slate = StagedAddon('Slate', needsSetup: true);

/// The app's own two, which start Discover while they are missing.
const _cinemeta = StagedAddon.cinemeta();
const _subtitles = StagedAddon.openSubtitles();

/// The frames of [HubRemote.settle], also while the focus is on no stop.
Future<void> _pumpOn(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<HubRemote> _open(
  WidgetTester tester,
  StremioStage stage, {
  TextDirection direction = TextDirection.ltr,
  SafeStartDecision decision = SafeStartDecision.normal,
  bool low = false,
}) => HubRemote.open(
  tester,
  stage.hub,
  location: '/settings/stremio',
  textDirection: direction,
  decision: decision,
  low: low,
  more: stage.more,
);

/// Each arrow on each of [rows], which stand under the tab [over].
Future<void> _expectRows(
  HubRemote remote,
  List<HubTvRow> rows, {
  required String over,
  TextDirection direction = TextDirection.ltr,
}) async {
  // The tab opens as the focus rests on it.
  await remote.place(over);
  final on = _table(rows), band = [over];
  // A person's add-on has its switch where the others have their button.
  String end(String stop) => stop.startsWith('$stremioGroup.addon-')
      ? stop.replaceFirst('.control', '.toggle')
      : stop;
  await expectTable(
    remote,
    on,
    {
      for (final MapEntry(key: stop, value: ways) in tableOf(
        on,
        band: band,
        rows: rows,
      ).entries)
        if (stop != over)
          end(stop): (
            up: end(ways.up),
            down: end(ways.down),
            start: ways.start,
            end: end(ways.end),
          ),
    },
    band: band,
    direction: direction,
  );
}

HubTvRow _row(String stop, {bool control = true}) =>
    (key: stop.substring(stremioGroup.length), control: control);

HubOnTv _table(List<HubTvRow> rows) => HubOnTv(
  hub: HubSystem.stremio,
  stage: (_) => throw UnimplementedError(),
  act: (_, _, _) => throw UnimplementedError(),
  rows: rows,
  installed: const [],
);

void main() {
  setUpAll(loadAppTestFonts);

  tearDown(() => debugOnRebuildDirtyWidget = null);

  group('each arrow goes one step from each stop:', () {
    for (final direction in TextDirection.values) {
      testWidgets('with add-ons and a directory, ${direction.name}', (
        tester,
      ) async {
        final stage = StremioStage(addons: [_nimbus, _orbit, _quill])
          ..lists([_reef, _slate]);
        final remote = await _open(tester, stage, direction: direction);
        await _expectRows(
          remote,
          [
            for (final one in [_nimbus, _orbit, _quill]) _row(one.stop),
          ],
          over: _mine,
          direction: direction,
        );
        await _expectRows(
          remote,
          [
            for (final one in [_cinemeta, _subtitles, _reef, _slate])
              _row(one.entryStop),
          ],
          over: _discover,
          direction: direction,
        );
        await remote.place(_mine);
        await expectTable(
          remote,
          _table(const []),
          {
            _search: (up: _search, down: _mine, start: _section, end: _check),
            _check: (up: _check, down: _mine, start: _search, end: _add),
            _add: (up: _add, down: _mine, start: _check, end: _add),
          },
          band: const [],
          direction: direction,
        );
      });

      testWidgets('from the buttons over the tabs into either, and out again, '
          '${direction.name}', (tester) async {
        final stage = StremioStage(addons: [_nimbus, _orbit])
          ..lists([_reef, _slate]);
        final remote = await _open(tester, stage, direction: direction);
        final (start, end) = direction == TextDirection.ltr
            ? ('L', 'R')
            : ('R', 'L');
        await remote.place(_check);
        for (final (key, to, tab) in [
          ('D', _mine, StremioTab.addons),
          ('D', _nimbus.stop, StremioTab.addons),
          ('U', _mine, StremioTab.addons),
          // The button that was left.
          ('U', _check, StremioTab.addons),
          ('D', _mine, StremioTab.addons),
          (end, _discover, StremioTab.discover),
          (end, _discover, StremioTab.discover),
          ('O', _cinemeta.entryStop, StremioTab.discover),
          ('U', _discover, StremioTab.discover),
          ('U', _check, StremioTab.discover),
          // Into the tab that is open.
          ('D', _discover, StremioTab.discover),
          (start, _mine, StremioTab.addons),
          (start, _section, StremioTab.addons),
        ]) {
          expect(await remote.to(key), to, reason: '$key to $to');
          expect(stremioStateOf(tester).tab, tab, reason: '$key to $to');
        }
      });
    }

    testWidgets(
      'a tab that is only passed doesn’t open, and ↓ from one that is '
      'about to goes into that one',
      (tester) async {
        final stage = StremioStage(addons: [_nimbus])..lists([_reef]);
        final remote = await _open(tester, stage);
        await remote.place(_mine);
        await keys.press(tester, 'R');
        await remote.frame();
        expect(
          (remote.at, stremioStateOf(tester).tab),
          (_discover, StremioTab.addons),
        );
        await keys.press(tester, 'D');
        await remote.settle();
        expect(
          (remote.at, stremioStateOf(tester).tab),
          (_cinemeta.entryStop, StremioTab.discover),
        );
      },
    );

    testWidgets('where the directory did not load, with its Retry as the only '
        'row', (tester) async {
      final stage = StremioStage(
        addons: [_nimbus, _cinemeta, _subtitles],
        directory: StremioDirectoryFailed(
          faultOf(CatalogFaultCode.timeout, host: 'directory.test'),
        ),
      );
      final remote = await _open(tester, stage);
      await _expectRows(remote, [
        _row(_retry, control: false),
      ], over: _discover);
      // The rows that come take it.
      stage.lists([_reef]);
      await remote.place(_retry);
      expect(await remote.to('O'), _reef.entryStop);
      expect(stage.asks.last.refresh, isTrue);
    });
  });

  testWidgets('Retry that takes its time gives the focus to the first that '
      'comes, or to itself', (tester) async {
    final stage = StremioStage(
      addons: [_nimbus, _cinemeta, _subtitles],
      directory: const StremioDirectoryOffline(),
    );
    final remote = await _open(tester, stage);
    await remote.place(_discover);
    await remote.place(_retry);
    stage.directory = null; // The next question waits.
    await remote.press('O');
    await remote.settle();
    expect(remote.at, _discover);
    stage.asks.last.answer(const StremioDirectoryOffline());
    await remote.settle();
    expect(remote.at, _retry);
    await remote.press('O');
    await remote.settle();
    stage.asks.last.answer(directoryOf([_reef]));
    await remote.settle();
    expect(remote.at, _reef.entryStop);
  });

  // Then these two stand under Discover without the directory.
  testWidgets('Retry that fails again has the focus again, also over Cinemeta '
      'and OpenSubtitles', (tester) async {
    final stage = StremioStage(
      addons: [_nimbus],
      directory: const StremioDirectoryOffline(),
    );
    final remote = await _open(tester, stage);
    await remote.place(_discover);
    await remote.place(_retry);
    // At once.
    await remote.press('O');
    await remote.settle();
    expect(remote.at, _retry);
    // After a while.
    stage.directory = null;
    await remote.press('O');
    await remote.settle();
    // On the row over it, while it is away.
    expect(remote.at, _subtitles.entryStop);
    stage.asks.last.answer(const StremioDirectoryOffline());
    await remote.settle();
    expect(remote.at, _retry);
    // Somebody who has gone on stays where they are.
    await remote.press('O');
    await remote.settle();
    await remote.press('D');
    expect(remote.at, _subtitles.entryStop);
    stage.asks.last.answer(const StremioDirectoryOffline());
    await remote.settle();
    expect(remote.at, _subtitles.entryStop);
  });

  group('the way in:', () {
    testWidgets('→ comes to the first add-on, and Back to the section', (
      tester,
    ) async {
      final remote = await _open(tester, StremioStage(addons: [_nimbus]));
      await remote.place(_section);
      expect(await remote.to('R'), _nimbus.stop);
      expect(await remote.to('B'), _section);
    });

    testWidgets('without an add-on it comes to Add, and Discover is under it', (
      tester,
    ) async {
      final remote = await _open(tester, StremioStage()..lists([_reef]));
      await remote.place(_section);
      expect(await remote.to('R'), '$stremioGroup.${StremioLine.addFirst}');
      final discover = await remote.to('D');
      expect(discover, '$stremioGroup.${StremioLine.toDiscover}');
      expect(await remote.to('D'), discover);
      expect(await remote.to('O'), _cinemeta.entryStop);
      expect(await remote.to('U'), _discover);
    });

    testWidgets('a start without extensions offers the search and the rows', (
      tester,
    ) async {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef]);
      final remote = await _open(tester, stage, decision: hubSafeStart);
      await remote.place(_section);
      expect(await remote.to('R'), _nimbus.stop);
      expect(await remote.to('U'), _search);
      expect(await remote.to('R'), _search);
      await remote.place(_nimbus.stop);
      expect(await remote.to('D'), _nimbus.stop);
      expect(stage.asks, isEmpty);
    });

    testWidgets('nobody asks for the directory while the page is only drawn '
        'beside the list', (tester) async {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef]);
      final remote = await HubRemote.open(
        tester,
        stage.hub,
        location: '/settings',
        more: stage.more,
      );
      // It comes as the keys rest on its section.
      await remote.place(_section);
      await remote.press('U');
      await remote.press('D');
      await remote.settle();
      expect(remote.at, _section);
      expect(find.byType(StremioPage), findsOneWidget);
      expect(stage.asks, isEmpty);
      await remote.press('R');
      expect(stage.asks, hasLength(1));
      expect([
        for (final one in stremioStateOf(tester).rows.entries) one.item.name,
      ], contains('Reef'));
    });
  });

  group('2,000 in the directory:', () {
    final many = manyAddons(2000);

    testWidgets('↓ held at its own pace goes one row on with each repeat, from '
        'the first of them to the last, and ↑ back', (tester) async {
      final stage = StremioStage(addons: [_nimbus, _orbit])..lists(many);
      final remote = await _open(tester, stage);
      await remote.place(_discover);
      expect(await remote.to('D'), _cinemeta.entryStop);
      final all = [
        _cinemeta.entryStop,
        _subtitles.entryStop,
        for (final one in many) one.entryStop,
      ];
      var built = 0, most = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is StremioEntryView) built++;
      };
      final passed = <String>[];
      await remote.hold(
        'D',
        repeats: all.length - 2,
        wait: (time) async {
          await tester.pump(time);
          remote.look();
          passed.add(remote.at);
          final now = find.byType(StremioEntryView).evaluate().length;
          if (now > most) most = now;
        },
      );
      await remote.settle();
      expect(passed, all.skip(1));
      expect(built, lessThan(3 * all.length));
      expect(most, lessThan(24));
      expect(await remote.to('D'), all.last, reason: 'the last one stays');

      await remote.hold('U', repeats: all.length - 2, wait: tester.pump);
      await remote.settle();
      expect(remote.at, all.first);
      expect(await remote.to('U'), _discover);
    });

    for (final low in [false, true]) {
      testWidgets('a key that repeats faster than frames come loses no press'
          '${low ? ', on a TV with little memory' : ''}', (tester) async {
        final stage = StremioStage(addons: [_nimbus])..lists(many);
        final remote = await _open(tester, stage, low: low);
        await remote.place(_discover);
        await remote.place(many.first.entryStop);
        for (final (key, lands) in [('D', 40), ('D', 80), ('U', 40)]) {
          await remote.hold(key, repeats: 39, wait: (_) async {});
          await remote.settle();
          expect(remote.at, many[lands].entryStop);
        }
        expect(await remote.to('R'), '${many[40].entryStop}.control');
        await remote.hold('D', repeats: 39, wait: (_) async {});
        await remote.settle();
        expect(remote.at, '${many[80].entryStop}.control');
      });
    }

    testWidgets('← off a row far down goes to the sections, and → comes back '
        'to that row', (tester) async {
      final stage = StremioStage(addons: [_nimbus])..lists(many);
      final remote = await _open(tester, stage);
      await remote.place(_discover);
      await remote.place(many.first.entryStop);
      await remote.hold('D', repeats: 199, wait: (_) async {});
      await remote.settle();
      expect(remote.at, many[200].entryStop);
      expect(await remote.to('L'), _section);
      expect(await remote.to('R'), many[200].entryStop);
      // The list that comes again meanwhile has the row still.
      stage.hub.shelve(
        ShelfView(
          installed: const [],
          repositories: [_nimbus.shelved(0), _orbit.shelved(1)],
        ),
      );
      await remote.settle();
      expect(remote.at, many[200].entryStop);
    });

    testWidgets('a search looks through all of them, and Back leads out of it '
        'to the row it was on', (tester) async {
      final stage = StremioStage(addons: [_nimbus])..lists(many);
      final remote = await _open(tester, stage);
      await remote.place(_discover);
      await remote.place(_search);
      await remote.type(_search, '1743');
      expect(await remote.to('D'), _discover);
      expect(await remote.to('D'), many[1743].entryStop);
      expect(await remote.to('D'), many[1743].entryStop);
      expect(await remote.to('B'), many[1743].entryStop);
      expect(await remote.to('U'), many[1742].entryStop);
    });
  });

  group('opened at Discover', () {
    Future<HubRemote> goThere(
      WidgetTester tester,
      StremioStage stage, {
      String from = '/explore',
    }) async {
      final remote = await HubRemote.open(
        tester,
        stage.hub,
        location: from,
        more: stage.more,
      );
      remote.app.container
          .read(appNavigatorProvider)
          .openSettings(SettingsPage.stremioDiscover);
      await remote.settle();
      return remote;
    }

    testWidgets('the focus is on its tab, over the first that can be added', (
      tester,
    ) async {
      final stage = StremioStage(addons: manyAddons(30, prefix: 'Mine'))
        ..lists(manyAddons(60));
      final remote = await goThere(tester, stage);
      expect(remote.at, _discover);
      expect(stremioStateOf(tester).tab, StremioTab.discover);
      expect(await remote.to('D'), _cinemeta.entryStop);
    });

    testWidgets('while it loads the focus is on its tab, and ↓ leaves it there '
        'until there is something', (tester) async {
      final stage = StremioStage(
        addons: [
          _cinemeta,
          _subtitles,
          ...manyAddons(30, prefix: 'Mine'),
        ],
      );
      final remote = await goThere(tester, stage);
      expect(remote.at, _discover);
      expect(await remote.to('D'), _discover);
      final listed = manyAddons(60);
      stage.asks.single.answer(directoryOf(listed));
      await remote.settle();
      expect(remote.at, _discover);
      expect(await remote.to('D'), listed.first.entryStop);
    });

    testWidgets('whoever goes elsewhere while it loads stays there', (
      tester,
    ) async {
      final mine = manyAddons(30, prefix: 'Mine');
      final stage = StremioStage(addons: [_cinemeta, _subtitles, ...mine]);
      final remote = await goThere(tester, stage);
      expect(await remote.to('L'), _mine);
      expect(await remote.to('D'), _cinemeta.stop);
      stage.asks.single.answer(directoryOf(manyAddons(60)));
      await remote.settle();
      expect(remote.at, _cinemeta.stop);
    });

    testWidgets('where it fails, Retry is under the focus', (tester) async {
      final stage = StremioStage(
        addons: [
          _cinemeta,
          _subtitles,
          ...manyAddons(30, prefix: 'Mine'),
        ],
      );
      final remote = await goThere(tester, stage);
      stage.asks.single.answer(const StremioDirectoryOffline());
      await remote.settle();
      expect(remote.at, _discover);
      expect(await remote.to('D'), _retry);
    });

    testWidgets('a page that stands there already, searched and scrolled, goes '
        'there too', (tester) async {
      final stage = StremioStage(addons: manyAddons(30, prefix: 'Mine'))
        ..lists(manyAddons(60));
      final remote = await _open(tester, stage);
      await remote.place(_search);
      await remote.type(_search, 'mine 0003');
      remote.app.container
          .read(appNavigatorProvider)
          .openSettings(SettingsPage.stremioDiscover);
      await remote.settle();
      expect(stremioStateOf(tester).query, isEmpty);
      expect(remote.at, _discover);
      expect(await remote.to('D'), _cinemeta.entryStop);
    });

    testWidgets('on a start without extensions it is the page as it is', (
      tester,
    ) async {
      final stage = StremioStage(addons: [_nimbus]);
      final remote = await HubRemote.open(
        tester,
        stage.hub,
        location: '/explore',
        decision: hubSafeStart,
        more: stage.more,
      );
      remote.app.container
          .read(appNavigatorProvider)
          .openSettings(SettingsPage.stremioDiscover);
      await remote.settle();
      expect(remote.at, _nimbus.stop);
    });
  });

  group('work keeps the focus:', () {
    testWidgets(
      'an entry that is added says so where it stands, and its add-on '
      'stands in the other tab',
      (tester) async {
        final stage = StremioStage(addons: [_nimbus])..lists([_reef, _slate]);
        final hold = stage.hold = Completer<void>();
        final remote = await _open(tester, stage);
        await remote.place(_discover);
        await remote.place(_reef.entryStop);
        expect(await remote.to('R'), '${_reef.entryStop}.control');
        expect(await remote.to('O'), '${_reef.entryStop}.control');
        final at = tester.getRect(entryRow(_reef));
        hold.complete();
        await remote.settle();
        expect(remote.at, _reef.entryStop);
        expect(stremioRowsOf(tester).addons.last.name, 'Reef');
        // It didn't move under the person.
        expect(
          tester.getRect(entryRow(_reef)).top,
          moreOrLessEquals(at.top, epsilon: 8),
        );
        expect(await remote.to('U'), _subtitles.entryStop);
      },
    );

    testWidgets('a check keeps it on its button', (tester) async {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef]);
      final remote = await _open(tester, stage);
      await remote.place(_check);
      expect(await remote.to('O'), _check);
      expect(stage.asks.last.refresh, isTrue);
      stage.hub.pass.checked(0, 1);
      await remote.settle();
      stage.hub.pass.end();
      await remote.settle();
      expect(remote.at, _check);
    });

    testWidgets(
      'it is on the search while the add-ons are read, and goes on to '
      'the first',
      (tester) async {
        final stage = StremioStage(addons: null)..lists([_reef]);
        final remote = await _open(tester, stage);
        await remote.place(_section);
        final into = await remote.to('R');
        expect(into, _search);
        stage.put([_nimbus, _orbit]);
        await remote.settle();
        expect(remote.at, _nimbus.stop);
        expect(await remote.to('U'), _mine);
      },
    );

    testWidgets('who clicks on the page while the add-ons are read is left '
        'where they are', (tester) async {
      final stage = StremioStage(addons: null)..lists([_reef]);
      final remote = await _open(tester, stage);
      await remote.place(_section);
      expect(await remote.to('R'), _search);
      // Where nothing is: on the search it opens the system's own typing. The
      // field gives the focus up for it, as for any click beside it.
      await tester.tapAt(
        tester.getBottomRight(find.byType(StremioPage)) - const Offset(40, 40),
        kind: PointerDeviceKind.mouse,
      );
      await _pumpOn(tester);
      final left = focusedStopId();
      expect(left, isNot(_nimbus.stop));
      stage.put([_nimbus, _orbit]);
      await _pumpOn(tester);
      expect(addonRow(_nimbus), findsOneWidget);
      expect(focusedStopId(), left);
    });

    testWidgets('a switch that is pressed stays under the focus', (
      tester,
    ) async {
      final stage = StremioStage(addons: [_nimbus, _orbit])..lists([_reef]);
      final remote = await _open(tester, stage);
      await remote.place('${_nimbus.stop}.toggle');
      expect(await remote.to('O'), '${_nimbus.stop}.toggle');
      expect(stage.addons.first.on, isFalse);
      expect(await remote.to('O'), '${_nimbus.stop}.toggle');
      expect(stage.addons.first.on, isTrue);
    });

    testWidgets('one that is set up on a website has no button for it, as a TV '
        'has no browser', (tester) async {
      const fjord = StagedAddon('Fjord', isConfigurable: true);
      final stage = StremioStage(addons: [fjord, _orbit])..lists([_reef]);
      final remote = await _open(tester, stage);
      expect(addonControl(fjord), findsNothing);
      await remote.place(fjord.stop);
      expect(await remote.to('R'), '${fjord.stop}.toggle');
      expect(await remote.to('L'), fjord.stop);
    });
  });

  group('adding by an address', () {
    testWidgets('leads to the new row, wherever it stands', (tester) async {
      final stage = StremioStage(addons: manyAddons(40, prefix: 'Mine'))
        ..lists([_slate])
        ..known.add(_reef);
      final remote = await _open(tester, stage);
      await remote.place(_add);
      await remote.press('O');
      await remote.type('form.address', _reef.url);
      await remote.place('form.add');
      await remote.press('O');
      await remote.settle();
      expect(remote.at, _reef.stop);
      expect(await remote.to('D'), _reef.stop);
    });
  });

  testWidgets('nothing moves by itself, and nothing that is told moves the row '
      'with the focus', (tester) async {
    final stage = StremioStage(addons: [_nimbus, _orbit, _quill])
      ..lists(manyAddons(60));
    final remote = await _open(tester, stage);
    final looked = manyAddons(60)[20].entryStop;
    await remote.place(_discover);
    await remote.place(looked);
    await remote.settle();
    expect(tester.binding.transientCallbackCount, 0);
    final seen = remote.seen;
    void stays(String after) =>
        expect((remote.at, remote.seen), (looked, seen), reason: after);
    await tester.pump(const Duration(minutes: 2));
    await remote.settle();
    stays('two minutes');
    stage.put([_nimbus, _orbit.turned(on: true), _quill]);
    stage.hub.checks.emit();
    await remote.settle();
    stays('a switch, and a site');
    unawaited(stremioPageOf(tester).check(_nimbus.token));
    await remote.settle();
    stays('a check that runs');
    stage.hub.pass.end();
    await remote.settle();
    stays('a check that ended');
  });
}
