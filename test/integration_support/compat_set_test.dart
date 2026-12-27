// The fetched set as the device suite reads it (plan 2K, Task 2K-8:
// integration_test/compat/compat_set.dart; Rulings 2K-4, 2K-5 and 2K-30, M8),
// on the host, over a real loopback TestHttpServer serving a fetched.json
// that the fetch tool's own library writes (FetchedSet.toJson):
// - a pinned row runs, and a rebuilt one runs, noted "rebuilt at the same
//   version" (Review Focus 1);
// - a moved-on row fails "moved on: re-pin", and a missing one "gone from
//   the listing: re-pin";
// - a failed fetch's row is skipped "not fetched" (Review Focus 2);
// - no address reads no set, and one that can't be read gives a problem,
//   which skips the pinned rows "no fetched set";
// - a pinned row takes the set's skip before the network's, and a built-in
//   reads "no network" on the network alone (Ruling 2K-30, M8);
// - the CloudStream listing names the pinned and rebuilt plugins at the set's
//   address, at their versions, and the Nuvio template is there too.
//
// Every address is a loopback server's. No row here is anyone's plugin: each
// names a made-up one.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_test/sky_test.dart' show TestHttpServer;

import '../../integration_test/compat/compat_row.dart';
import '../../integration_test/compat/compat_set.dart';
import '../../integration_test/support/local_http.dart' show answerJson;
import '../../integration_test/support/synthetic_set.dart'
    show CloudStreamListed;
import '../../tool/compat/src/compat_fetch.dart'
    show
        FetchState,
        FetchedRow,
        FetchedSet,
        cloudStreamSystem,
        fetchedFileName,
        nuvioSystem;
import '../../tool/compat/src/compat_pins.dart' show CompatPins;

/// When the sets here were fetched.
final _fetchedAt = DateTime.utc(2026, 11, 21, 12);

/// The template's row name in a set: its path in its repository.
const _template = 'scrapers/template.js';

/// A CloudStream row as the fetch writes one in [state]: its file kept, with
/// its size and hash, only when pinned or rebuilt; the listing's [version],
/// which is none for a plugin gone from it; and the fetch's own reason.
FetchedRow _plugin(String name, FetchState state, {int version = 1}) {
  final kept = state == FetchState.pinned || state == FetchState.rebuilt;
  return FetchedRow(
    system: cloudStreamSystem,
    name: name,
    state: state,
    version: state == FetchState.missing ? null : version,
    file: kept ? '$name.cs3' : null,
    size: kept ? 1024 : null,
    hash: kept ? 'ab' * 32 : null,
    reason: switch (state) {
      FetchState.pinned => null,
      FetchState.rebuilt => 'rebuilt at the same version',
      FetchState.movedOn => 'moved on: re-pin',
      FetchState.missing => 'gone from the listing',
      FetchState.failed => 'could not reach host.invalid (SocketException)',
    },
  );
}

/// The Nuvio template's row, as the fetch writes it in [state]: its copy
/// kept only when pinned.
FetchedRow _nuvio(FetchState state) {
  final kept = state == FetchState.pinned;
  return FetchedRow(
    system: nuvioSystem,
    name: _template,
    state: state,
    file: kept ? 'template.js' : null,
    size: kept ? 638 : null,
    hash: kept ? 'cd' * 20 : null,
    reason: kept ? null : 'could not reach host.invalid (SocketException)',
  );
}

/// [rows] as a fetched set's `fetched.json`, as the fetch tool writes it,
/// served under [folder] by a loopback server closed after the test: the
/// set's address, the server's then [folder].
Future<String> _served(List<FetchedRow> rows, {String folder = ''}) async {
  final server = await TestHttpServer.start();
  addTearDown(server.close);
  server.route('$folder/$fetchedFileName', (request) async {
    request.response.headers.contentType = ContentType.json;
    request.response.write(FetchedSet(_fetchedAt, rows).toJson());
    await request.response.close();
  });
  return 'http://${server.base.host}:${server.base.port}$folder';
}

/// The set at [base], once it is checked to be read.
Future<CompatSet> _read(String base) async {
  final set = await CompatSet.read(base);
  expect(set, isNotNull, reason: 'an address was given');
  expect(set!.problem, isNull, reason: 'the set was read');
  return set;
}

/// What each plugin of [listed] is listed as.
List<(String, int, String, String?)> _listing(List<CloudStreamListed> listed) =>
    [
      for (final plugin in listed)
        (plugin.internalName, plugin.version, plugin.url, plugin.name),
    ];

Matcher _failed(String reason) =>
    isA<CompatFailed>().having((r) => r.reason, 'reason', reason);

Matcher _skipped(String reason) =>
    isA<CompatSkipped>().having((r) => r.reason, 'reason', reason);

/// Every check: a CloudStream row has all five.
final _all = CompatCheck.values.toSet();

/// Cinemeta's checks, as its driver's row has them.
const _cinemeta = {CompatCheck.search, CompatCheck.open};

/// A row of [name] whose every check passed, as a driver gives one that ran
/// well.
Future<CompatRow> _passed(String name) async {
  final row = CompatRow(ExtensionSystem.cloudstream, name, checks: _all);
  for (final check in CompatCheck.values) {
    await row.run(check, () async => 1, count: (n) => n, none: 'none');
  }
  return row;
}

/// A driver's stand-in: it counts its runs, and gives a row that passed.
final class _Driver {
  int runs = 0;

  /// The row its last run gave.
  CompatRow? last;

  Future<CompatRow> run(String name) async {
    runs++;
    return last = await _passed(name);
  }
}

/// [name]'s pinned CloudStream row in [set], as the suite rules it.
Future<CompatRow> _ruled(
  CompatSet? set,
  String name,
  _Driver driver, {
  required bool networkUp,
}) => ruledRow(
  set,
  system: ExtensionSystem.cloudstream,
  name: name,
  checks: _all,
  pinned: name,
  networkUp: networkUp,
  run: () => driver.run(name),
);

void main() {
  test('a pinned row runs, and a rebuilt one runs with its note', () async {
    final set = await _read(
      await _served([
        _plugin('PinnedProvider', FetchState.pinned, version: 3),
        _plugin('RebuiltProvider', FetchState.rebuilt, version: 4),
        _nuvio(FetchState.pinned),
      ]),
    );

    expect(set.fateOf('PinnedProvider'), isNull, reason: 'a pinned row runs');
    expect(set.noteOf('PinnedProvider'), isNull);
    expect(
      set.fateOf('RebuiltProvider'),
      isNull,
      reason:
          'a rebuilt row runs: its file matches the listing at the pinned '
          'version (Review Focus 1)',
    );
    expect(set.noteOf('RebuiltProvider'), 'rebuilt at the same version');
    expect(set.fateOf(_template), isNull);
    expect(set.noteOf(_template), isNull);

    // With the network up, nothing stops either.
    expect(skipBefore(set, pinned: 'PinnedProvider', networkUp: true), isNull);
    expect(skipBefore(set, pinned: 'RebuiltProvider', networkUp: true), isNull);
  });

  test('a moved-on row fails moved on: re-pin, and a missing one gone from '
      'the listing: re-pin', () async {
    final set = await _read(
      await _served([
        _plugin('MovedOnProvider', FetchState.movedOn, version: 5),
        _plugin('MissingProvider', FetchState.missing),
        _plugin('PinnedProvider', FetchState.pinned),
      ]),
    );

    expect(set.fateOf('MovedOnProvider'), _failed('moved on: re-pin'));
    expect(
      set.fateOf('MissingProvider'),
      _failed('gone from the listing: re-pin'),
    );
    expect(set.noteOf('MovedOnProvider'), isNull);
    expect(set.noteOf('MissingProvider'), isNull);
    expect(
      [for (final plugin in set.cloudStream) plugin.internalName],
      ['PinnedProvider'],
      reason: 'neither is listed: the fetch kept no file of either',
    );
  });

  test('a failed fetch is skipped not fetched', () async {
    // A fetch with no network: every row failed, naming the host, no file
    // kept (Review Focus 2).
    final set = await _read(
      await _served([
        _plugin('OneProvider', FetchState.failed),
        _plugin('TwoProvider', FetchState.failed, version: 2),
        _nuvio(FetchState.failed),
      ]),
    );

    for (final name in ['OneProvider', 'TwoProvider', _template]) {
      expect(set.fateOf(name), _skipped('not fetched'), reason: name);
      expect(set.noteOf(name), isNull, reason: name);
    }
    expect(
      set.fateOf('UnlistedProvider'),
      _skipped('not fetched'),
      reason: 'a pinned row the set lacks was not fetched either',
    );
    expect(set.cloudStream, isEmpty);
    expect(set.nuvioTemplate, isNull);
  });

  test("no address reads null, and one that can't be read gives a problem, "
      'which skips the pinned rows: no fetched set', () async {
    expect(await CompatSet.read(''), isNull);
    expect(
      skipBefore(null, pinned: 'PinnedProvider', networkUp: true),
      _skipped('no fetched set'),
    );

    final server = await TestHttpServer.start();
    addTearDown(server.close);
    final site = 'http://${server.base.host}:${server.base.port}';
    server
      ..route('/text/$fetchedFileName', (request) async {
        request.response.write('not a set');
        await request.response.close();
      })
      ..route(
        '/list/$fetchedFileName',
        (request) => answerJson(request, <Object>[]),
      );
    // An address nobody listens at any more.
    final closed = await TestHttpServer.start();
    final gone = 'http://${closed.base.host}:${closed.base.port}';
    await closed.close();

    for (final (base, problem) in [
      ('$site/none', 'fetched.json answered HTTP 404'),
      ('$site/text', 'fetched.json is not a fetched set'),
      ('$site/list', 'fetched.json is not a fetched set'),
      (gone, 'fetched.json could not be read (SocketException)'),
      ('file:///compat', 'not an http(s) address'),
      ('compat', 'not an http(s) address'),
    ]) {
      final set = await CompatSet.read(base);
      expect(set, isNotNull, reason: base);
      expect(
        set!.problem,
        problem,
        reason: 'a fixed phrase, with no address: $base',
      );
      expect(set.fateOf('PinnedProvider'), _skipped('no fetched set'));
      expect(
        skipBefore(set, pinned: 'PinnedProvider', networkUp: true),
        _skipped('no fetched set'),
      );
      expect(set.noteOf('PinnedProvider'), isNull);
      expect(set.cloudStream, isEmpty);
      expect(set.nuvioTemplate, isNull);
    }
  });

  test("a pinned row takes the set's skip before the network's: not fetched, "
      'or no fetched set, even with no network; a built-in with no network '
      'reads no network', () async {
    final site = await _served([
      _plugin('FailedProvider', FetchState.failed),
      _plugin('MovedOnProvider', FetchState.movedOn, version: 2),
      _plugin('PinnedProvider', FetchState.pinned),
    ]);
    final set = await _read(site);
    final unread = await CompatSet.read('$site/none');
    expect(unread?.problem, isNotNull);

    // The set first, whatever the network (Ruling 2K-30, M8).
    for (final up in [false, true]) {
      expect(
        skipBefore(set, pinned: 'FailedProvider', networkUp: up),
        _skipped('not fetched'),
      );
      expect(
        skipBefore(set, pinned: 'MovedOnProvider', networkUp: up),
        _failed('moved on: re-pin'),
      );
      expect(
        skipBefore(null, pinned: 'PinnedProvider', networkUp: up),
        _skipped('no fetched set'),
      );
      expect(
        skipBefore(unread, pinned: 'PinnedProvider', networkUp: up),
        _skipped('no fetched set'),
      );
    }

    // Then the network, for a row the set lets run.
    expect(
      skipBefore(set, pinned: 'PinnedProvider', networkUp: false),
      _skipped('no network'),
    );
    expect(skipBefore(set, pinned: 'PinnedProvider', networkUp: true), isNull);

    // A built-in reads the network alone, whatever the set.
    for (final any in [null, set, unread]) {
      expect(skipBefore(any, networkUp: false), _skipped('no network'));
      expect(skipBefore(any, networkUp: true), isNull);
    }
  });

  test('the CloudStream listing names the pinned and rebuilt plugins at the '
      "set's address, at their versions", () async {
    // Served under a folder, as a VM round serves the set under compat/.
    final base = await _served([
      _plugin('PinnedProvider', FetchState.pinned, version: 4),
      _plugin('MovedOnProvider', FetchState.movedOn, version: 9),
      _plugin('RebuiltProvider', FetchState.rebuilt),
      _plugin('MissingProvider', FetchState.missing),
      _plugin('FailedProvider', FetchState.failed, version: 2),
      _nuvio(FetchState.pinned),
    ], folder: '/compat');

    // The address given with a slash after it reads the same.
    for (final given in [base, '$base/']) {
      final set = await _read(given);
      expect(_listing(set.cloudStream), [
        ('PinnedProvider', 4, '$base/PinnedProvider.cs3', null),
        ('RebuiltProvider', 1, '$base/RebuiltProvider.cs3', null),
      ], reason: given);
      expect(set.nuvioTemplate, '$base/template.js', reason: given);
    }
  });

  test('a moved-on row and a missing one never run, and fail every check '
      'with their fate, whatever the network', () async {
    final set = await _read(
      await _served([
        _plugin('MovedOnProvider', FetchState.movedOn, version: 5),
        _plugin('MissingProvider', FetchState.missing),
      ]),
    );
    final driver = _Driver();

    for (final (name, fate) in [
      ('MovedOnProvider', 'moved on: re-pin'),
      ('MissingProvider', 'gone from the listing: re-pin'),
    ]) {
      for (final up in [true, false]) {
        final row = await _ruled(set, name, driver, networkUp: up);
        final where = '$name, the network ${up ? 'up' : 'down'}';
        expect(row.name, name, reason: where);
        expect(
          row.results.values,
          everyElement(_failed(fate)),
          reason: '$where: every check of a CloudStream row',
        );
        expect(row.outcome, CompatOutcome.failed, reason: where);
        expect(row.note, isNull, reason: where);
      }
    }
    expect(driver.runs, 0, reason: "a moved-on plugin's driver never runs");
  });

  test("a failed fetch's row, one the set lacks, and one with no set never "
      'run, and skip every check', () async {
    final set = await _read(
      await _served([_plugin('FailedProvider', FetchState.failed)]),
    );
    final driver = _Driver();

    for (final (given, name, fate) in [
      (set, 'FailedProvider', 'not fetched'),
      (set, 'UnlistedProvider', 'not fetched'),
      (null, 'PinnedProvider', 'no fetched set'),
    ]) {
      final row = await _ruled(given, name, driver, networkUp: true);
      expect(row.results.values, everyElement(_skipped(fate)), reason: name);
      expect(row.outcome, CompatOutcome.skipped, reason: name);
    }
    expect(driver.runs, 0);
  });

  test('a pinned row runs, and a rebuilt one runs with its note; with no '
      'network, a row the set lets run and a built-in skip every check no '
      'network', () async {
    final set = await _read(
      await _served([
        _plugin('PinnedProvider', FetchState.pinned),
        _plugin('RebuiltProvider', FetchState.rebuilt),
      ]),
    );
    final driver = _Driver();

    final pinned = await _ruled(set, 'PinnedProvider', driver, networkUp: true);
    expect(driver.runs, 1);
    expect(identical(pinned, driver.last), isTrue, reason: "the driver's row");
    expect(pinned.outcome, CompatOutcome.passed);
    expect(pinned.note, isNull);

    final rebuilt = await _ruled(
      set,
      'RebuiltProvider',
      driver,
      networkUp: true,
    );
    expect(driver.runs, 2);
    expect(rebuilt.note, 'rebuilt at the same version');
    expect(rebuilt.line, contains('"note":"rebuilt at the same version"'));

    // No network: a row the set lets run skips, and keeps its note.
    final offline = await _ruled(
      set,
      'RebuiltProvider',
      driver,
      networkUp: false,
    );
    expect(offline.results.values, everyElement(_skipped('no network')));
    expect(offline.note, 'rebuilt at the same version');

    // A built-in reads the network alone: its two checks skip, the rest are
    // not applicable.
    final builtIn = await ruledRow(
      set,
      system: ExtensionSystem.stremio,
      name: 'Cinemeta',
      checks: _cinemeta,
      networkUp: false,
      run: () => driver.run('Cinemeta'),
    );
    expect(builtIn.line, startsWith('COMPAT {"row":"stremio:Cinemeta",'));
    expect(builtIn.results, {
      CompatCheck.install: isA<CompatNotApplicable>(),
      CompatCheck.load: isA<CompatNotApplicable>(),
      CompatCheck.search: _skipped('no network'),
      CompatCheck.open: _skipped('no network'),
      CompatCheck.sources: isA<CompatNotApplicable>(),
    });
    expect(driver.runs, 2, reason: 'neither ran with no network');

    // With the network, a built-in runs.
    await ruledRow(
      null,
      system: ExtensionSystem.stremio,
      name: 'Cinemeta',
      checks: _cinemeta,
      networkUp: true,
      run: () => driver.run('Cinemeta'),
    );
    expect(driver.runs, 3);
  });

  test("a failed row's case names its row and its first failed check, "
      'briefly, never its COMPAT line; a passed or skipped row names '
      'nothing', () async {
    final atSearch = CompatRow(
      ExtensionSystem.stremio,
      'synthetic',
      checks: _all,
    );
    for (final check in [CompatCheck.install, CompatCheck.load]) {
      await atSearch.run(check, () async => 1, count: (n) => n, none: 'none');
    }
    await atSearch.run(
      CompatCheck.search,
      () async => 0,
      count: (n) => n,
      none: 'the search found no title',
    );
    final movedOn = CompatRow(
      ExtensionSystem.cloudstream,
      'TwitchProvider',
      checks: _all,
    )..failAll('moved on: re-pin');

    expect(rowFailure(atSearch), 'stremio:synthetic failed at search');
    expect(rowFailure(movedOn), 'cloudstream:TwitchProvider failed at install');
    for (final failure in [rowFailure(atSearch)!, rowFailure(movedOn)!]) {
      expect(failure, isNot(contains('COMPAT')), reason: failure);
      expect(failure, isNot(contains('{')), reason: failure);
    }

    expect(rowFailure(await _passed('PinnedProvider')), isNull);
    expect(
      rowFailure(
        CompatRow(ExtensionSystem.stremio, 'Cinemeta', checks: _cinemeta)
          ..skipAll('no network'),
      ),
      isNull,
    );
  });

  test("the suite's pinned names are the pins file's: the five plugins' "
      "internal names, each once, and the Nuvio template's path", () {
    final pins = CompatPins.parse(
      File('tool/compat/pins.yaml').readAsStringSync(),
    );
    final names = [
      for (final plugin in compatPinnedPlugins) plugin.internalName,
    ];
    expect(names.toSet(), {for (final pin in pins.plugins) pin.internalName});
    expect(names, hasLength(pins.plugins.length), reason: 'each once');
    expect(compatTemplatePin, pins.nuvioPath);
  });
}
