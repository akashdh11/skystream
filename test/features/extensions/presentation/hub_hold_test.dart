// The remote's arrows held through a hub's rows (plan 6C-11): 1,200 of them,
// none left out, and none built that isn't on the way.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show SizedBox, debugOnRebuildDirtyWidget;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/hub_row.dart';

import '../../../../integration_test/perf/support/hub_steps.dart';
import '../../../support/app_golden.dart';
import '../domain/support/hub_shelf.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart' show hubGroup, installedGroup, rowStop;
import '../support/hub_remote.dart';

const int _many = 1200;

String _id(int i) => 'a${'$i'.padLeft(4, '0')}';

/// One repository of 1,200.
HubStage _stage() => HubStage(
  shelf: shelfOf(
    repositories: [
      repositoryOf(
        'one',
        items: [for (var i = 0; i < _many; i++) itemOf(_id(i))],
      ),
    ],
  ),
);

String _row(int i) => rowStop(listedKey('one', _id(i)));

Future<HubRemote> _results(WidgetTester tester, {bool low = false}) async {
  final hub = await HubRemote.open(tester, _stage(), low: low);
  await hub.press('R');
  await hub.type('$hubGroup.search', 'a');
  return hub;
}

void main() {
  setUpAll(loadAppTestFonts);

  tearDown(() => debugOnRebuildDirtyWidget = null);

  testWidgets('↓ held at its own pace goes one row on with each repeat, from '
      'the first of 1,200 to the last, and ↑ back', (tester) async {
    final hub = await _results(tester);
    while (hub.at != _row(0)) {
      final before = hub.at;
      await hub.press('D');
      expect(hub.at, isNot(before));
    }
    var built = 0, most = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is HubRowView) built++;
    };
    final passed = <String>[];
    await hub.hold(
      'D',
      repeats: _many - 2,
      wait: (time) async {
        await tester.pump(time);
        hub.look();
        passed.add(hub.at);
        most = [
          most,
          find.byType(HubRowView).evaluate().length,
        ].reduce((a, b) => a > b ? a : b);
      },
    );
    await hub.settle();
    expect(passed, [for (var i = 1; i < _many; i++) _row(i)]);
    expect(built, lessThan(3 * _many));
    // The view's, and a few on each side of it.
    expect(most, lessThan(24));
    expect(await hub.to('D'), _row(_many - 1), reason: 'the last one stays');

    await hub.hold('U', repeats: _many - 2, wait: tester.pump);
    await hub.settle();
    expect(hub.at, _row(0));
    expect(find.byType(ExtensionHubPage), findsOneWidget);
  });

  for (final low in [false, true]) {
    testWidgets('a key that repeats faster than frames come loses no press'
        '${low ? ', on a TV with little memory' : ''}', (tester) async {
      final hub = await _results(tester, low: low);
      while (hub.at != _row(0)) {
        await hub.press('D');
      }
      // Forty presses before the next frame, twice, and one that follows alone.
      for (final (key, lands) in [('D', 40), ('D', 80), ('U', 40)]) {
        await hub.hold(key, repeats: 39, wait: (_) async {});
        await hub.settle();
        expect(hub.at, _row(lands));
      }
      expect(await hub.to('D'), _row(41));
      // Up and down again within a frame is where it was.
      await hub.hold('U', repeats: 24, wait: (_) async {});
      await hub.hold('D', repeats: 24, wait: (_) async {});
      await hub.settle();
      expect(hub.at, _row(41));
    });
  }

  testWidgets(
    'the controls keep their column through rows that are not built',
    (tester) async {
      final hub = await _results(tester);
      while (hub.at != _row(0)) {
        await hub.press('D');
      }
      expect(await hub.to('R'), '${_row(0)}.control');
      await hub.hold('D', repeats: 39, wait: (_) async {});
      await hub.settle();
      expect(hub.at, '${_row(40)}.control');
      expect(await hub.to('U'), '${_row(39)}.control');
      expect(await hub.to('L'), _row(39));
    },
  );

  testWidgets('so do the switches of all that is installed, whatever stands '
      'before them', (tester) async {
    const count = 60;
    final stage = HubStage(
      shelf: shelfOf(
        installed: [
          for (var i = 0; i < count; i++) installedOf(_id(i), from: 'one'),
        ],
        repositories: [
          repositoryOf('one', items: [itemOf(_id(0))]),
        ],
      ),
    );
    // Every third has settings, and so a gear before its switch.
    stage.settings.know(
      has: {for (var i = 0; i < count; i += 3) _id(i)},
      none: {
        for (var i = 0; i < count; i++)
          if (i % 3 != 0) _id(i),
      },
    );
    String stop(int i) =>
        rowStop(extensionToken(_id(i)), group: installedGroup);
    final hub = await HubRemote.open(
      tester,
      stage,
      location: '/settings/skystream/installed',
    );
    await hub.press('R');
    await hub.place('${stop(0)}.toggle');
    for (final (key, steps, lands) in [
      ('D', 40, 40),
      ('U', 30, 10),
      ('D', 39, 49),
    ]) {
      await hub.hold(key, repeats: steps - 1, wait: (_) async {});
      await hub.settle();
      expect(hub.at, '${stop(lands)}.toggle');
    }
    // Along a row that is still on its way: the gear, then the switch.
    await hub.press('L');
    expect(hub.at, stop(49));
    await hub.hold('U', repeats: 39, wait: (_) async {});
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await hub.settle();
    expect(hub.at, '${stop(9)}.control');
    await hub.press('L');
    await hub.hold('D', repeats: 38, wait: (_) async {});
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await hub.settle();
    expect(hub.at, '${stop(48)}.toggle');
  });

  // A weak TV may hang for a moment while the arrow is held, and the next key
  // comes before the frame that draws the row the arrows went to. The row that
  // was left still has the focus then: the key isn't for that one.
  for (final (name, key, onControl, landsOnControl) in [
    ('OK on a control', LogicalKeyboardKey.select, true, true),
    ('OK on a row', LogicalKeyboardKey.select, false, false),
    ('Menu', LogicalKeyboardKey.contextMenu, false, false),
    ('→', LogicalKeyboardKey.arrowRight, false, true),
    ('←', LogicalKeyboardKey.arrowLeft, true, false),
    ('the volume', LogicalKeyboardKey.audioVolumeUp, false, false),
  ]) {
    testWidgets('$name before the frame that draws the row is for no row that '
        'was gone past', (tester) async {
      for (final (from, steps) in [(30, 5), (0, 40)]) {
        final stage = _stage();
        final hub = await HubRemote.open(tester, stage);
        await hub.press('R');
        await hub.type('$hubGroup.search', 'a');
        while (hub.at != _row(0)) {
          await hub.press('D');
        }
        if (onControl) await hub.press('R');
        if (from > 0) {
          await hub.hold('D', repeats: from - 1, wait: (_) async {});
          await hub.settle();
        }
        expect(hub.at, '${_row(from)}${onControl ? '.control' : ''}');

        await hub.hold('D', repeats: steps - 1, wait: (_) async {});
        await tester.sendKeyEvent(key, platform: 'android');
        await hub.settle();
        final to = _id(from + steps);
        List<String> acted() => [
          for (final one in stage.catalog.installs) one.plugin.id,
          ?ProviderScope.containerOf(
            tester.element(find.byType(ExtensionHubPage)),
          ).read(hubControllerProvider(HubSystem.skystream)).detail?.item.id.id,
        ];
        // Five rows on, a list may have built the row in time: then it is for it.
        if (steps > 5 || acted().isNotEmpty) {
          expect(acted(), steps > 5 ? isEmpty : [to]);
        }
        if (acted().isEmpty) {
          final column = landsOnControl ? '.control' : '';
          expect(hub.at, '${_row(from + steps)}$column');
          // Once it is there, OK is for it.
          await hub.press('O');
          expect(acted(), [to]);
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('← off a row on its way goes to the list of the sections, and → '
      'comes back to that row', (tester) async {
    final hub = await _results(tester);
    while (hub.at != _row(0)) {
      await hub.press('D');
    }
    await hub.hold('D', repeats: 39, wait: (_) async {});
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await hub.settle();
    expect(hub.at, 'settings-list.skystream');
    expect(await hub.to('R'), _row(40));
  });

  testWidgets('the hold of the suite on a device ends where it says', (
    tester,
  ) async {
    final hub = await HubRemote.open(
      tester,
      HubStage(shelf: hubShelf(isRead: true)),
    );
    // Its ten single presses go from the hub's first row over the repositories.
    expect(await hub.to('R'), hubFirstStop);
    for (var i = 0; i < 10; i++) {
      final before = hub.at;
      expect(await hub.to('D'), isNot(before), reason: 'press ${i + 1} of 10');
    }
    await hub.place('$hubGroup.search');
    await hub.type('$hubGroup.search', hubQuery);
    expect(await hub.to('D'), hubInstalledStop(0));
    await hub.hold('D', repeats: hubRepeats, wait: tester.pump);
    await hub.settle();
    expect(hub.at, hubHoldEnd);
  });
}
