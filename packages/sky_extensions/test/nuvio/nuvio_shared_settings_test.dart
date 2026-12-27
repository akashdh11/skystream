// Whose settings a scraper runs with when two repositories list its id (plan 6G,
// 6G-2s): those of its own repository. The first one was there before the app
// noted whose are whose, and has the row that v2 kept under the bare id. The
// second one was added after that, and gets nothing of it. The states behind it
// are nuvio_whose_settings_test.dart's.
//
// Every value is made up, and compared as a truth value.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show ExtensionRepository, ExtensionRepositoryStore;
import 'package:sky_extensions/sky_extensions.dart';

import 'nuvio_rig.dart';
import 'were_there_before.dart';

const _otherUrl = 'https://other.test/manifest.json';
const _hidden = 'made-up-hidden-5c2';
const _account = 'made-up-account-9e4';

/// Says in its form what it was given, as well as in its one stream.
const _asksForAll = r'''
module.exports = {
  getStreams: function () {
    return [{ url: 'https://cdn.test/o', name: JSON.stringify(SCRAPER_SETTINGS) }];
  },
  onSettings: function () {
    return [{ type: 'info', label: JSON.stringify(SCRAPER_SETTINGS) }];
  }
};
''';

ExtensionRepository _row(String url, {int position = 0}) => ExtensionRepository(
  system: ExtensionSystem.nuvio,
  url: url,
  kind: ExtensionRepository.repositoryKind,
  state: ExtensionRepository.activeState,
  addedAt: DateTime.utc(2026, 11),
  position: position,
);

/// The scraper `a` in two repositories. The first one was there before the note,
/// with a row from v2, and is set up anew, password and all; the second one was
/// added after that.
Future<({NuvioRig rig, ExtensionId first, ExtensionId second})> _two({
  bool isSecondOn = true,
}) async {
  final rig = nuvioRig();
  final repositories = ExtensionRepositoryStore(rig.db);
  await repositories.upsert(_row(kRepoUrl));
  await rig.data.setOwned(
    'nuvio/a',
    jsonEncode(const {'account': 'made-up-before-3a8'}),
    owner: 'nuvio/a',
  );
  await wereThereBefore(rig.db);
  final [first] = rig.register([
    rig.scraper('a', settingsEcho, extra: {'hasSettings': true}),
  ]);
  await rig.runtime.saveSettings(first, const {
    'account': _account,
    'password': _hidden,
  });
  expect((await rig.data.get('nuvio/a'))!.contains(_hidden), isFalse);

  await repositories.upsert(_row(_otherUrl, position: 1));
  rig.http.answer('https://other.test/a.js', body: _asksForAll);
  rig.runtime.setRepositories([
    rig.repository([
      rig.scraper('a', settingsEcho, extra: {'hasSettings': true}),
    ]),
    rig.repository(
      [
        {
          'id': 'a',
          'name': 'Another A',
          'version': '1.0.0',
          'filename': 'a.js',
          'hasSettings': true,
          'enabled': isSecondOn,
        },
      ],
      url: _otherUrl,
      position: 1,
    ),
  ]);
  return (rig: rig, first: first, second: rig.idOf('a', url: _otherUrl));
}

/// What the last run was handed.
Map<Object?, Object?> _given(NuvioRig rig) =>
    jsonDecode(rig.bridge.snapshots.last['settings']!) as Map;

/// Whether that was both values, the password in the clear.
bool _gaveAll(NuvioRig rig) {
  final given = _given(rig);
  return given['password'] == _hidden && given['account'] == _account;
}

void main() {
  test('a search hands the scraper of a repository added later nothing of the '
      "first one's settings", () async {
    final (:rig, :first, :second) = await _two();
    expect(first == second, isFalse);
    // Two extensions, side by side.
    expect(rig.runtime.activeScrapers.map((one) => one.id), [first, second]);
    final last = (await rig.fanOut(movie('tt1'), only: {second})).last;
    expect(statusOf(last, second).outcome, NuvioRunOutcome.links);
    expect(rig.bridge.opened.last, second);
    expect(_given(rig).isEmpty, isTrue, reason: 'the second one has none');

    await rig.fanOut(movie('tt1'), only: {first});
    expect(rig.bridge.opened.last, first);
    expect(_gaveAll(rig), isTrue, reason: 'the first one has its own');
  });

  test(
    'nor does a test of it, or its form, while it is switched off',
    () async {
      final (:rig, first: _, :second) = await _two(isSecondOn: false);
      expect(rig.runtime.standingOf(second), isA<NuvioStandsOff>());
      expect(
        await rig.runtime.test(second, scope: CallScope()),
        isA<NuvioTestLinks>(),
      );
      expect(rig.bridge.opened.last, second);
      expect(_given(rig).isEmpty, isTrue, reason: 'its test has none');

      await rig.runtime.settingsLayout(second, scope: CallScope());
      expect(rig.bridge.opened, hasLength(2));
      expect(_given(rig).isEmpty, isTrue, reason: 'its form has none');
    },
  );

  test(
    "its form looks as one that nobody filled in, and a save there leaves the "
    "first one's as they were",
    () async {
      final (:rig, :first, :second) = await _two();
      final before = await rig.data.get('nuvio/a');
      final empty = await rig.runtime.settingsOf(second);
      expect(empty.state, NuvioSettingsState.fine);
      expect(empty.values.isEmpty, isTrue);
      expect(empty.passwords, isEmpty);
      expect(empty.unread, isEmpty);

      await rig.runtime.saveSettings(
        second,
        const {'account': 'made-up-other-1d7'},
        remove: {'password'},
      );
      expect(await rig.data.get('nuvio/a') == before, isTrue);
      final theirs = await rig.runtime.settingsOf(first);
      expect(theirs.values['account'] == _account, isTrue);
      expect(theirs.values['password'] == _hidden, isTrue);
      final own = await rig.runtime.settingsOf(second);
      expect(own.values['account'] == 'made-up-other-1d7', isTrue);
      expect(own.values.length, 1);
    },
  );
}
