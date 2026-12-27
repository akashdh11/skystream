// What a removal of a repository takes along (plan 6C, 6C-R15): what
// `planRemoval` says is held against the rows before and after the removal,
// never against the rule both are made by.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'catalog_race_rig.dart';

/// The installed extensions with the repository each has, and the collections
/// that are followed.
typedef _Rows = ({Map<ExtensionId, String?> from, Set<String> collections});

Future<_Rows> _rowsOf(RaceRig rig) async => (
  from: {
    for (final row in await rig.stores.plugins.installed(rig.system))
      row.id: row.repositoryUrl,
  },
  collections: {
    for (final row in await rig.stores.repositories.list(rig.system))
      if (row.kind == ExtensionRepository.collectionKind &&
          row.state == raceActive)
        row.url,
  },
);

/// Removes [host]'s repository, and answers what had been said of it before.
/// The rows must tell the same.
Future<CatalogRemoval> _removed(RaceRig rig, String host) async {
  final url = rig.at(host);
  final before = await _rowsOf(rig);
  final said = (await rig.catalog.planRemoval(url))!;
  expect(await _rowsOf(rig), _equalRows(before), reason: 'a plan writes');

  await rig.catalog.removeRepository(url, planned: said);

  expect((await rig.row(host))!.state, raceRemoved);
  final after = await _rowsOf(rig);
  final moved = {
    for (final MapEntry(key: id, value: from) in after.from.entries)
      if (from != null && from != before.from[id]) id: from,
  };
  expect(
    CatalogRemoval(
      goes: before.from.keys.where((id) => !after.from.containsKey(id)),
      moves: moved.keys,
      to: moved.values.toSet().singleOrNull,
      stays: [
        for (final MapEntry(key: id, value: from) in after.from.entries)
          if (from == null && before.from[id] != null) id,
      ],
      collections: before.collections.difference(after.collections),
    ),
    said,
    reason: 'what it did, by the rows, is what it had said',
  );
  return said;
}

Matcher _equalRows(_Rows rows) => isA<_Rows>()
    .having((other) => other.from, 'from', rows.from)
    .having((other) => other.collections, 'collections', rows.collections);

/// Installs `com.test.<name>` as if from the repository of [host], which it
/// [names] in its details or only seems to come from.
Future<ExtensionId> _install(
  SkyStreamRace rig,
  String name, {
  required String host,
  bool names = true,
  String? repositoryId,
}) async {
  final id = ExtensionIds.skyStream('com.test.$name');
  await rig.stores.plugins.setInstalled(
    id,
    version: '1',
    repositoryUrl: rig.at(host),
    detailsJson: jsonEncode({
      'packageName': id.id,
      'name': name,
      'version': 1,
      'repositoryId': repositoryId ?? 'Local',
      if (names) 'repositoryUrl': rig.at(host),
    }),
  );
  return id;
}

void main() {
  group('SkyStream, a repository', () {
    late SkyStreamRace rig;
    setUp(() => rig = SkyStreamRace());

    test('with nothing installed from it', () async {
      await rig.seed('a.test');
      await rig.seed('b.test', position: 1);
      await _install(rig, 'other', host: 'b.test');

      expect(await _removed(rig, 'a.test'), CatalogRemoval());
    });

    test('with three installed from it, and one from elsewhere', () async {
      await rig.seed('a.test');
      await rig.seed('b.test', position: 1);
      final three = [
        for (final name in ['one', 'two', 'three'])
          await _install(rig, name, host: 'a.test'),
      ];
      await rig.stores.plugins.setEnabled(three.first, false);
      final other = await _install(rig, 'other', host: 'b.test');

      expect(await _removed(rig, 'a.test'), CatalogRemoval(goes: three));
      expect((await _rowsOf(rig)).from, {other: rig.at('b.test')});
    });

    test(
      'with a mirror: they move to the first one in the person\'s order',
      () async {
        rig.mirrorOf['m.test'] = 'a.test';
        rig.mirrorOf['n.test'] = 'a.test';
        await rig.seed('a.test');
        await rig.seed('n.test', position: 2);
        await rig.seed('m.test', position: 1);
        final two = [
          for (final name in ['one', 'two'])
            await _install(rig, name, host: 'a.test'),
        ];

        expect(
          await _removed(rig, 'a.test'),
          CatalogRemoval(moves: two, to: rig.at('m.test')),
        );
      },
    );

    test('with a mirror that is where one of them is already', () async {
      rig.mirrorOf['m.test'] = 'a.test';
      await rig.seed('a.test');
      await rig.seed('m.test', position: 1);
      final one = await _install(rig, 'one', host: 'a.test');
      // It never said where it is from: by the id alone it is of both.
      await _install(
        rig,
        'two',
        host: 'm.test',
        names: false,
        repositoryId: 'repo.a.test',
      );

      expect(
        await _removed(rig, 'a.test'),
        CatalogRemoval(moves: [one], to: rig.at('m.test')),
      );
    });

    test('with a mirror that was never read, which is none', () async {
      rig.mirrorOf['m.test'] = 'a.test';
      await rig.seed('a.test');
      await rig.seed('m.test', position: 1, version: null);
      final one = await _install(rig, 'one', host: 'a.test');

      expect(await _removed(rig, 'a.test'), CatalogRemoval(goes: [one]));
    });

    test(
      'that one only seemed to come from: it stays, without a source',
      () async {
        await rig.seed('a.test');
        final known = await _install(rig, 'known', host: 'a.test');
        final guessed = await _install(
          rig,
          'guessed',
          host: 'a.test',
          names: false,
        );

        expect(
          await _removed(rig, 'a.test'),
          CatalogRemoval(goes: [known], stays: [guessed]),
        );
      },
    );

    test(
      'the last one of a collection, and of the one that lists that',
      () async {
        await rig.seed('a.test');
        await rig.seed('b.test', position: 1);
        await rig.seedCollection('all.test', ['a.test', 'b.test']);
        await rig.seedCollection('over.test', ['all.test']);
        final one = await _install(rig, 'one', host: 'b.test');

        expect(await _removed(rig, 'a.test'), CatalogRemoval());
        expect(
          await _removed(rig, 'b.test'),
          CatalogRemoval(
            goes: [one],
            collections: [rig.at('all.test'), rig.at('over.test')],
          ),
        );
      },
    );

    test('a collection itself takes nothing along', () async {
      await rig.seed('a.test');
      await rig.seedCollection('all.test', ['a.test']);
      await _install(rig, 'one', host: 'a.test');

      final said = await rig.catalog.planRemoval(rig.at('all.test'));
      expect(said, CatalogRemoval());
      await rig.catalog.removeRepository(rig.at('all.test'), planned: said);
      expect((await _rowsOf(rig)).from, hasLength(1));
      expect(await rig.active(), ['a.test']);
    });

    test('that is already gone has no plan', () async {
      await rig.seed('a.test');
      await rig.remove('a.test');

      expect(await rig.catalog.planRemoval(rig.at('a.test')), isNull);
      expect(await rig.catalog.planRemoval(rig.at('b.test')), isNull);
    });
  });

  for (final MapEntry(key: name, value: started) in raceRigs.entries) {
    test('$name says what goes without waiting for the lock', () async {
      final rig = started();
      await rig.seed('a.test');
      final hold = await rig.holdLock();
      addTearDown(hold.release);

      expect(
        await rig.catalog.planRemoval(rig.at('a.test')).timeout(raceLimit),
        isNotNull,
      );
    });
  }

  for (final MapEntry(key: name, value: started) in installRigs.entries) {
    group('$name, when the rows change while the person reads', () {
      late InstallRaceRig rig;
      setUp(() async {
        rig = started();
        await rig.seed('a.test');
        await rig.seed('b.test', position: 1);
      });

      test('it does nothing, and says what it would do now', () async {
        final said = (await rig.catalog.planRemoval(rig.at('a.test')))!;
        expect(said.goes, isEmpty);
        await rig.seedInstalled('a.test');
        final before = await rig.everything();

        final removal = rig.catalog.removeRepository(
          rig.at('a.test'),
          planned: said,
        );

        final now = CatalogRemoval(goes: [rig.one('a.test')]);
        await expectLater(
          removal,
          throwsA(
            isA<CatalogRemovalChanged>().having((it) => it.now, 'now', now),
          ),
        );
        expect(await rig.everything(), before);
        // The person reads that, and agrees.
        expect(await _removed(rig, 'a.test'), now);
        expect(await rig.installed('a.test'), isNull);
      });

      test('an update and a switch change nothing of it', () async {
        await rig.seedInstalled('a.test');
        final said = (await rig.catalog.planRemoval(rig.at('a.test')))!;
        await rig.seedInstalled('a.test', version: 2);
        await rig.stores.plugins.setEnabled(rig.one('a.test'), false);

        await rig.catalog.removeRepository(rig.at('a.test'), planned: said);

        expect(await rig.installed('a.test'), isNull);
      });

      test('one that is gone by then is gone', () async {
        final said = await rig.catalog.planRemoval(rig.at('a.test'));
        await rig.remove('a.test');

        await rig.catalog.removeRepository(rig.at('a.test'), planned: said);

        expect(await rig.active(), ['b.test']);
      });
    });

    test('$name: what is installed from it goes, and what was once does not '
        'count', () async {
      final rig = started();
      await rig.seed('a.test');
      await rig.seed('b.test', position: 1);
      await rig.seedInstalled('a.test');
      await rig.seedInstalled('b.test');
      await rig.uninstall('b.test');

      expect(
        await _removed(rig, 'a.test'),
        CatalogRemoval(goes: [rig.one('a.test')]),
      );
      expect(await _removed(rig, 'b.test'), CatalogRemoval());
    });
  }

  test("Nuvio: the scrapers that are on go, and Stremio's add-on takes "
      'nothing along', () async {
    final nuvio = NuvioRace();
    await nuvio.seed('a.test');
    await nuvio.seed('b.test', position: 1);
    expect(
      await nuvio.catalog.planRemoval(nuvio.at('a.test')),
      CatalogRemoval(goes: [nuvio.one('a.test')]),
    );
    await nuvio.catalog.setEnabled(nuvio.one('b.test'), false);
    final said = await nuvio.catalog.planRemoval(nuvio.at('b.test'));
    expect(said, CatalogRemoval());
    await nuvio.catalog.setEnabled(nuvio.one('b.test'), true);
    await expectLater(
      nuvio.catalog.removeRepository(nuvio.at('b.test'), planned: said),
      throwsA(isA<CatalogRemovalChanged>()),
    );
    expect(await nuvio.active(), hasLength(2));

    final stremio = StremioRace();
    await stremio.seed('a.test');
    expect(await _removed(stremio, 'a.test'), CatalogRemoval());
  });

  test('a removal is written of by its numbers alone', () {
    final removal = CatalogRemoval(
      moves: [ExtensionIds.skyStream('com.test.secretive')],
      to: 'https://a.test/key-1234/repo.json',
      collections: const ['https://b.test/key-5678/all.json'],
    );
    for (final text in ['$removal', '${CatalogRemovalChanged(removal)}']) {
      expect(text, isNot(contains('key-')));
      expect(text, isNot(contains('secretive')));
      expect(text, contains('1 move'));
    }
  });

  for (final MapEntry(key: name, value: started) in installRigs.entries) {
    test('$name: one that was off, removed and installed again is on; one '
        'that was off and updated stays off', () async {
      final rig = started();
      await rig.seed('a.test', version: 2);
      rig.serve('a.test', version: 2);
      rig.holdFile('a.test', 2, count: 0);
      await rig.seedInstalled('a.test');
      await rig.catalog.setEnabled(rig.one('a.test'), false);

      await rig.install('a.test');
      final updated = (await rig.plugin('a.test'))!;
      expect((updated.installedVersion, updated.enabled), ('2', false));

      await rig.uninstall('a.test');
      await rig.install('a.test');
      final again = (await rig.plugin('a.test'))!;
      expect((again.installedVersion, again.enabled), ('2', true));

      // And one that went with its repository.
      await rig.catalog.setEnabled(rig.one('a.test'), false);
      await rig.remove('a.test');
      await rig.add('a.test');
      await rig.install('a.test');
      expect((await rig.plugin('a.test'))!.enabled, isTrue);
    });
  }
}
