// A person's test of one scraper, where a scraper stands, and the `load` row
// that goes when one works (plan 6G, 6G-R2 to R4), on real worker isolates as
// the runtime's tests (see nuvio_rig.dart). Every scraper is made up.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart'
    show ExtensionFailureKinds, NuvioSettingsStore;
import 'package:sky_extensions/sky_extensions.dart';

import 'nuvio_rig.dart';

/// Tells `seen.test` what it was asked for, then answers no link.
const _tellsItsTitle = '''
module.exports = {
  getStreams: async function (tmdbId, mediaType, season, episode) {
    await fetch('https://seen.test/' +
        [tmdbId, mediaType, season, episode].join('_'));
    return [];
  }
};
''';

/// Four links under three addresses, the best of them 2160 pixels high.
const _fourLinks = '''
module.exports = {
  getStreams: function () {
    return [
      { url: 'https://cdn.test/a', name: 'a', quality: '720p' },
      { url: 'https://cdn.test/b', name: 'b', quality: '2160p' },
      { url: 'https://cdn.test/c', name: 'c' },
      { url: 'https://cdn.test/a', name: 'a again', quality: '720p' }
    ];
  }
};
''';

/// Works for every title but `2` and a test's, which it has no memory for.
const _tooLargeForTwo = r'''
module.exports = { getStreams: async function (tmdbId) {
  await Promise.resolve();
  if (tmdbId === '603' || tmdbId === '2') {
    var keep = [];
    for (var i = 0; i < 2000000; i++) keep.push('x'.repeat(1000) + i);
  }
  return [{ url: 'https://cdn.test/' + tmdbId, name: 'n' }];
} };
''';

/// Spins where no deadline reaches it, for longer than the rig waits.
const _spins = '''
module.exports = {
  getStreams: function () {
    sendMessage('test_spin', JSON.stringify({ ms: 4000 }));
    return [];
  }
};
''';

Matcher _links(int count, {int? best}) => isA<NuvioTestLinks>()
    .having((result) => result.count, 'count', count)
    .having((result) => result.bestHeight, 'bestHeight', best);

Matcher _off({ExtensionId? beside}) =>
    isA<NuvioTestOff>().having((result) => result.beside?.id, 'beside', beside);

Matcher _failed(Matcher failure) => isA<NuvioTestFailed>().having(
  (result) => result.failure,
  'failure',
  failure,
);

extension on NuvioRig {
  Future<NuvioTestResult> tried(ExtensionId id, {CallScope? scope}) =>
      runtime.test(id, scope: scope ?? CallScope());

  /// What the titles of [_tellsItsTitle] were.
  List<String> get titles => [
    for (final sent in http.to('seen.test')) sent.request.url.pathSegments.last,
  ];

  /// The failure rows, once every write asked for has landed.
  Future<List<ExtensionId>> rows() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return [for (final row in await failures.list()) row.id];
  }
}

void main() {
  group('a test', () {
    test('counts the links and says the best height, past the cache, and '
        'keeps nothing', () async {
      final rig = nuvioRig();
      final [four, none] = rig.register([
        rig.scraper('four', _fourLinks),
        rig.scraper('none', noStreams),
      ]);
      var registered = 0;
      final heard = rig.runtime.registryChanged.listen((_) => registered++);
      addTearDown(heard.cancel);

      expect(await rig.tried(four), _links(3, best: 2160));
      expect(await rig.tried(none), isA<NuvioTestNone>());
      // A search for the same title has it run: no answer was kept.
      await rig.fanOut(movie('603'));
      expect(rig.bridge.opened, hasLength(4));
      // And what the search kept doesn't answer a test.
      expect(await rig.tried(four), _links(3, best: 2160));
      expect(rig.bridge.opened, hasLength(5));
      expect(rig.bridge.snapshots.first['personWaiting'], 'true');
      expect(registered, 0);
      expect(await rig.rows(), isEmpty);
    });

    test('runs a scraper that is off, and leaves it off', () async {
      final rig = nuvioRig();
      final [byPerson, byList, on] = rig.register([
        rig.scraper('person', oneStream('person')),
        rig.scraper('list', oneStream('list'), extra: {'enabled': false}),
        rig.scraper('on', oneStream('on')),
      ]);
      rig.runtime.setChoices({byPerson: false});
      expect(await rig.tried(byPerson), _links(1));
      expect(await rig.tried(byList), _links(1));
      expect(rig.runtime.choices, {byPerson: false});
      expect([for (final s in rig.runtime.activeScrapers) s.id], [on]);
      final last = (await rig.fanOut(movie('603'))).last;
      expect([for (final status in last.statuses) status.scraper], [on]);
      // The two a person asked for, then the one of the search that is on.
      expect(rig.bridge.opened, [byPerson, byList, on]);
    });

    test('asks for a film, and one without films for the first episode of a '
        'show', () async {
      final rig = nuvioRig();
      final ids = rig.register([
        rig.scraper('both', _tellsItsTitle),
        rig.scraper(
          'films',
          _tellsItsTitle,
          extra: {
            'supportedTypes': ['movie'],
          },
        ),
        rig.scraper(
          'shows',
          _tellsItsTitle,
          extra: {
            'supportedTypes': ['tv'],
          },
        ),
      ]);
      rig.http
        ..answer('https://seen.test/603_movie__')
        ..answer('https://seen.test/1399_tv_1_1');
      for (final id in ids) {
        expect(await rig.tried(id), isA<NuvioTestNone>());
      }
      expect(rig.titles, ['603_movie__', '603_movie__', '1399_tv_1_1']);
    });

    test('runs none that this device, another scraper or a switch keeps from '
        'running', () async {
      final rig = nuvioRig();
      final [away, first, second, offOne, offTwo] = rig.register([
        rig.scraper(
          'away',
          oneStream('away'),
          extra: {
            'supportedPlatforms': ['ios'],
          },
        ),
        rig.scraper('Twin', oneStream('Twin')),
        rig.scraper('twin', oneStream('twin')),
        rig.scraper('Pair', oneStream('Pair'), extra: {'enabled': false}),
        rig.scraper('pair', oneStream('pair'), extra: {'enabled': false}),
      ]);
      expect(await rig.tried(away), _off());
      expect(await rig.tried(second), _off(beside: first));
      // Two that are off: the second would find what the first one's test
      // fetched, on a disk that ignores case.
      expect(await rig.tried(offOne), _off(beside: offTwo));
      expect(await rig.tried(offTwo), _off(beside: offOne));
      expect(await rig.tried(rig.idOf('nowhere')), _off());
      // The first switched off, it is the second that a search runs.
      rig.runtime.setChoices({first: false});
      expect(await rig.tried(first), _off(beside: second));

      rig.runtime.setEnabled(false);
      expect(await rig.tried(first), _off());
      rig.runtime.setEnabled(true);
      await rig.runtime.close();
      expect(await rig.tried(second), _off(), reason: 'as in a safe start');
      expect(rig.http.sent, isEmpty);
      expect(rig.bridge.opened, isEmpty);
    });

    test('that is cancelled ends at once, wherever it is', () async {
      final rig = nuvioRig();
      final [hangs, checked, waits] = rig.register([
        rig.scraper('hangs', neverAnswers),
        rig.scraper('checked', afterFetch('https://checked.test/')),
        rig.scraper('waits', settingsEcho, extra: {'hasSettings': true}),
      ]);
      rig.http.checkWait('https://checked.test/');
      // An earlier launch encrypted it, and the store has stopped answering.
      await rig.v2Left('waits', jsonEncode({'pin': '739'}));
      await NuvioSettingsVault(
        secrets: rig.secrets,
        rows: NuvioSettingsStore(rig.db),
      ).moveAll();
      rig.secrets.silence = Completer();

      for (final (id, FutureOr<bool> Function() isThere) in [
        (hangs, () => rig.bridge.open == 1),
        (checked, () => rig.http.to('checked.test').isNotEmpty),
        (waits, () => rig.secrets.calls.last == 'read'),
      ]) {
        final scope = CallScope();
        Object? ended;
        unawaited(
          rig
              .tried(id, scope: scope)
              .then<void>(
                (result) => ended = result,
                onError: (Object error) => ended = error,
              ),
        );
        await rig.eventually(isThere);
        expect(ended, isNull, reason: id.label);
        scope.cancel();
        await pumpEventQueue();
        expect(ended, isA<ExtensionCancelled>(), reason: id.label);
        await rig.eventually(() => rig.bridge.open == 0);
      }
      final over = CallScope()..cancel();
      await expectLater(
        rig.tried(hangs, scope: over),
        throwsA(isA<ExtensionCancelled>()),
      );
      rig.secrets.silence!.complete();
      expect(await rig.rows(), isEmpty);
    });

    test('of one that hangs fails with the time, and one behind a site check '
        'goes on once it is passed', () async {
      final rig = nuvioRig(runBudget: const Duration(seconds: 1));
      final [hangs, checked, throws] = rig.register([
        rig.scraper('hangs', neverAnswers),
        rig.scraper('checked', afterFetch('https://checked.test/')),
        rig.scraper(
          'throws',
          "module.exports = { getStreams: function () { throw 'no luck'; } };",
        ),
      ]);
      // Longer than the run's own time: a check holds its clock.
      rig.http.checkWait(
        'https://checked.test/',
        wait: const Duration(milliseconds: 1500),
      );
      expect(await rig.tried(hangs), _failed(isA<ExtensionTimedOut>()));
      expect(await rig.tried(checked), _links(1));
      expect(
        rig.http.to('checked.test').single.request.personWaiting,
        isTrue,
        reason: 'the check may show',
      );
      final failed = await rig.tried(throws);
      expect(failed, _failed(isA<ExtensionFailed>()));
      expect('$failed', isNot(contains('no luck')));
      expect(await rig.rows(), isEmpty);
    });

    test('of one whose password can not be read runs nothing, and nothing of a '
        'password is said', () async {
      final rig = nuvioRig();
      const pin = '739';
      final [tells] = rig.register([
        rig.scraper(
          'tells',
          'module.exports = { getStreams: function () { '
              'throw JSON.stringify(SCRAPER_SETTINGS); } };',
          extra: {'hasSettings': true},
        ),
      ]);
      await rig.v2Left('tells', jsonEncode({'pin': pin}));
      await NuvioSettingsVault(
        secrets: rig.secrets,
        rows: NuvioSettingsStore(rig.db),
      ).moveAll();
      rig.secrets.refuses = true;
      expect(
        await rig.tried(tells),
        _failed(
          isA<ExtensionPasswordUnread>().having(
            (failure) => failure.missing,
            'missing',
            isFalse,
          ),
        ),
      );
      expect(rig.bridge.opened, isEmpty);

      rig.secrets.refuses = false;
      // A refusal holds for the searches of the next minutes. A test asks anew.
      final failed = await rig.tried(tells) as NuvioTestFailed;
      expect(rig.bridge.opened, hasLength(1));
      for (final said in [
        '$failed',
        failed.failure.message,
        '${failed.failure}',
        ...rig.allLogs,
      ]) {
        expect(said.contains(pin), isFalse);
      }
    });

    test('that fails for memory leaves no row, and the next search tells of '
        'it', () async {
      final rig = nuvioRig(runBudget: const Duration(seconds: 20));
      final [large] = rig.register([rig.scraper('large', _tooLargeForTwo)]);
      expect(await rig.tried(large), _failed(isA<ExtensionTooLarge>()));
      expect(await rig.rows(), isEmpty);
      await rig.fanOut(movie('2'));
      expect(await rig.rows(), [large]);
    });

    test('that hangs twice leaves no row either, and the next search tells of '
        'it', () async {
      final rig = nuvioRig(
        runBudget: const Duration(milliseconds: 500),
        wedgeWait: const Duration(milliseconds: 300),
      );
      final [spins] = rig.register([rig.scraper('spins', _spins)]);
      for (var hung = 1; hung <= 2; hung++) {
        expect(await rig.tried(spins), _failed(isA<ExtensionCrashed>()));
      }
      expect(await rig.tried(spins), _failed(crashed('wedged')));
      expect(rig.pool.isRefused(spins), isTrue);
      expect(await rig.rows(), isEmpty);

      await rig.fanOut(movie('2'));
      expect(await rig.rows(), [spins]);
    });
  });

  group('the `load` row', () {
    test('goes when the scraper works, by a search or by a test, and only '
        'then', () async {
      final rig = nuvioRig();
      final [finds, none, throws, tested] = rig.register([
        rig.scraper('finds', oneStream('finds')),
        rig.scraper('none', noStreams),
        rig.scraper(
          'throws',
          "module.exports = { getStreams: function () { throw 'no luck'; } };",
        ),
        rig.scraper('tested', oneStream('tested')),
      ]);
      for (final id in [finds, none, throws, tested]) {
        await rig.failures.record(
          id,
          ExtensionFailureKinds.load,
          storedLoadFailure(ExtensionTooLarge(id, 512, 256)),
        );
        await rig.failures.record(id, 'other', 'made up');
      }
      Future<Set<ExtensionId>> loads() async {
        await rig.rows();
        return {
          for (final row in await rig.failures.list())
            if (row.kind == ExtensionFailureKinds.load) row.id,
        };
      }

      await rig.fanOut(movie('1'), only: {finds, none, throws});
      expect(await loads(), {throws, tested});
      await rig.tried(tested);
      expect(await loads(), {throws});
      expect(
        (await rig.failures.list()).where((row) => row.kind == 'other'),
        hasLength(4),
      );
    });

    test('of a later failure goes as well', () async {
      final rig = nuvioRig(runBudget: const Duration(seconds: 20));
      final [id] = rig.register([rig.scraper('large', _tooLargeForTwo)]);
      await rig.fanOut(movie('1'));
      await rig.fanOut(movie('2'));
      expect(await rig.rows(), [id]);
      await rig.fanOut(movie('3'));
      expect(await rig.rows(), isEmpty);
    });
  });

  test('where a scraper stands, while Nuvio is off as well', () async {
    final rig = nuvioRig();
    expect(rig.runtime.standingOf(rig.idOf('on')), isNull);
    const other = 'https://other.test/manifest.json';
    final away = {
      'supportedPlatforms': ['ios'],
    };
    rig.runtime.setRepositories([
      rig.repository([
        rig.scraper('on', noStreams),
        rig.scraper('off', noStreams, extra: {'enabled': false}),
        rig.scraper('away', noStreams, extra: away),
        // One entry for each platform is one scraper.
        rig.scraper('both', noStreams, extra: {...away, 'enabled': false}),
        rig.scraper('both', noStreams, version: '2.0.0'),
        rig.scraper('Twin', noStreams),
        rig.scraper('twin', noStreams),
      ]),
      rig.repository([rig.scraper('TWIN', noStreams)], url: other, position: 1),
    ]);
    NuvioStanding? of(String id, {String url = kRepoUrl}) =>
        rig.runtime.standingOf(rig.idOf(id, url: url));
    Matcher leftOutBy(String id) => isA<NuvioLeftOut>().having(
      (standing) => standing.by.scraperId,
      'by',
      id,
    );
    for (final enabled in [true, false]) {
      rig.runtime
        ..setEnabled(enabled)
        ..setChoices(const {});
      expect(of('on'), isA<NuvioStandsOn>());
      expect(of('off'), isA<NuvioStandsOff>());
      expect(of('away'), isA<NuvioNotHere>());
      expect(of('both'), isA<NuvioStandsOn>());
      expect(of('Twin'), isA<NuvioStandsOn>());
      expect(of('twin'), leftOutBy('Twin'));
      expect(of('TWIN', url: other), isA<NuvioStandsOn>());
      expect(of('nowhere'), isNull);

      rig.runtime.setChoices({
        rig.idOf('on'): false,
        rig.idOf('off'): true,
        rig.idOf('away'): true,
        rig.idOf('Twin'): false,
      });
      expect(of('on'), isA<NuvioStandsOff>());
      expect(of('off'), isA<NuvioStandsOn>());
      expect(of('away'), isA<NuvioNotHere>());
      expect(of('Twin'), isA<NuvioStandsOff>());
      expect(of('twin'), isA<NuvioStandsOn>());
    }
  });
}
