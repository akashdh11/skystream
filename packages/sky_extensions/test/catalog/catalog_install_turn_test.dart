// An install that waits for its turn in the app's queue (plan 6C-7): it counts
// as the person's wish from the press on, and what they take back before its
// turn is never fetched. And an install over one that can't be read.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'catalog_race_rig.dart';

void main() {
  for (final MapEntry(key: name, value: started) in installRigs.entries) {
    group('$name, an install that waits for its turn', () {
      late InstallRaceRig rig;
      late Completer<void> turn;
      setUp(() async {
        rig = started();
        turn = Completer();
        await rig.seed('a.test', version: 2);
        rig
          ..serve('a.test', version: 2)
          ..holdFile('a.test', 2, count: 0);
      });

      Future<void> asked([String host = 'a.test', CallScope? scope]) =>
          rig.catalog.install(
            rig.one(host),
            repositoryUrl: rig.at(host),
            scope: scope ?? CallScope(),
            turn: turn.future,
          );

      test(
        'fetches nothing before it, and then what is listed by then',
        () async {
          rig.holdFile('a.test', 3, count: 0);
          final install = asked();
          await rig.stores.repositories.recordCheck(
            rig.system,
            rig.at('a.test'),
            at: raceTime,
            listingJson: rig.listingOf('a.test', 3),
            updatedAt: raceTime,
          );
          expect(rig.asked, isEmpty);

          turn.complete();
          await install;

          expect(await rig.installed('a.test'), '3');
          expect(rig.sentTo(rig.fileAt('a.test', 3)), 1);
        },
      );

      test(
        'of an update: uninstalled meanwhile, it stays uninstalled',
        () async {
          await rig.seedInstalled('a.test');
          final install = asked();
          await rig.uninstall('a.test');

          turn.complete();
          await install;

          expect(await rig.installed('a.test'), isNull);
          expect(rig.asked, isEmpty);
        },
      );

      test('its repository removed meanwhile, there is no failure', () async {
        final install = asked();
        await rig.remove('a.test');

        turn.complete();
        await install;

        expect(await rig.installed('a.test'), isNull);
        expect(rig.asked, isEmpty);
      });

      test(
        'its repository removed and added again, it was taken back',
        () async {
          final install = asked();
          await rig.remove('a.test');
          await rig.add('a.test');
          rig.stores.http.sent.clear();

          turn.complete();
          await install;

          expect(await rig.installed('a.test'), isNull);
          expect(rig.asked, isEmpty);
        },
      );

      test('of an update: switched off meanwhile, it stays off', () async {
        await rig.seedInstalled('a.test');
        final install = asked();
        await rig.catalog.setEnabled(rig.one('a.test'), false);

        turn.complete();
        await install;

        final row = (await rig.plugin('a.test'))!;
        expect((row.installedVersion, row.enabled), ('2', false));
      });

      test('cancelled meanwhile, it ends as cancelled at its turn', () async {
        final scope = CallScope();
        final install = asked('a.test', scope);
        scope.cancel();
        turn.complete();

        await expectLater(install, throwsA(isA<ExtensionCancelled>()));
        expect(rig.asked, isEmpty);
      });
    });

    test('$name: an install of the version that is there fetches it again '
        'when what is stored of it is damaged, and only then', () async {
      final rig = started();
      await rig.seed('a.test');
      rig.holdFile('a.test', 1, count: 0);
      await rig.seedInstalled('a.test', files: true);
      Future<void> failing(CatalogFaultCode code) => rig.stores.failures.record(
        rig.one('a.test'),
        ExtensionFailureKinds.load,
        storedLoadFault(code, 'its details could not be read'),
      );

      await rig.install('a.test');
      await failing(CatalogFaultCode.loadFailed);
      await rig.install('a.test');
      expect(rig.asked, isEmpty, reason: 'the same file fails the same way');

      await failing(CatalogFaultCode.badDownload);
      await rig.install('a.test');

      expect(rig.sentTo(rig.fileAt('a.test', 1)), 1);
      expect(await rig.installed('a.test'), '1');
      expect(await rig.failuresOf('a.test'), isEmpty);
    });
  }

  test('SkyStream: what the person wished for later from another repository '
      'holds, though the first one waited longer', () async {
    final rig = SkyStreamRace();
    for (final (index, host) in ['a.test', 'b.test'].indexed) {
      rig.packages[host] = 'com.test.both';
      await rig.seed(host, position: index);
      rig.holdFile(host, 1, count: 0);
    }
    final turn = Completer<void>();
    final first = rig.catalog.install(
      rig.one('a.test'),
      repositoryUrl: rig.at('a.test'),
      scope: CallScope(),
      turn: turn.future,
    );
    await rig.install('b.test');
    rig.stores.http.sent.clear();

    turn.complete();

    await expectLater(first, throwsA(isA<ExtensionCancelled>()));
    expect((await rig.plugin('a.test'))!.repositoryUrl, rig.at('b.test'));
    expect(rig.codeOf('a.test'), 'b.test');
    expect(rig.asked, isEmpty);
  });
}
