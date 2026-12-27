// What the runtime tells the app's form and its hub about a scraper's settings
// (plan 6G, 6G-2): whether it has any, its form where a password is gone, and
// which scrapers don't run for want of one. On real worker isolates.
//
// Every value is made up, and compared as a truth value.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show NuvioSettingsStore, SecureKeys;
import 'package:sky_extensions/sky_extensions.dart';

import 'nuvio_rig.dart';

const _otherUrl = 'https://other.test/manifest.json';
const _pin = '8340175926';

const _values = <String, Object?>{
  'host': 'https://files.example.test',
  'pin': _pin,
};

/// Its form fails as soon as it is given settings without the PIN.
const _failsWithoutPin = r'''
module.exports = {
  getStreams: function () {
    return [{ url: 'https://cdn.test/s', name: 'one' }];
  },
  onSettings: function () {
    if (Object.keys(SCRAPER_SETTINGS).length > 0 && !SCRAPER_SETTINGS.pin) {
      throw new Error('no pin');
    }
    return [
      { type: 'text', key: 'host', label: 'Host' },
      { type: 'text', key: 'pin', label: 'PIN', isPassword: true }
    ];
  }
};
''';

const _alwaysFails = r'''
module.exports = {
  getStreams: function () { return []; },
  onSettings: function () { throw new Error('no form'); }
};
''';

/// Leaves [scraperId]'s settings as an earlier launch did: encrypted, and this
/// runtime hasn't had their key yet.
Future<void> _leave(NuvioRig rig, String scraperId) async {
  await rig.v2Left(scraperId, jsonEncode(_values));
  await NuvioSettingsVault(
    secrets: rig.secrets,
    rows: NuvioSettingsStore(rig.db),
  ).moveAll();
  expect((await rig.data.get('nuvio/$scraperId'))!.contains(_pin), isFalse);
}

/// Takes away the key, as on a new phone that was set up from a backup.
void _loseKey(NuvioRig rig) =>
    rig.secrets.held.remove(SecureKeys.extensionValuesKey);

Map<String, Object?> _own(NuvioRig rig, String id, String source) =>
    rig.scraper(id, source, extra: {'hasSettings': true});

void main() {
  group('whether a scraper has settings', () {
    test('is what its manifest says, on or off, and no script is asked', () {
      final rig = nuvioRig();
      final [with_, without] = rig.register([
        _own(rig, 'a', settingsEcho),
        rig.scraper('b', settingsEcho),
      ]);
      expect(rig.runtime.haveSettings, {with_: true, without: false});
      rig.runtime.setEnabled(false);
      expect(rig.runtime.haveSettings, {with_: true, without: false});
      expect(rig.bridge.opened, isEmpty);
      expect(rig.secrets.calls, isEmpty);
      rig.runtime.setRepositories(const []);
      expect(rig.runtime.haveSettings, isEmpty);
    });
  });

  group('the form of one whose password can not be read', () {
    test('is asked once more with nothing, when it fails over that', () async {
      final rig = nuvioRig();
      final [a] = rig.register([_own(rig, 'a', _failsWithoutPin)]);
      await _leave(rig, 'a');
      _loseKey(rig);
      final layout = await rig.runtime.settingsLayout(a, scope: CallScope());
      expect(layout.map((field) => field.key), ['host', 'pin']);
      expect(rig.bridge.opened, [a, a]);
      final [first, second] = [
        for (final snapshot in rig.bridge.snapshots)
          (jsonDecode(snapshot['settings']!) as Map).keys.toList(),
      ];
      expect(first, ['host'], reason: 'the first run gets what can be read');
      expect(second, isEmpty);
    });

    test('is asked no more than that', () async {
      final rig = nuvioRig();
      final [a] = rig.register([_own(rig, 'a', _alwaysFails)]);
      await _leave(rig, 'a');
      _loseKey(rig);
      await expectLater(
        rig.runtime.settingsLayout(a, scope: CallScope()),
        throwsA(isA<ExtensionFailed>()),
      );
      expect(rig.bridge.opened, [a, a]);
    });

    test('is asked once where every password can be read', () async {
      final rig = nuvioRig();
      final [a] = rig.register([_own(rig, 'a', _alwaysFails)]);
      await _leave(rig, 'a');
      await expectLater(
        rig.runtime.settingsLayout(a, scope: CallScope()),
        throwsA(isA<ExtensionFailed>()),
      );
      expect(rig.bridge.opened, [a]);
    });
  });

  group('the scrapers whose password is gone', () {
    test('are found by a run, a test and a form, each by its own', () async {
      final rig = nuvioRig();
      final [a, b, c, d] = rig.register([
        for (final id in ['a', 'b', 'c', 'd']) _own(rig, id, settingsEcho),
      ]);
      for (final id in ['a', 'b', 'c', 'd']) {
        await _leave(rig, id);
      }
      _loseKey(rig);
      var changes = 0;
      rig.runtime.withoutPasswordChanged.listen((_) => changes++);
      expect(rig.runtime.withoutPassword, isEmpty);
      expect(rig.secrets.calls, hasLength(greaterThan(0)));
      final asked = rig.secrets.calls.length;
      rig.runtime.setEnabled(false);
      rig.runtime.setEnabled(true);
      expect(
        rig.secrets.calls,
        hasLength(asked),
        reason: 'nobody asks the store on their account',
      );

      await rig.fanOut(movie('603'), only: {a});
      expect(rig.runtime.withoutPassword, {a});
      await rig.runtime.test(b, scope: CallScope());
      expect(rig.runtime.withoutPassword, {a, b});
      await rig.runtime.settingsOf(c);
      expect(rig.runtime.withoutPassword, {a, b, c});
      expect(rig.runtime.withoutPassword.contains(d), isFalse);
      await pumpEventQueue();
      expect(changes, 3);

      // Once more, and nothing has changed.
      await rig.runtime.settingsOf(c);
      await pumpEventQueue();
      expect(changes, 3);
    });

    test('hold none whose store only refuses just now', () async {
      final rig = nuvioRig();
      final [a] = rig.register([_own(rig, 'a', settingsEcho)]);
      await _leave(rig, 'a');
      rig.secrets.refuses = true;
      expect(
        (await rig.runtime.settingsOf(a)).state,
        NuvioSettingsState.unreadable,
      );
      expect(rig.runtime.withoutPassword, isEmpty);
    });

    test(
      'are fewer by a save that brings the password, and by no other',
      () async {
        final rig = nuvioRig();
        final [a, b] = rig.register([
          _own(rig, 'a', settingsEcho),
          _own(rig, 'b', settingsEcho),
        ]);
        await _leave(rig, 'a');
        await _leave(rig, 'b');
        _loseKey(rig);
        await rig.runtime.settingsOf(a);
        await rig.runtime.settingsOf(b);
        expect(rig.runtime.withoutPassword, {a, b});
        const names = {'host', 'pin'};
        await rig.runtime.saveSettings(a, const {
          'host': 'https://files.example.test',
        }, form: names);
        expect(rig.runtime.withoutPassword, {a, b});
        await rig.runtime.saveSettings(a, const {
          'host': 'https://files.example.test',
          'pin': '217',
        }, form: names);
        expect(rig.runtime.withoutPassword, {b});
      },
    );

    test(
      'go with their repository, and not with a runtime built anew',
      () async {
        final rig = nuvioRig();
        final [a] = rig.register([_own(rig, 'a', settingsEcho)]);
        await _leave(rig, 'a');
        _loseKey(rig);
        await rig.runtime.settingsOf(a);
        expect(rig.runtime.withoutPassword, {a});

        final next = nuvioRig();
        next.runtime.takeOverFrom(rig.runtime);
        expect(next.runtime.withoutPassword, {a});
        next.runtime.setRepositories(const []);
        expect(next.runtime.withoutPassword, isEmpty);

        var changes = 0;
        rig.runtime.withoutPasswordChanged.listen((_) => changes++);
        rig.runtime.setRepositories([
          rig.repository([_own(rig, 'a', settingsEcho)], url: _otherUrl),
        ]);
        expect(rig.runtime.withoutPassword, isEmpty);
        await pumpEventQueue();
        expect(changes, 1);
      },
    );
  });
}
