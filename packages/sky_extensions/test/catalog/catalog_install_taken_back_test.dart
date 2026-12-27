// An install that the person took back while it was fetched (plan 6C-7): what
// then goes wrong with it is no failure, for nobody waits for it any more.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'catalog_race_rig.dart';

void main() {
  for (final MapEntry(key: name, value: started) in installRigs.entries) {
    group('$name, an install whose download fails', () {
      late InstallRaceRig rig;
      late RaceHold hold;
      setUp(() async {
        rig = started();
        await rig.seed('a.test', version: 2);
        await rig.seedInstalled('a.test');
        rig.serve('a.test', version: 2);
        hold = rig.holdFile('a.test', 2, fails: true);
      });

      for (final (what, takeBack) in [
        ('its repository was removed', () => rig.remove('a.test')),
        (
          'its repository was removed and added again',
          () async {
            await rig.remove('a.test');
            await rig.add('a.test');
          },
        ),
        ('it was uninstalled', () => rig.uninstall('a.test')),
      ]) {
        test('ends without a failure once $what', () async {
          final install = rig.install('a.test');
          await hold.reached;
          await takeBack();
          hold.release();
          await install;
          expect(await rig.installed('a.test'), isNull);
          expect(await rig.failuresOf('a.test'), isEmpty);
          expect(rig.staged, isEmpty);
        });
      }

      test('fails while it is still wanted', () async {
        final install = rig.install('a.test');
        await hold.reached;
        hold.release();
        await expectLater(install, throwsA(isA<CatalogError>()));
        expect(await rig.installed('a.test'), '1');
      });
    });

    test('$name: one whose repository went before its list was read is not '
        'missed there', () async {
      final rig = started();
      await rig.seed('a.test');
      final hold = rig.repositories.nextListing = RaceHold();
      addTearDown(hold.release);
      final install = rig.install('a.test');
      await hold.reached;
      await rig.remove('a.test');
      hold.release();
      await install;
      expect(await rig.installed('a.test'), isNull);
      expect(rig.asked, isEmpty);
    });
  }

  test('SkyStream: one that fails after the person took another copy ends as '
      'cancelled', () async {
    final rig = SkyStreamRace();
    for (final (index, host) in ['a.test', 'b.test'].indexed) {
      rig.packages[host] = 'com.test.both';
      await rig.seed(host, position: index);
    }
    final hold = rig.holdFile('a.test', 1, fails: true);
    rig.holdFile('b.test', 1, count: 0);
    final first = rig.install('a.test');
    await hold.reached;
    await rig.install('b.test');
    hold.release();
    await expectLater(first, throwsA(isA<ExtensionCancelled>()));
    expect((await rig.plugin('a.test'))!.repositoryUrl, rig.at('b.test'));
  });
}
