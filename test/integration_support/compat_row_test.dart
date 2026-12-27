// The compatibility suite's row model (plan 2K, Task 2K-7; Ruling 2K-2:
// integration_test/compat/compat_row.dart): one extension's row of spec
// §11's five checks, and the COMPAT line both layers print for it.
// - A check the row's system lacks reads n/a, never passed, and the row
//   refuses to run it.
// - A check that throws fails with the error's type, never its message,
//   which can hold an address. One that finds nothing fails with its
//   driver's phrase, and so does one whose driver throws its own phrase.
//   Every check after a failed or skipped one is skipped "after" it, and its
//   body never runs.
// - A row passes only when every check it has passed: one failure fails it,
//   and any other check short of a pass skips it.
// - The line holds the row's id, its outcome, every check in spec order and
//   the note, and the summary counts the outcomes.
//
// Pure Dart: no server and no runtime.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;

import '../../integration_test/compat/compat_row.dart';

/// Every check, as a row of a system that has all five takes them.
final _all = CompatCheck.values.toSet();

/// Runs [check] of [row] with a body that finds [found] things.
Future<int?> _finding(CompatRow row, CompatCheck check, int found) =>
    row.run(check, () async => found, count: (n) => n, none: 'found nothing');

/// Runs [check] of [row] with a body that finds one thing.
Future<int?> _pass(CompatRow row, CompatCheck check) => _finding(row, check, 1);

/// What [row]'s line holds, decoded, once it is checked to be a COMPAT line.
Map<String, Object?> _lineOf(CompatRow row) {
  expect(row.line, startsWith('COMPAT {'));
  return jsonDecode(row.line.substring('COMPAT '.length))
      as Map<String, Object?>;
}

Matcher _failed(String reason) =>
    isA<CompatFailed>().having((r) => r.reason, 'reason', reason);

Matcher _skipped(String reason) =>
    isA<CompatSkipped>().having((r) => r.reason, 'reason', reason);

void main() {
  test('a check the system lacks reads n/a, never passed', () async {
    final row = CompatRow(
      ExtensionSystem.nuvio,
      'synthetic',
      checks: const {
        CompatCheck.install,
        CompatCheck.load,
        CompatCheck.sources,
      },
    );
    for (final check in [
      CompatCheck.install,
      CompatCheck.load,
      CompatCheck.sources,
    ]) {
      expect(await _pass(row, check), 1, reason: check.name);
    }

    expect(
      row.results.keys,
      CompatCheck.values,
      reason: 'every check, in order',
    );
    expect(row.results[CompatCheck.search], isA<CompatNotApplicable>());
    expect(row.results[CompatCheck.open], isA<CompatNotApplicable>());
    expect(row.outcome, CompatOutcome.passed, reason: 'its every check passed');

    // Asked to run one it lacks, the row refuses, runs nothing, and the check
    // stays n/a.
    var ran = false;
    await expectLater(
      row.run(
        CompatCheck.search,
        () async {
          ran = true;
          return 1;
        },
        count: (n) => n,
        none: 'found nothing',
      ),
      throwsStateError,
    );
    expect(ran, isFalse);
    expect(row.results[CompatCheck.search], isA<CompatNotApplicable>());
    final line = _lineOf(row);
    expect([line['search'], line['open']], ['n/a', 'n/a']);

    // A row with no check would pass having proved nothing.
    expect(
      () => CompatRow(ExtensionSystem.stremio, 'none', checks: const {}),
      throwsArgumentError,
    );
  });

  test("a check that throws fails with its check and the error's type, never "
      'its message, and the checks after it read skipped after it', () async {
    final row = CompatRow(ExtensionSystem.skystream, 'template', checks: _all);
    await _pass(row, CompatCheck.install);
    // A message that holds an address, which no line may hold.
    final value = await row.run<int>(
      CompatCheck.load,
      () async => throw StateError('http://key@addon.invalid/secret'),
      count: (n) => n,
      none: 'found nothing',
    );

    expect(value, isNull);
    expect(row.results[CompatCheck.load], _failed('StateError'));
    expect(
      row.results[CompatCheck.search],
      _skipped('after load'),
      reason: 'a check not run yet already reads skipped after the failure',
    );
    var ran = 0;
    for (final check in [
      CompatCheck.search,
      CompatCheck.open,
      CompatCheck.sources,
    ]) {
      expect(
        await row.run(
          check,
          () async => ++ran,
          count: (n) => n,
          none: 'found nothing',
        ),
        isNull,
        reason: check.name,
      );
      expect(row.results[check], _skipped('after load'), reason: check.name);
    }
    expect(ran, 0, reason: 'no body after the failure runs');
    expect(row.outcome, CompatOutcome.failed);
    expect(row.line, isNot(contains('addon.invalid')));
    expect(row.line, isNot(contains('secret')));
    final line = _lineOf(row);
    expect(line['load'], {'failed': 'StateError'});
    expect(line['sources'], {'skipped': 'after load'});

    // A body that throws before it gives a future fails the same way.
    final early = CompatRow(
      ExtensionSystem.stremio,
      'synthetic',
      checks: const {CompatCheck.install},
    );
    await early.run<int>(
      CompatCheck.install,
      () => throw const FormatException('no add-on at http://addon.invalid'),
      count: (n) => n,
      none: 'found nothing',
    );
    expect(early.results[CompatCheck.install], _failed('FormatException'));
  });

  test('a check that finds nothing fails with its phrase', () async {
    final row = CompatRow(ExtensionSystem.stremio, 'synthetic', checks: _all);
    await _pass(row, CompatCheck.install);
    await _pass(row, CompatCheck.load);
    final titles = await row.run(
      CompatCheck.search,
      () async => const <String>[],
      count: (titles) => titles.length,
      none: 'the search found no title',
    );

    expect(titles, isNull);
    expect(
      row.results[CompatCheck.search],
      _failed('the search found no title'),
    );
    expect(row.results[CompatCheck.open], _skipped('after search'));

    // One that finds something passes, timed, with what it found, and gives
    // its value back.
    final found = CompatRow(ExtensionSystem.stremio, 'synthetic', checks: _all);
    final value = await found.run(
      CompatCheck.install,
      () async => const ['a', 'b'],
      count: (titles) => titles.length,
      none: 'the search found no title',
    );
    expect(value, ['a', 'b']);
    expect(
      found.results[CompatCheck.install],
      isA<CompatPassed>()
          .having((r) => r.count, 'count', 2)
          .having((r) => r.ms, 'ms', greaterThanOrEqualTo(0)),
    );

    // One that counts nothing, a null count, passes with no count (Ruling
    // 2K-38): a run that ended well, with nothing it found to count. A count
    // of zero, above, still fails.
    final uncounted = CompatRow(
      ExtensionSystem.nuvio,
      'template',
      checks: const {CompatCheck.sources},
    );
    final ended = await uncounted.run(
      CompatCheck.sources,
      () async => 'ended',
      count: (_) => null,
      none: 'the run gave no link',
    );
    expect(ended, 'ended');
    expect(
      uncounted.results[CompatCheck.sources],
      isA<CompatPassed>()
          .having((r) => r.count, 'count', isNull)
          .having((r) => r.ms, 'ms', greaterThanOrEqualTo(0)),
    );
    expect(uncounted.outcome, CompatOutcome.passed);

    // A driver that throws its own fixed phrase fails the check with it.
    final screened = CompatRow(
      ExtensionSystem.cloudstream,
      'SkyStreamTest',
      checks: const {CompatCheck.sources},
    );
    await screened.run<int>(
      CompatCheck.sources,
      () async => throw const CompatCheckFailed('the plugin opened a screen'),
      count: (n) => n,
      none: 'no link',
    );
    expect(
      screened.results[CompatCheck.sources],
      _failed('the plugin opened a screen'),
    );
  });

  test('a check runs once: a second run of it is refused, runs nothing, and '
      'its first result stands', () async {
    final row = CompatRow(ExtensionSystem.skystream, 'template', checks: _all);
    await _finding(row, CompatCheck.install, 2);
    var ran = false;
    Future<int> again() async {
      ran = true;
      return 0;
    }

    await expectLater(
      row.run(
        CompatCheck.install,
        again,
        count: (n) => n,
        none: 'found nothing',
      ),
      throwsStateError,
    );
    expect(ran, isFalse);
    expect(
      row.results[CompatCheck.install],
      isA<CompatPassed>().having((r) => r.count, 'count', 2),
    );

    // A check skipped whole has its result too.
    row.skipAll('no network');
    await expectLater(
      row.run(CompatCheck.load, again, count: (n) => n, none: 'found nothing'),
      throwsStateError,
    );
    expect(ran, isFalse);
    expect(row.results[CompatCheck.load], _skipped('no network'));
  });

  test('a row passes only when every check it has passed; one skip makes it '
      'skipped, one failure failed', () async {
    final passed = CompatRow(
      ExtensionSystem.skystream,
      'passed',
      checks: const {CompatCheck.install, CompatCheck.load},
    );
    await _pass(passed, CompatCheck.install);
    expect(
      passed.outcome,
      CompatOutcome.skipped,
      reason: 'a check not run yet is no pass',
    );
    expect(passed.results[CompatCheck.load], _skipped('not run'));
    await _pass(passed, CompatCheck.load);
    expect(passed.outcome, CompatOutcome.passed);

    // One skip: a check that ran keeps its result, and the rest read the
    // reason.
    final skipped = CompatRow(
      ExtensionSystem.skystream,
      'skipped',
      checks: const {CompatCheck.install, CompatCheck.load},
    );
    await _pass(skipped, CompatCheck.install);
    skipped.skipAll('no network');
    expect(skipped.results[CompatCheck.install], isA<CompatPassed>());
    expect(skipped.results[CompatCheck.load], _skipped('no network'));
    expect(skipped.outcome, CompatOutcome.skipped);

    // A row skipped before it ran reads the reason in every check it has.
    final unrun = CompatRow(ExtensionSystem.cloudstream, 'unrun', checks: _all)
      ..skipAll('not fetched');
    expect(
      unrun.results.values,
      everyElement(_skipped('not fetched')),
      reason: 'a CloudStream row has all five',
    );
    expect(unrun.outcome, CompatOutcome.skipped);

    // One failure fails it, whatever the others.
    final failed = CompatRow(ExtensionSystem.skystream, 'failed', checks: _all);
    await _pass(failed, CompatCheck.install);
    await _finding(failed, CompatCheck.load, 0);
    expect(failed.results[CompatCheck.load], _failed('found nothing'));
    expect(failed.outcome, CompatOutcome.failed);
  });

  test('a row failed before it ran reads the reason in every check it has, '
      'as a row skipped whole does; a check that ran keeps its result, and '
      'one its system lacks stays n/a', () async {
    // A pinned row's fate (Task 2K-8's compat_set.dart): every check fails.
    final movedOn = CompatRow(
      ExtensionSystem.cloudstream,
      'TwitchProvider',
      checks: _all,
    )..failAll('moved on: re-pin');
    expect(
      movedOn.results.values,
      everyElement(_failed('moved on: re-pin')),
      reason: 'a CloudStream row has all five',
    );
    expect(movedOn.outcome, CompatOutcome.failed);
    final line = _lineOf(movedOn);
    for (final check in CompatCheck.values) {
      expect(line[check.name], {
        'failed': 'moved on: re-pin',
      }, reason: '$check');
    }

    // A check its system lacks is not applicable still.
    final nuvio = CompatRow(
      ExtensionSystem.nuvio,
      'template',
      checks: const {
        CompatCheck.install,
        CompatCheck.load,
        CompatCheck.sources,
      },
    )..failAll('gone from the listing: re-pin');
    expect(nuvio.results[CompatCheck.search], isA<CompatNotApplicable>());
    expect(nuvio.results[CompatCheck.open], isA<CompatNotApplicable>());
    expect(
      nuvio.results[CompatCheck.sources],
      _failed('gone from the listing: re-pin'),
    );

    // A check that ran keeps its result, and none runs after.
    final ran = CompatRow(ExtensionSystem.skystream, 'ran', checks: _all);
    await _pass(ran, CompatCheck.install);
    ran.failAll('moved on: re-pin');
    expect(ran.results[CompatCheck.install], isA<CompatPassed>());
    expect(ran.results[CompatCheck.load], _failed('moved on: re-pin'));
    await expectLater(
      _pass(ran, CompatCheck.load),
      throwsStateError,
      reason: 'a check failed whole has its result',
    );
  });

  test("the line holds the row's id, its outcome, every check and the note, "
      'and the summary counts the outcomes', () async {
    final row = CompatRow(
      ExtensionSystem.cloudstream,
      'InternetArchiveProvider',
      checks: _all,
    )..note = 'rebuilt at the same version';
    await _finding(row, CompatCheck.install, 1);
    await _finding(row, CompatCheck.load, 2);
    await row.run(
      CompatCheck.search,
      () async => 0,
      count: (n) => n,
      none: 'the search found no title',
    );

    final line = _lineOf(row);
    expect(line.keys, [
      'row',
      'outcome',
      'install',
      'load',
      'search',
      'open',
      'sources',
      'note',
    ]);
    expect(line['row'], 'cloudstream:InternetArchiveProvider');
    expect(line['outcome'], 'failed');
    expect((line['install']! as Map<String, Object?>).keys, ['ms', 'count']);
    expect(line['install'], containsPair('ms', isA<int>()));
    expect(line['install'], containsPair('count', 1));
    expect(line['load'], containsPair('count', 2));
    expect(line['search'], {'failed': 'the search found no title'});
    expect(line['open'], {'skipped': 'after search'});
    expect(line['sources'], {'skipped': 'after search'});
    expect(line['note'], 'rebuilt at the same version');

    // A row with no note has no note in its line; a check its system lacks is
    // "n/a".
    final nuvio = CompatRow(
      ExtensionSystem.nuvio,
      'template',
      checks: const {
        CompatCheck.install,
        CompatCheck.load,
        CompatCheck.sources,
      },
    );
    await _pass(nuvio, CompatCheck.install);
    await _pass(nuvio, CompatCheck.load);
    // Its sources counted nothing: the check's line is its time alone.
    await nuvio.run(
      CompatCheck.sources,
      () async => 'ended',
      count: (_) => null,
      none: 'the run gave no link',
    );
    final nuvioLine = _lineOf(nuvio);
    expect(nuvioLine['row'], 'nuvio:template');
    expect(nuvioLine['outcome'], 'passed');
    expect([nuvioLine['search'], nuvioLine['open']], ['n/a', 'n/a']);
    expect((nuvioLine['sources']! as Map<String, Object?>).keys, ['ms']);
    expect(nuvioLine['sources'], containsPair('ms', isA<int>()));
    expect(nuvioLine.containsKey('note'), isFalse);

    final noNetwork = CompatRow(
      ExtensionSystem.stremio,
      'Cinemeta',
      checks: const {CompatCheck.search, CompatCheck.open},
    )..skipAll('no network');
    final notFetched = CompatRow(
      ExtensionSystem.cloudstream,
      'TwitchProvider',
      checks: _all,
    )..skipAll('not fetched');
    expect(_lineOf(noNetwork)['search'], {'skipped': 'no network'});
    expect(
      compatSummary([row, nuvio, noNetwork, notFetched]),
      'COMPAT_SUMMARY {"passed":1,"failed":1,"skipped":2}',
    );
    expect(
      compatSummary(const []),
      'COMPAT_SUMMARY {"passed":0,"failed":0,"skipped":0}',
    );
  });
}
