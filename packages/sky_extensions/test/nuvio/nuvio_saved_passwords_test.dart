// What a scraper's runs make of its saved passwords (plan 6G, 6G-R1): each gets
// exactly the values it got while they lay in the clear, or it doesn't run, and
// none of them says one. On real worker isolates, as the runtime's tests.
//
// Every value is made up, and compared as a truth value.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show NuvioSettingsStore, SecureKeys;
import 'package:sky_extensions/sky_extensions.dart';

import 'nuvio_rig.dart';

const _pin = '8340175926';

/// One that has to be found in what a run says, however short it is.
const _shortPin = '739';

const _values = <String, Object?>{
  'host': 'https://files.example.test',
  'account': 'made-up-account-1d8',
  'debridApiKey': 'made-up-key-"4e"',
  'pin': _pin,
  'limit': 1.0,
  'token': null,
};

/// A scraper that names its stream by its settings, and whose form marks
/// `account`.
const _withForm = r'''
module.exports = {
  getStreams: function () {
    return [{ url: 'https://cdn.test/s', name: JSON.stringify(SCRAPER_SETTINGS) }];
  },
  onSettings: function () {
    return [
      { type: 'text', key: 'host', label: 'Host' },
      { type: 'text', key: 'account', label: 'Account', isPassword: true },
      { type: 'text', key: 'debridApiKey', label: 'Key', isPassword: true }
    ];
  }
};
''';

Future<void> _leave(NuvioRig rig, String id) =>
    rig.v2Left(id, jsonEncode(_values));

/// What the one stream of [scraper] is named in the last of a fan-out: the
/// settings that the run saw.
Future<String?> _seen(NuvioRig rig, ExtensionId scraper) async {
  final last = (await rig.fanOut(
    movie('tt1'),
    only: {scraper},
    fresh: true,
  )).last;
  return last.streams
      .where((stream) => stream.scraper == scraper)
      .firstOrNull
      ?.name;
}

void main() {
  test('a run gets to the letter what it got while they lay in the '
      'clear', () async {
    final rig = nuvioRig();
    final [a] = rig.register([
      rig.scraper('a', settingsEcho, extra: {'hasSettings': true}),
    ]);
    await _leave(rig, 'a');
    final before = await _seen(rig, a);
    expect(before != null && before.contains(_pin), isTrue);
    await rig.vault.moveAll();
    expect((await rig.data.get('nuvio/a'))!.contains(_pin), isFalse);
    expect(await _seen(rig, a) == before, isTrue);
    final [first, second] = rig.bridge.snapshots;
    expect(first['settings'] == jsonEncode(_values), isTrue);
    expect(second['settings'] == first['settings'], isTrue);
    // The same settings are the same results' key, so the pass costs no run.
    final runs = rig.bridge.opened.length;
    await rig.fanOut(movie('tt1'));
    expect(rig.bridge.opened, hasLength(runs));
  });

  test('its form is read, and what that marks is encrypted', () async {
    final rig = nuvioRig();
    final [a] = rig.register([
      rig.scraper('a', _withForm, extra: {'hasSettings': true}),
    ]);
    await _leave(rig, 'a');
    final layout = await rig.runtime.settingsLayout(a, scope: CallScope());
    expect(layout, hasLength(3));
    await rig.eventually(() async {
      final row = (await rig.data.get('nuvio/a'))!;
      return !row.contains('made-up-account-1d8');
    });
    final saved = await rig.runtime.settingsOf(a);
    expect(saved.state, NuvioSettingsState.fine);
    expect(saved.passwords, {'account', 'debridApiKey', 'pin'});
    expect(jsonEncode(saved.values) == jsonEncode(_values), isTrue);
  });

  test('while its key can not be read it does not run, and says so; its form '
      'opens; and it is back with the store', () async {
    final rig = nuvioRig();
    final [a, b] = rig.register([
      rig.scraper('a', _withForm, extra: {'hasSettings': true}),
      rig.scraper('b', settingsEcho, extra: {'hasSettings': true}),
    ]);
    await _leave(rig, 'a');
    // As an earlier launch left it: this one's vault hasn't had the key.
    await NuvioSettingsVault(
      secrets: rig.secrets,
      rows: NuvioSettingsStore(rig.db),
    ).moveAll();
    rig.secrets.refuses = true;

    for (final (missing, state) in [
      (false, NuvioSettingsState.unreadable),
      (true, NuvioSettingsState.missing),
    ]) {
      final key = rig.secrets.held[SecureKeys.extensionValuesKey]!;
      if (missing) {
        rig.secrets
          ..refuses = false
          ..held.clear();
        // A refusal holds for the runs of the next minutes. A form asks anew.
        await rig.runtime.settingsOf(a);
      }
      final opened = rig.bridge.opened.length;
      final last = (await rig.fanOut(movie('tt1'))).last;
      expect(
        statusOf(last, a).failure,
        isA<ExtensionPasswordUnread>().having(
          (failure) => failure.missing,
          'missing',
          missing,
        ),
      );
      expect(statusOf(last, b).outcome, NuvioRunOutcome.links);
      expect(
        rig.bridge.opened.skip(opened),
        isNot(contains(a)),
        reason: 'no run without its password',
      );

      final layout = await rig.runtime.settingsLayout(a, scope: CallScope());
      expect(layout, hasLength(3));
      final given = jsonDecode(rig.bridge.snapshots.last['settings']!) as Map;
      expect(
        given.keys,
        unorderedEquals(['host', 'account', 'limit', 'token']),
      );
      final saved = await rig.runtime.settingsOf(a);
      expect(saved.state, state);
      expect(saved.unread, {'debridApiKey', 'pin'});

      if (!missing) {
        await expectLater(
          rig.runtime.saveSettings(a, const {'debridApiKey': 'made-up-new'}),
          throwsA(
            isA<ExtensionPasswordUnread>().having(
              (failure) => failure.missing,
              'missing',
              isFalse,
            ),
          ),
        );
      }
      rig.secrets.held[SecureKeys.extensionValuesKey] = key;
    }
    // Compared as values: JavaScript writes 1.0 as 1.
    final seen = jsonDecode((await _seen(rig, a))!);
    expect(equals(_values).matches(seen, {}), isTrue);
  });

  test(
    'no word of a run holds one, a PIN of three characters neither',
    () async {
      final rig = nuvioRig();
      final [thrower, loader, printer] = rig.register([
        rig.scraper(
          'thrower',
          r'''
        module.exports = { getStreams: function () {
          var s = SCRAPER_SETTINGS;
          throw new Error('refused ' + s.pin + ' (pin=' + s.pin + ', x' + s.pin +
              'x) for ' + encodeURIComponent(s.debridApiKey) + ' and ' +
              s.account + ' at step 7');
        } };
      ''',
          extra: {'hasSettings': true},
        ),
        rig.scraper(
          'loader',
          "throw new Error('no $_shortPin here');",
          extra: {'hasSettings': true},
        ),
        rig.scraper(
          'printer',
          r'''
        module.exports = { getStreams: function () {
          var s = SCRAPER_SETTINGS;
          console.log('pin', s.pin, 'of', s.account);
          console.log(JSON.stringify(s));
          console.log(typeof passwords, 'done');
          return [];
        } };
      ''',
          extra: {'hasSettings': true},
        ),
      ]);
      for (final id in ['thrower', 'loader', 'printer']) {
        await rig.vault.mark(rig.idOf(id), const [
          NuvioSettingsField(type: 'text', key: 'account', isPassword: true),
        ]);
        await rig.runtime.saveSettings(rig.idOf(id), {
          ..._values,
          'pin': _shortPin,
        });
      }
      final last = (await rig.fanOut(movie('tt1'))).last;
      await rig.eventually(
        () => rig.debugLogs.where((line) => line.contains('done')).isNotEmpty,
      );
      final told = [
        for (final scraper in [thrower, loader]) ...[
          statusOf(last, scraper).failure!.message,
          '${statusOf(last, scraper).failure}',
          '${statusOf(last, scraper)}',
        ],
        ...rig.allLogs,
        for (final key in rig.runtime.debugResultCache.keys) '$key',
      ];
      expect(statusOf(last, printer).failure, isNull);
      for (final (index, text) in told.indexed) {
        for (final (number, secret) in [
          _shortPin,
          'made-up-account-1d8',
          'made-up-key-',
          Uri.encodeComponent('made-up-key-"4e"'),
        ].indexed) {
          expect(
            text.contains(secret),
            isFalse,
            reason: 'text $index holds secret $number',
          );
        }
      }
      // What is no secret is told.
      final message = statusOf(last, thrower).failure!.message;
      expect(message, startsWith('refused '));
      expect(message, endsWith('at step 7'));
      // The list of them is the app's: the scraper sees no more than its settings.
      expect(
        rig.debugLogs.where((line) => line.contains('undefined done')),
        hasLength(1),
      );
    },
  );
}
