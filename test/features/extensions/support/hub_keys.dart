// The key table of a hub on a TV (plan 6C, §5; `research/6-boards-extensions.md`,
// §5), over the description of a system and not over SkyStream (plan 6C, R18):
// a hub that is another `HubSystem` runs it with a stage of its own.
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart' show SafeStartDecision;
import 'package:skystream/features/extensions/extensions.dart';

import 'hub_fakes.dart';
import 'hub_remote.dart';

/// A row of the hub that a [HubOnTv] stands for, from the top: its key, and
/// whether something can be pressed at its end.
typedef HubTvRow = ({String key, bool control});

/// How a hub can stand as a person comes to it with the remote.
enum HubScene {
  /// Rows of every kind, and nothing under way.
  rows,

  /// The same, while a check the person started runs.
  checking,

  /// The same, with no way out to any repository.
  offline,

  /// Something is installed, and the lists are being read.
  reading,

  /// A search that finds nothing.
  nothingFound,

  /// The same rows on a start without extensions.
  safeStart,

  /// Nothing is installed and there is no repository.
  firstRun,

  /// The same on a start without extensions: there is nothing to press.
  firstRunSafe,

  /// The shelf can't be read.
  failed,
}

/// A hub, and what a test needs to see it on a TV.
final class HubOnTv {
  const HubOnTv({
    required this.hub,
    required this.stage,
    required this.act,
    required this.rows,
    required this.installed,
  });

  final HubSystem hub;

  /// What the hub reads in a scene.
  final HubStage Function(HubScene scene) stage;

  /// Leads the page into a scene that comes of what happens on it.
  final Future<void> Function(HubRemote remote, HubStage stage, HubScene scene)
  act;

  /// The rows of [HubScene.rows], in their order.
  final List<HubTvRow> rows;

  /// Those of [HubScene.reading].
  final List<HubTvRow> installed;

  String get group => 'settings-${hub.system.name}';
  String get location => '/settings/${hub.system.name}';
  String get section => 'settings-list.${hub.system.name}';
  String get search => '$group.search';
  String get check => '$group.check';
  String get add => '$group.add';

  /// The row over the band that switches the whole system on and off (plan 6D,
  /// R13): what is there for one system and not for another. Null for a system
  /// that is always on.
  String? get switchRow => hub.switched == null ? null : '$group.switch';
  String rowOf(HubTvRow row) =>
      row.key.contains('.') ? '$group${row.key}' : '$group.${row.key}.open';
}

/// Where each arrow leads from a stop.
typedef HubWays = ({String up, String down, String start, String end});

/// What the four arrows do from each stop of a page whose band has [band] and
/// whose list has [rows], by the plan's table. Over the band stands the row that
/// switches the system, where it has one ([HubOnTv.switchRow]).
Map<String, HubWays> tableOf(
  HubOnTv on, {
  required List<String> band,
  required List<HubTvRow> rows,
}) {
  final first = rows.isEmpty ? null : on.rowOf(rows.first);
  final over = on.switchRow;
  String control(int i) =>
      '${on.rowOf(rows[i])}${rows[i].control ? '.control' : ''}';
  return {
    ?over: (up: over, down: band.first, start: on.section, end: over),
    for (final (i, stop) in band.indexed)
      stop: (
        up: over ?? stop,
        down: first ?? stop,
        start: i == 0 ? on.section : band[i - 1],
        end: i == band.length - 1 ? stop : band[i + 1],
      ),
    for (final (i, row) in rows.indexed) ...{
      on.rowOf(row): (
        up: i == 0 ? band.first : on.rowOf(rows[i - 1]),
        down: on.rowOf(rows[i == rows.length - 1 ? i : i + 1]),
        start: on.section,
        end: control(i),
      ),
      if (row.control)
        control(i): (
          up: i == 0 ? band.first : control(i - 1),
          down: i == rows.length - 1 ? control(i) : control(i + 1),
          start: on.rowOf(row),
          end: control(i),
        ),
    },
  };
}

/// Presses each arrow on each stop of [table], a page's whose band has [band].
Future<void> expectTable(
  HubRemote remote,
  HubOnTv on,
  Map<String, HubWays> table, {
  required List<String> band,
  TextDirection direction = TextDirection.ltr,
}) async {
  final (start, end) = direction == TextDirection.ltr ? ('L', 'R') : ('R', 'L');
  for (final MapEntry(key: stop, value: ways) in table.entries) {
    for (final (key, to) in [
      ('U', ways.up),
      ('D', ways.down),
      (start, ways.start),
      (end, ways.end),
    ]) {
      // ↑ from the first row goes to the stop of the band that was left, and so
      // does ↓ from what stands over the band.
      final isUpOrDown = key == 'U' || key == 'D';
      if (isUpOrDown && to != stop && band.contains(to)) await remote.place(to);
      await remote.place(stop);
      expect(await remote.to(key), to, reason: '$key from $stop');
    }
  }
}

/// The table's tests for [on], also with the system switched off where it has a
/// switch.
void testHubKeys(HubOnTv on) {
  Future<(HubRemote, HubStage)> open(
    WidgetTester tester,
    HubScene scene, {
    TextDirection direction = TextDirection.ltr,
    bool isOff = false,
  }) async {
    final stage = on.stage(scene);
    final remote = await HubRemote.open(
      tester,
      stage,
      location: on.location,
      textDirection: direction,
      decision: switch (scene) {
        HubScene.safeStart || HubScene.firstRunSafe => hubSafeStart,
        _ => SafeStartDecision.normal,
      },
      prefs: {
        if (on.hub.switched case final switched?) switched.key.name: !isOff,
      },
    );
    await on.act(remote, stage, scene);
    return (remote, stage);
  }

  final all = [on.search, on.check, on.add];
  final over = on.switchRow;

  group('${on.hub.system.name} on a TV:', () {
    for (final direction in TextDirection.values) {
      testWidgets(
        'each arrow goes one step from each stop, ${direction.name}',
        (tester) async {
          final (remote, _) = await open(
            tester,
            HubScene.rows,
            direction: direction,
          );
          await expectTable(
            remote,
            on,
            tableOf(on, band: all, rows: on.rows),
            band: all,
            direction: direction,
          );
        },
      );
    }

    for (final (scene, band, rows) in [
      (HubScene.checking, all, on.rows),
      (HubScene.offline, all, on.rows),
      (HubScene.reading, all, on.installed),
      // Nothing is loaded, so nothing can be asked: the rows have no control.
      (
        HubScene.safeStart,
        [on.search],
        [for (final row in on.rows) (key: row.key, control: false)],
      ),
    ]) {
      testWidgets('${scene.name}: → comes to the rows, and nothing is out of '
          'reach', (tester) async {
        final (remote, _) = await open(tester, scene);
        await remote.place(on.section);
        // Whoever started a check left its button, and comes back to that.
        final wasThere =
            scene == HubScene.checking || scene == HubScene.offline;
        expect(
          await remote.to('R'),
          wasThere ? on.check : on.rowOf(rows.first),
        );
        // Up to the band and along it, then down through every row.
        if (wasThere) await remote.place(band.first);
        if (!wasThere) expect(await remote.to('U'), band.first);
        for (final stop in band.skip(1)) {
          expect(await remote.to('R'), stop);
        }
        // What stands over the band is one step more, and comes back to it.
        expect(await remote.to('U'), over ?? band.last);
        if (over != null) expect(await remote.to('D'), band.last);
        for (final row in rows) {
          expect(await remote.to('D'), on.rowOf(row));
          expect(
            await remote.to('R'),
            row.control ? '${on.rowOf(row)}.control' : on.rowOf(row),
          );
          if (row.control) expect(await remote.to('L'), on.rowOf(row));
        }
        expect(await remote.to('D'), on.rowOf(rows.last));
        expect(await remote.to('L'), on.section);
        expect(await remote.to('R'), on.rowOf(rows.last));
        expect(await remote.to('B'), on.section);
      });
    }

    testWidgets('a search that finds nothing has its way back as the one stop '
        'under the band', (tester) async {
      final (remote, _) = await open(tester, HubScene.nothingFound);
      final clear = '${on.group}.clear';
      await remote.place(on.search);
      expect(await remote.to('D'), clear);
      expect(await remote.to('R'), clear);
      expect(await remote.to('D'), clear);
      expect(await remote.to('L'), on.section);
      expect(await remote.to('R'), clear);
      expect(await remote.to('U'), on.search);
      expect(await remote.to('D'), clear);
      expect(await remote.to('O'), on.search, reason: 'the button has gone');
      expect(await remote.to('D'), on.rowOf(on.rows.first));
    });

    for (final (scene, stop) in [
      (HubScene.firstRun, on.add),
      (HubScene.failed, '${on.group}.retry'),
    ]) {
      testWidgets('${scene.name}: its button is the one stop'
          '${over == null ? '' : ' under the switch'}', (tester) async {
        final (remote, _) = await open(tester, scene);
        await remote.place(on.section);
        expect(await remote.to('R'), stop);
        for (final key in ['D', 'R']) {
          expect(await remote.to(key), stop, reason: key);
        }
        expect(await remote.to('U'), over ?? stop);
        if (over != null) expect(await remote.to('D'), stop);
        expect(await remote.to('L'), on.section);
        expect(await remote.to('R'), stop);
        expect(await remote.to('B'), on.section);
      });
    }

    testWidgets('a first run without extensions has nothing to press'
        '${over == null ? ', and the focus stays on the section' : ' but '
                  'the switch'}', (tester) async {
      final (remote, _) = await open(tester, HubScene.firstRunSafe);
      await remote.place(on.section);
      expect(await remote.to('R'), over ?? on.section);
      if (over != null) {
        for (final key in ['U', 'D', 'R']) {
          expect(await remote.to(key), over, reason: key);
        }
        expect(await remote.to('L'), on.section);
      }
      expect(await remote.to('D'), isNot(on.section));
      expect(await remote.to('U'), on.section);
    });

    testWidgets('a page is left where it is come back to, in the band too', (
      tester,
    ) async {
      final (remote, _) = await open(tester, HubScene.rows);
      await remote.place(on.check);
      expect(await remote.to('D'), on.rowOf(on.rows.first));
      expect(await remote.to('U'), on.check);
      expect(await remote.to('L'), on.search);
      expect(await remote.to('L'), on.section);
      expect(await remote.to('R'), on.search);
      await remote.place(on.rowOf(on.rows.last));
      expect(await remote.to('B'), on.section);
      expect(await remote.to('R'), on.rowOf(on.rows.last));
    });

    for (final scene in HubScene.values) {
      testWidgets('${scene.name}: nothing moves by itself', (tester) async {
        final (remote, _) = await open(tester, scene);
        await remote.settle();
        expect(SchedulerBinding.instance.transientCallbackCount, 0);
      });
    }
  });
  if (over == null) return;

  // Nothing can be checked, installed or set up, and what does that is no stop.
  final band = [on.search, on.add];
  List<HubTvRow> dimmed(List<HubTvRow> rows) => [
    for (final row in rows) (key: row.key, control: false),
  ];

  group('${on.hub.system.name}, switched off, on a TV:', () {
    for (final direction in TextDirection.values) {
      testWidgets(
        'each arrow goes one step from each stop, ${direction.name}',
        (tester) async {
          final (remote, _) = await open(
            tester,
            HubScene.rows,
            direction: direction,
            isOff: true,
          );
          await expectTable(
            remote,
            on,
            tableOf(on, band: band, rows: dimmed(on.rows)),
            band: band,
            direction: direction,
          );
        },
      );
    }

    for (final (scene, band, rows) in [
      (HubScene.rows, band, on.rows),
      (HubScene.reading, band, on.installed),
      (HubScene.safeStart, [on.search], on.rows),
    ]) {
      testWidgets('${scene.name}: → comes to the switch, and ↓ from it to all '
          'that can be pressed', (tester) async {
        final (remote, _) = await open(tester, scene, isOff: true);
        await remote.place(on.section);
        expect(await remote.to('R'), over);
        expect(await remote.to('U'), over);
        expect(await remote.to('R'), over);
        for (final (i, stop) in band.indexed) {
          expect(await remote.to(i == 0 ? 'D' : 'R'), stop);
        }
        for (final row in rows) {
          expect(await remote.to('D'), on.rowOf(row));
          expect(await remote.to('R'), on.rowOf(row));
        }
        expect(await remote.to('D'), on.rowOf(rows.last));
        // The way back is to the row that was left, and not to the switch.
        expect(await remote.to('L'), on.section);
        expect(await remote.to('R'), on.rowOf(rows.last));
        expect(await remote.to('B'), on.section);
      });
    }

    for (final (scene, stop) in [
      (HubScene.firstRun, on.add),
      (HubScene.failed, '${on.group}.retry'),
      (HubScene.firstRunSafe, over),
    ]) {
      testWidgets('${scene.name}: → comes to the switch, and ↓ goes to what '
          'can be pressed', (tester) async {
        final (remote, _) = await open(tester, scene, isOff: true);
        await remote.place(on.section);
        expect(await remote.to('R'), over);
        expect(await remote.to('D'), stop);
        expect(await remote.to('U'), over);
        expect(await remote.to('L'), on.section);
        expect(await remote.to('R'), over);
      });
    }
  });
}
