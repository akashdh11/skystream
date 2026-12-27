// The settings saved for Nuvio's scrapers (plan 6G, 6G-R1): their passwords are
// encrypted in their row, and nobody loses one by it.
//
// The rows are real ones, in a database in memory. A launch of the app is a new
// store over it and a new vault, so nothing that one had in memory helps the
// next. The scrapers and every value are made up; a value is compared as a truth
// value, so that a test that fails says where, never what.
//
// The scrapers are one repository's, which was there before the update: they use
// what v2 left ([_Phone.leave]), and rows of their own where it left nothing.
// Whose the rows are is nuvio_whose_settings_test.dart's.

import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/nuvio/nuvio_sealed_row.dart';
import 'package:sky_extensions/src/nuvio/nuvio_settings_vault.dart'
    show debugNuvioRowsAway;
import 'package:sky_test/sky_test.dart';

import 'fake_secrets.dart';
import 'were_there_before.dart';

const _keyName = SecureKeys.extensionValuesKey;

/// What v2 left of a scraper: a password by its form alone, two by their names,
/// and settings that are none. The numbers and the order count too.
const _v2 = <String, Object?>{
  'host': 'https://files.example.test',
  'account': 'made-up-account-9f3',
  'debridApiKey': 'made-up-key-7c1e',
  'quality': '1080p',
  'user_pin': 7390418265,
  'limit': 1.0,
  'showPassword': true,
  'token': '',
  'cookies': null,
};

/// Those of [_v2] that are passwords by their names, and the one the form marks.
const _byName = {'debridApiKey', 'user_pin'};
const _byForm = {'account'};

const _form = [
  NuvioSettingsField(type: 'header', label: 'Account'),
  NuvioSettingsField(type: 'text', key: 'host'),
  NuvioSettingsField(type: 'text', key: 'account', isPassword: true),
  NuvioSettingsField(type: 'text', key: 'debridApiKey', isPassword: true),
  NuvioSettingsField(type: 'toggle', key: 'showPassword'),
];

const _repo = 'https://repo.example.test/manifest.json';

/// Another that was there before, where a test has one.
const _other = 'https://other.example.test/manifest.json';

final String _slug = ExtensionIds.nuvioSlug(_repo);

ExtensionId _idOf(String scraper) => ExtensionIds.nuvio(_repo, scraper);

/// The vault, asked for [_repo]'s scrapers by the ids it lists them under.
extension type _Vault(NuvioSettingsVault all) {
  Future<NuvioSavedSettings> open(String id, {bool anew = false}) =>
      all.open(_idOf(id), anew: anew);

  Future<void> save(
    String id,
    Map<String, Object?> values, {
    Set<String> remove = const {},
    Set<String>? form,
    bool anyway = false,
  }) => all.save(_idOf(id), values, remove: remove, form: form, anyway: anyway);

  Future<void> mark(String id, Iterable<NuvioSettingsField> fields) =>
      all.mark(_idOf(id), fields);

  Future<void> moveAll({bool Function()? stop}) => all.moveAll(stop: stop);

  List<String> secretsIn(String id, Map<String, Object?> values) =>
      all.secretsIn(_idOf(id), values);
}

/// The app's data on its disk, over which [launch] starts it again and again.
final class _Phone {
  final db = AppDatabase.memory();
  final secrets = FakeSecrets();
  final logs = <String>[];

  /// The writes that reached the rows, by the row's key, in every launch.
  final writes = <String>[];

  /// How often what was replaced was taken off the disk.
  int drops = 0;

  /// Called as the encrypting of a row is asked for, before it has its turn.
  FutureOr<void> Function(String row)? beforeRewrite;

  late _Vault vault;

  /// Its first launch after the update, with [_repo], and the one at [also],
  /// there from v2.
  Future<void> update({String? also}) async {
    for (final url in [_repo, ?also]) {
      await ExtensionRepositoryStore(db).upsert(
        ExtensionRepository(
          system: ExtensionSystem.nuvio,
          url: url,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: DateTime.utc(2026, 11),
          position: 0,
        ),
      );
    }
    await wereThereBefore(db);
    await NuvioSettingsStore(db).noteShares();
    launch();
  }

  /// Ends the running launch, whatever it waits for, and starts the next.
  _Vault launch({
    _Power? power,
    bool Function()? keyMayHide,
    Duration newKeyRests = Duration.zero,
  }) {
    if (power != null) secrets.before = (_) => power.step();
    return vault = _Vault(
      NuvioSettingsVault(
        secrets: secrets,
        rows: _Rows(this, NuvioSettingsStore(db), power),
        keyMayHide: keyMayHide,
        newKeyRests: newKeyRests,
        log: (line, {warning = false}) => logs.add(line),
      ),
    );
  }

  /// What the row that the scraper [id] uses holds.
  Future<String?> rowOf(String id) async =>
      (await NuvioSettingsStore(db).read(_idOf(id))).value;

  /// A row as v2 left it, or as anybody else would; null for none.
  Future<void> leave(String id, Object? values) {
    final row = NuvioSettingsRow.shared(id);
    return ExtensionDataStore(db).setOwned(
      row.key,
      values is String? ? values : jsonEncode(values),
      owner: row.owner,
    );
  }

  /// Which of [names] lie encrypted in [id]'s row.
  Future<Set<String>> sealedIn(String id) async =>
      NuvioRow.parse(await rowOf(id)).sealed;
}

/// Ends the app after a number of steps: a later one is never answered.
final class _Power {
  _Power(this._left);

  int _left;
  bool wentOff = false;

  /// Whether it lasts for one more.
  bool lasts() {
    if (_left > 0) {
      _left--;
      return true;
    }
    wentOff = true;
    return false;
  }

  Future<void> step() => lasts() ? Future.value() : Completer<void>().future;
}

/// The end of the app within a turn of the rows' queue. The app takes its queue
/// along; the launches here share one, so the turn has to end for the next.
final class _Killed implements Exception {
  const _Killed();
}

/// The rows, noting each write, and losing power before or after one.
final class _Rows extends Fake implements NuvioSettingsStore {
  _Rows(this._phone, this._rows, this._power);

  final _Phone _phone;
  final NuvioSettingsStore _rows;
  final _Power? _power;

  @override
  Future<NuvioSettings> read(ExtensionId scraper) => _rows.read(scraper);

  @override
  Future<List<NuvioSettingsRow>> rows({String? startingWith}) =>
      _rows.rows(startingWith: startingWith);

  @override
  Future<List<NuvioSettingsRow>> dropUnshared() => _rows.dropUnshared();

  @override
  Future<void> dropReplaced() {
    _phone.drops++;
    return _rows.dropReplaced();
  }

  @override
  int changesOf(ExtensionId scraper) => _rows.changesOf(scraper);

  @override
  Future<NuvioSettingsRow?> change(
    ExtensionId scraper,
    FutureOr<String?> Function(NuvioSettingsRow row, String? old) next, {
    required int since,
  }) => _killable(
    () => _rows.change(
      scraper,
      (row, old) async => _written<String?>(row, old, await next(row, old)),
      since: since,
    ),
  );

  @override
  Future<void> rewrite(
    NuvioSettingsRow row,
    FutureOr<String> Function(String old) next,
  ) async {
    await _phone.beforeRewrite?.call(row.key);
    await _killable(
      () => _rows.rewrite(
        row,
        (old) async => _written<String>(row, old, await next(old)),
      ),
    );
  }

  /// [write], of which nobody hears when the app ends in it or right after it.
  Future<T> _killable<T>(Future<T> Function() write) async {
    try {
      final result = await write();
      await _power?.step();
      return result;
    } on _Killed {
      return Completer<T>().future;
    }
  }

  T _written<T extends String?>(NuvioSettingsRow row, String? old, T value) {
    if (value == old) return value;
    if (!(_power?.lasts() ?? true)) throw const _Killed();
    _phone.writes.add(row.key);
    return value;
  }
}

Future<_Phone> _phone({String? also}) async {
  final phone = _Phone();
  addTearDown(phone.db.close);
  await phone.update(also: also);
  return phone;
}

/// Whether [saved] is all of [values], to the letter, and can be read.
void _expectWhole(
  NuvioSavedSettings saved,
  Map<String, Object?> values,
  String where,
) {
  expect(saved.state, NuvioSettingsState.fine, reason: where);
  expect(saved.unread, isEmpty, reason: where);
  expect(
    jsonEncode(saved.values) == jsonEncode(values),
    isTrue,
    reason: '$where: a run would get other values',
  );
}

/// Fails when [text] holds one of [secrets], as it is or as Base64 has it.
void _expectNone(String? text, Iterable<Object?> secrets, String where) {
  for (final (index, secret) in secrets.indexed) {
    final plain = '$secret';
    expect(
      text != null &&
          (text.contains(plain) ||
              text.contains(base64.encode(utf8.encode(plain)))),
      isFalse,
      reason: '$where holds secret number $index',
    );
  }
}

Iterable<Object?> _secretsOf(Iterable<String> names) => [
  for (final name in names) _v2[name],
];

void main() {
  group('which values are encrypted', () {
    test('those named like one, by the pass, and nothing else', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.vault.moveAll();
      expect(await phone.sealedIn('a'), _byName);
      final row = await phone.rowOf('a');
      _expectNone(row, _secretsOf(_byName), 'the row');
      for (final MapEntry(:key, :value) in NuvioRow.parse(row).fields.entries) {
        if (_byName.contains(key)) continue;
        expect(value == _v2[key], isTrue, reason: '$key was changed');
      }
      _expectWhole(await phone.vault.open('a'), _v2, 'this launch');
      _expectWhole(await phone.launch().open('a'), _v2, 'the next launch');
    });

    test(
      'those the form marks, and those it marks and names like one',
      () async {
        final phone = await _phone();
        await phone.leave('a', _v2);
        await phone.vault.mark('a', _form);
        expect(await phone.sealedIn('a'), {..._byName, ..._byForm});
        _expectNone(
          await phone.rowOf('a'),
          _secretsOf({..._byName, ..._byForm}),
          'the row',
        );
        final saved = await phone.launch().open('a');
        _expectWhole(saved, _v2, 'the next launch');
        expect(saved.passwords, {..._byName, ..._byForm});
      },
    );

    test('a form that marks nothing leaves what the names tell', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.vault.mark('a', [_form[1], _form[4]]);
      expect(await phone.sealedIn('a'), _byName);
      _expectWhole(await phone.launch().open('a'), _v2, 'the next launch');
      await phone.leave('b', const {'quality': '720p'});
      phone.secrets.calls.clear();
      await phone.launch().mark('b', [_form[1]]);
      expect(phone.secrets.calls, isEmpty, reason: 'nothing to encrypt');
    });

    test('a value that no JSON can hold again leaves its row alone', () async {
      final phone = await _phone();
      const left = '{"apiKey":"made-up-key-1","limit":1e999}';
      await phone.leave('a', left);
      await phone.leave('b', _v2);
      await phone.vault.moveAll();
      expect(await phone.rowOf('a') == left, isTrue);
      expect(await phone.sealedIn('b'), _byName);
    });

    test('names and values of any kind come back to the letter', () async {
      final phone = await _phone();
      final odd = {
        'key': 'made-up "quoted" \\ and\nbroken \u{1F511} \u2028',
        'schl\u00FCssel key': '\uD800 half',
        'keys': [
          'made-up-in-a-list',
          {'deep': 12345678901234567, 'twice': 0.1},
        ],
        '': 'no name',
        'pin': 1e21,
        'secret': '["sealed",1,{"key":"QUJD"},["key"]]',
      };
      await phone.leave('id:"with" \\ / and \u{1F511}', odd);
      await phone.vault.moveAll();
      expect(
        await phone.sealedIn('id:"with" \\ / and \u{1F511}'),
        hasLength(5),
      );
      _expectWhole(
        await phone.launch().open('id:"with" \\ / and \u{1F511}'),
        // As a run got it before: read from the row.
        jsonDecode(jsonEncode(odd)) as Map<String, Object?>,
        'the odd ones',
      );
    });

    test('a password that looks like a stored one is a password', () async {
      final phone = await _phone();
      await phone.leave('other', {'apiKey': 'made-up-key-of-another'});
      await phone.vault.moveAll();
      final stored = await phone.rowOf('other');
      final entry = NuvioRow.parse(stored).fields['apiKey']! as String;
      final values = {'apiKey': entry, 'note': stored, 'password': stored};
      await phone.vault.save('a', values);
      expect(await phone.sealedIn('a'), {'apiKey', 'password'});
      _expectWhole(await phone.launch().open('a'), values, 'the next launch');
      final fields = NuvioRow.parse(await phone.rowOf('a')).fields;
      expect(fields['apiKey'] == entry, isFalse);
      expect(fields['password'] == stored, isFalse);
      expect(fields['note'] == stored, isTrue, reason: 'it is no password');
    });

    test('each value has a nonce of its own', () async {
      final phone = await _phone();
      const same = {'key': 'made-up-twice', 'token': 'made-up-twice'};
      await phone.leave('a', same);
      await phone.leave('b', same);
      await phone.vault.moveAll();
      final entries = [
        for (final id in ['a', 'b'])
          ...NuvioRow.parse(await phone.rowOf(id)).fields.values,
      ];
      expect(entries.toSet(), hasLength(4));
      expect({
        for (final entry in entries) (entry! as String).substring(0, 16),
      }, hasLength(4));
    });

    test('the cipher is AES-256-GCM with the names as its bound data', () {
      // Test case 16 of the GCM paper (McGrew and Viega) needs the nonce and
      // the bound data given; here they come from the value itself, so what
      // another implementation would make of them is what is checked: the
      // length, and that nothing but the right names opens it.
      final key = NuvioValueKey.make();
      final sealed = key.seal('made-up', scraperId: 'a', field: 'key');
      expect(base64.decode(sealed), hasLength(12 + '"made-up"'.length + 16));
      Object? open(String id, String field, [String? text]) =>
          key.open(text ?? sealed, scraperId: id, field: field);
      expect(open('a', 'key') == 'made-up', isTrue);
      expect(open('b', 'key'), isNull);
      expect(open('a', 'Key'), isNull);
      expect(open('a","k', 'ey'), isNull);
      // Nor does it open as the setting of a repository's own scraper, or one of
      // those as anybody else's.
      Object? openOf(String text, String? slug) =>
          key.open(text, scraperId: 'a', field: 'key', slug: slug);
      expect(openOf(sealed, 'one'), isNull);
      final own = key.seal(
        'made-up',
        scraperId: 'a',
        field: 'key',
        slug: 'one',
      );
      expect(openOf(own, 'one') == 'made-up', isTrue);
      expect(openOf(own, 'two'), isNull);
      expect(openOf(own, null), isNull);
      final bytes = base64.decode(sealed);
      for (var at = 0; at < bytes.length; at++) {
        final bent = [...bytes]..[at] ^= 1;
        expect(open('a', 'key', base64.encode(bent)), isNull, reason: '$at');
      }
      for (final short in ['', 'AAAA', 'no base 64', sealed.substring(0, 24)]) {
        expect(open('a', 'key', short), isNull);
      }
      expect(NuvioValueKey.parse(key.stored)?.stored == key.stored, isTrue);
      for (final text in ['', 'AAAA', 'no base 64', '${key.stored}AAAA']) {
        expect(NuvioValueKey.parse(text), isNull);
      }
    });
  });

  group('a move', () {
    test(
      'that finds nothing to do writes nothing and asks for nothing',
      () async {
        final phone = await _phone();
        await phone.leave('a', const {'quality': '1080p', 'apiKey': ''});
        await phone.leave('b', const {'authMode': 'off', 'pin': null});
        await phone.leave('c', 'null');
        await phone.leave('d', '[1]');
        await phone.leave('e', '{"cut');
        await phone.vault.moveAll();
        await phone.vault.moveAll();
        expect(phone.writes, isEmpty);
        expect(phone.secrets.calls, isEmpty);
        expect(phone.logs, isEmpty);
      },
    );

    test('is done once: by two passes at once, by a form too, and by two '
        'launches', () async {
      final phone = await _phone();
      for (final id in ['a', 'b', 'c']) {
        await phone.leave(id, _v2);
      }
      await Future.wait([
        phone.vault.moveAll(),
        phone.vault.mark('b', _form),
        phone.vault.moveAll(),
        phone.vault.open('b'),
      ]);
      expect(phone.secrets.count('write'), 1);
      expect(phone.writes.where((row) => row != 'nuvio/b'), [
        'nuvio/a',
        'nuvio/c',
      ]);
      expect(phone.writes.length, lessThanOrEqualTo(4));
      expect(await phone.sealedIn('b'), {..._byName, ..._byForm});
      final rows = [
        for (final id in ['a', 'b', 'c']) await phone.rowOf(id),
      ];
      phone.writes.clear();
      await phone.launch().moveAll();
      await phone.vault.mark('b', _form);
      expect(phone.writes, isEmpty);
      expect(phone.secrets.count('write'), 1);
      for (final (index, id) in ['a', 'b', 'c'].indexed) {
        expect(await phone.rowOf(id) == rows[index], isTrue);
        _expectWhole(await phone.vault.open(id), _v2, id);
      }
    });

    test('takes up what lies in the clear beside what is encrypted', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.vault.moveAll();
      final before = NuvioRow.parse(await phone.rowOf('a')).fields;
      await phone.launch().mark('a', _form);
      final after = NuvioRow.parse(await phone.rowOf('a'));
      expect(after.sealed, {..._byName, ..._byForm});
      for (final name in _byName) {
        expect(after.fields[name] == before[name], isTrue, reason: name);
      }
      _expectWhole(await phone.vault.open('a'), _v2, 'both');
    });

    test('undoes no save that lands while it waits for the key', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      const saved = {'debridApiKey': 'made-up-newer', 'quality': '720p'};
      phone.secrets.before = (call) async {
        if (call != 'read' || phone.secrets.calls.length > 1) return;
        // Between the move's look at the row and its write.
        await phone.leave('a', saved);
      };
      await phone.vault.moveAll();
      _expectWhole(await phone.launch().open('a'), saved, 'the save');
      expect(await phone.sealedIn('a'), {'debridApiKey'});
    });

    test('brings no removed row back', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.leave('b', _v2);
      phone.secrets.before = (call) async {
        if (call == 'write') await phone.leave('a', null);
      };
      await phone.vault.moveAll();
      expect(await phone.rowOf('a'), isNull);
      expect(await phone.sealedIn('b'), _byName);
    });

    test('undoes nothing that lands just before its turn', () async {
      const saved = {'debridApiKey': 'made-up-newer', 'quality': '480p'};
      for (final isKeyKnown in [false, true]) {
        for (final isRemoved in [false, true]) {
          final phone = await _phone();
          if (isKeyKnown) await phone.vault.save('other', _v2);
          await phone.leave('a', _v2);
          phone.beforeRewrite = (row) => row == 'nuvio/a'
              ? phone.leave('a', isRemoved ? null : saved)
              : null;
          await phone.vault.moveAll();
          final where = 'known: $isKeyKnown, removed: $isRemoved';
          if (isRemoved) {
            expect(await phone.rowOf('a') == null, isTrue, reason: where);
          } else {
            _expectWhole(await phone.vault.open('a'), saved, where);
            expect(await phone.sealedIn('a'), {'debridApiKey'}, reason: where);
          }
        }
      }
    });

    test('takes off the disk what was replaced before it, too', () async {
      final phone = await _phone();
      await phone.vault.moveAll();
      expect(phone.drops, 0, reason: 'nothing is saved');
      await phone.leave('a', _v2);
      await phone.vault.moveAll();
      phone
        ..launch()
        ..drops = 0
        ..writes.clear();
      await phone.vault.moveAll();
      expect(phone.writes, isEmpty);
      expect(phone.drops, 1);
    });

    test('ends when it is told to, between two scrapers', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.leave('b', _v2);
      await phone.vault.moveAll(stop: () => phone.writes.isNotEmpty);
      expect(await phone.sealedIn('a'), _byName);
      expect(await phone.sealedIn('b'), isEmpty);
      await phone.vault.moveAll();
      expect(await phone.sealedIn('b'), _byName);
    });

    test('killed at any step leaves each value readable, and the next one '
        'ends it', () async {
      var steps = 0;
      for (; ; steps++) {
        final phone = _Phone();
        await phone.update();
        await phone.leave('a', _v2);
        await phone.leave('b', {..._v2, 'debridApiKey': 'made-up-of-b'});
        final power = _Power(steps);
        final vault = phone.launch(power: power);
        unawaited(vault.moveAll());
        await pumpEventQueue(times: 60);
        phone.secrets.before = null;
        for (final round in ['after the kill', 'after the next pass']) {
          final next = phone.launch();
          for (final (id, key) in [('a', null), ('b', 'made-up-of-b')]) {
            _expectWhole(await next.open(id), {
              ..._v2,
              'debridApiKey': ?key,
            }, '$round at step $steps, scraper $id');
          }
          await next.moveAll();
          expect(await phone.sealedIn('a'), _byName);
          expect(await phone.sealedIn('b'), _byName);
        }
        await phone.db.close();
        if (!power.wentOff) break;
      }
      // The key read, written, read back, and each row before and after.
      expect(steps, greaterThanOrEqualTo(7));
    });

    test('writes no row before the new key was read back, and has rested', () {
      fakeAsync((time) {
        final phone = _Phone();
        phone.update();
        time.flushMicrotasks();
        phone.launch(newKeyRests: const Duration(seconds: 1));
        phone.leave('a', _v2);
        time.flushMicrotasks();
        phone.vault.moveAll();
        time.elapse(const Duration(milliseconds: 900));
        expect(phone.secrets.calls, ['read', 'write']);
        expect(phone.writes, isEmpty);
        time.elapse(const Duration(milliseconds: 200));
        expect(phone.secrets.calls, ['read', 'write', 'read']);
        expect(phone.writes, ['nuvio/a']);
        phone.db.close();
        time.flushTimers();
      });
    });

    test('with a store that keeps nothing, or something else, leaves all as it '
        'was', () async {
      for (final fault in ['forgets', 'refuses writes', 'changes it']) {
        final phone = await _phone();
        await phone.leave('a', _v2);
        phone.secrets
          ..forgets = fault == 'forgets'
          ..refusesWrites = fault == 'refuses writes'
          ..before = (call) {
            if (fault == 'changes it' &&
                call == 'read' &&
                phone.secrets.held.isNotEmpty) {
              phone.secrets.held[_keyName] = NuvioValueKey.make().stored;
            }
          };
        await phone.vault.moveAll();
        expect(phone.writes, isEmpty, reason: fault);
        _expectWhole(await phone.launch().open('a'), _v2, fault);
        expect(phone.logs, hasLength(1), reason: fault);
      }
    });
  });

  group('a store that refuses', () {
    test(
      'from the start has a key made, as long as nothing is encrypted',
      () async {
        // The app's store keeps what it is refused, so its reads work after a
        // write; this one is like it.
        final phone = await _phone();
        phone.secrets.before = (call) {
          phone.secrets.refuses = call == 'read' && phone.secrets.held.isEmpty;
        };
        await phone.vault.save('a', const {'apiKey': 'made-up-first'});
        expect(await phone.sealedIn('a'), {'apiKey'});
        _expectWhole(await phone.launch().open('a'), const {
          'apiKey': 'made-up-first',
        }, 'the next launch');
      },
    );

    test('later leaves everything as it lies, and says so', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.leave('b', const {'quality': '720p'});
      await phone.vault.moveAll();
      await phone.leave('c', _v2);
      final rows = {
        for (final id in ['a', 'b', 'c']) id: await phone.rowOf(id),
      };
      final key = phone.secrets.held[_keyName];
      phone.launch();
      phone.secrets.refuses = true;

      final a = await phone.vault.open('a');
      expect(a.state, NuvioSettingsState.unreadable);
      expect(a.unread, _byName);
      expect(a.passwords, _byName);
      expect(a.values.keys.toSet().intersection(_byName), isEmpty);
      expect(a.values, hasLength(_v2.length - _byName.length));
      _expectWhole(await phone.vault.open('b'), const {
        'quality': '720p',
      }, 'one without a password');
      _expectWhole(await phone.vault.open('c'), _v2, 'one not moved yet');

      await phone.vault.moveAll();
      await phone.vault.mark('c', _form);
      for (final id in ['a', 'c']) {
        await expectLater(
          phone.vault.save(id, const {'apiKey': 'made-up-new'}),
          throwsA(isA<NuvioKeyUnreadable>()),
          reason: id,
        );
      }
      for (final MapEntry(key: id, value: row) in rows.entries) {
        expect(await phone.rowOf(id) == row, isTrue, reason: id);
      }
      expect(phone.secrets.held[_keyName] == key, isTrue);

      // It is back: everything is as it was, in this launch already.
      phone.secrets.refuses = false;
      _expectWhole(await phone.vault.open('a', anew: true), _v2, 'back again');
      await phone.vault.moveAll();
      expect(await phone.sealedIn('c'), {..._byName, ..._byForm});
      _expectWhole(await phone.vault.open('c'), _v2, 'moved at last');
      expect(phone.secrets.held[_keyName] == key, isTrue);
    });

    test('a save that needs no key goes on, and keeps the password as it '
        'lies', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.vault.moveAll();
      phone.launch();
      phone.secrets.refuses = true;
      await phone.vault.save('a', const {'quality': '720p', 'extra': 'x'});
      final after = await phone.vault.open('a');
      expect(after.state, NuvioSettingsState.unreadable);
      expect(after.unread, _byName);
      phone.secrets.refuses = false;
      _expectWhole(await phone.vault.open('a', anew: true), {
        'debridApiKey': _v2['debridApiKey'],
        'quality': '720p',
        'user_pin': _v2['user_pin'],
        'extra': 'x',
      }, 'back again');
    });

    test('that is silent holds a run up no longer than it is, and a second '
        'save waits for the first', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.leave('b', const {'apiKey': 'made-up-of-b'});
      await phone.vault.moveAll();
      phone.launch();
      final silence = phone.secrets.silence = Completer<void>();
      final order = <String>[];
      final opened = phone.vault.open('a').then((saved) {
        order.add('open');
        return saved;
      });
      final first = phone.vault
          .save('b', const {'apiKey': 'made-up-older'})
          .then((_) => order.add('older'));
      final second = phone.vault
          .save('b', const {'quality': '480p'}, remove: {'apiKey'})
          .then((_) => order.add('newer'));
      await pumpEventQueue(times: 60);
      expect(order, isEmpty);
      silence.complete();
      await Future.wait([first, second]);
      _expectWhole(await opened, _v2, 'the run');
      expect(order.where((what) => what != 'open'), ['older', 'newer']);
      _expectWhole(await phone.vault.open('b'), const {
        'quality': '480p',
      }, 'the newer save');
    });

    test('while one of two is saved: the other has its own still', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.leave('b', const {'apiKey': 'made-up-of-b'});
      await phone.vault.moveAll();
      phone.launch();
      phone.secrets.refuses = true;
      await expectLater(
        phone.vault.save('a', const {'apiKey': 'made-up-new'}),
        throwsA(isA<NuvioKeyUnreadable>()),
      );
      phone.secrets.refuses = false;
      _expectWhole(await phone.launch().open('b'), const {
        'apiKey': 'made-up-of-b',
      }, 'the other');
      _expectWhole(await phone.vault.open('a'), _v2, 'the one');
    });

    test('and "save anyway": a new key, and the others are missing', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.leave('b', const {'apiKey': 'made-up-of-b', 'quality': 'x'});
      await phone.vault.moveAll();
      phone.launch();
      // It takes writes, and won't say what it holds until it has had one.
      phone.secrets.before = (call) {
        phone.secrets.refuses =
            call == 'read' && !phone.secrets.calls.contains('write');
      };
      phone.secrets.calls.clear();
      const mine = {'debridApiKey': 'made-up-new', 'quality': '720p'};
      await phone.vault.save('a', mine, remove: {'user_pin'}, anyway: true);
      _expectWhole(await phone.vault.open('a'), mine, 'the one saved');
      final b = await phone.vault.open('b');
      expect(b.state, NuvioSettingsState.missing);
      expect(b.unread, {'apiKey'});
      expect(b.values['quality'] == 'x', isTrue);
      phone.secrets.before = null;
      phone.secrets.refuses = false;
      _expectWhole(await phone.launch().open('a'), mine, 'the next launch');
      expect((await phone.vault.open('b')).state, NuvioSettingsState.missing);
    });

    test(
      '"save anyway" makes no key when the store answers after all',
      () async {
        final phone = await _phone();
        await phone.leave('a', _v2);
        await phone.leave('b', const {'apiKey': 'made-up-of-b'});
        await phone.vault.moveAll();
        await phone.launch().save('a', const {
          'debridApiKey': 'made-up-new',
        }, anyway: true);
        expect(phone.secrets.count('write'), 1);
        _expectWhole(await phone.vault.open('b'), const {
          'apiKey': 'made-up-of-b',
        }, 'the other');
      },
    );

    test('that can not see all it holds says neither yes nor no', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.vault.moveAll();
      final key = phone.secrets.held.remove(_keyName)!;
      phone.launch(keyMayHide: () => true);
      expect(
        (await phone.vault.open('a')).state,
        NuvioSettingsState.unreadable,
      );
      await expectLater(
        phone.vault.save('b', const {'apiKey': 'made-up-new'}),
        throwsA(isA<NuvioKeyUnreadable>()),
      );
      expect(phone.secrets.held, isEmpty);
      phone.secrets.held[_keyName] = key;
      _expectWhole(await phone.launch().open('a'), _v2, 'the next launch');
    });

    test('a key that this version can not read is not written over', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.vault.moveAll();
      phone.secrets.held[_keyName] = 'v9:made-up';
      phone.launch();
      expect(
        (await phone.vault.open('a')).state,
        NuvioSettingsState.unreadable,
      );
      await expectLater(
        phone.vault.save('b', const {'apiKey': 'made-up-new'}),
        throwsA(isA<NuvioKeyUnreadable>()),
      );
      expect(phone.secrets.held[_keyName] == 'v9:made-up', isTrue);
    });

    test('and rows that can not be read: unreadable, never empty', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.db.close();
      final saved = await phone.vault.open('a');
      expect(saved.state, NuvioSettingsState.unreadable);
      expect(phone.logs, hasLength(1));
    });
  });

  group('missing, and never a wrong text:', () {
    Future<_Phone> sealed() async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.leave('b', const {'debridApiKey': 'made-up-of-b'});
      await phone.vault.moveAll();
      return phone;
    }

    test('a move makes no new one, so all is well when it is back', () async {
      final phone = await sealed();
      await phone.leave('c', _v2);
      final rows = [
        for (final id in ['a', 'b', 'c']) await phone.rowOf(id),
      ];
      final key = phone.secrets.held.remove(_keyName)!;
      phone.launch();
      await phone.vault.moveAll();
      await phone.vault.mark('a', _form);
      await phone.vault.mark('c', _form);
      expect(phone.secrets.held, isEmpty);
      for (final (index, id) in ['a', 'b', 'c'].indexed) {
        expect(await phone.rowOf(id) == rows[index], isTrue, reason: id);
      }
      phone.secrets.held[_keyName] = key;
      await phone.vault.moveAll();
      _expectWhole(await phone.vault.open('a'), _v2, 'a');
      _expectWhole(await phone.vault.open('c'), _v2, 'c');
      expect(await phone.sealedIn('c'), {..._byName, ..._byForm});
    });

    Future<void> expectMissing(
      _Phone phone,
      String id,
      Set<String> names,
    ) async {
      final saved = await phone.launch().open(id);
      expect(saved.state, NuvioSettingsState.missing);
      expect(saved.unread, names);
      expect(saved.values.keys.toSet().intersection(names), isEmpty);
    }

    test('the key is gone, and what is entered again is whole', () async {
      final phone = await sealed();
      phone.secrets.held.clear();
      await expectMissing(phone, 'a', _byName);
      // The store says that there is none, so a save needs no "anyway".
      const again = {'debridApiKey': 'made-up-again', 'user_pin': 111};
      await phone.vault.save('a', again);
      _expectWhole(await phone.launch().open('a'), again, 'entered again');
      await expectMissing(phone, 'b', {'debridApiKey'});
    });

    test('one of two is entered again: the other is missing still', () async {
      final phone = await sealed();
      phone.secrets.held.clear();
      await phone.launch().save('a', const {'debridApiKey': 'made-up-again'});
      final saved = await phone.launch().open('a');
      expect(saved.state, NuvioSettingsState.missing);
      expect(saved.unread, {'user_pin'});
      expect(saved.values['debridApiKey'] == 'made-up-again', isTrue);
      await phone.vault.save('a', saved.values, remove: {'user_pin'});
      expect((await phone.vault.open('a')).state, NuvioSettingsState.fine);
    });

    test('the key is another one', () async {
      final phone = await sealed();
      phone.secrets.held[_keyName] = NuvioValueKey.make().stored;
      await expectMissing(phone, 'a', _byName);
    });

    test('a value lies under another name, or in another scraper', () async {
      final phone = await sealed();
      final a = NuvioRow.parse(await phone.rowOf('a')).fields;
      final b = NuvioRow.parse(await phone.rowOf('b')).fields;
      String row(Map<String, Object?> fields, List<String> names) =>
          jsonEncode(['sealed', 1, fields, names]);
      await phone.leave(
        'a',
        row({...a, 'debridApiKey': a['user_pin']}, [..._byName]),
      );
      await expectMissing(phone, 'a', {'debridApiKey'});
      await phone.leave(
        'b',
        row({'debridApiKey': a['debridApiKey']}, ['debridApiKey']),
      );
      await expectMissing(phone, 'b', {'debridApiKey'});
      // Moved whole, row and all.
      await phone.leave('c', row(b, ['debridApiKey']));
      await expectMissing(phone, 'c', {'debridApiKey'});
    });

    test('the row is cut short, or bent', () async {
      final phone = await sealed();
      final row = (await phone.rowOf('a'))!;
      for (final (what, text) in [
        ('cut', row.substring(0, row.length - 2)),
        ('no names', '["sealed",1,{"debridApiKey":"AAAA"}]'),
        ('names of another kind', '["sealed",1,{"debridApiKey":"AAAA"},7]'),
        ('no version', '["sealed",null,{},[]]'),
      ]) {
        await phone.leave('a', text);
        final saved = await phone.launch().open('a');
        expect(saved.state, NuvioSettingsState.missing, reason: what);
        expect(saved.values, isEmpty, reason: what);
        await phone.vault.moveAll();
        expect(await phone.rowOf('a') == text, isTrue, reason: what);
      }
      for (final entry in ['"AAAA"', '7', 'null', '"no base 64"']) {
        await phone.leave(
          'a',
          '["sealed",1,{"debridApiKey":$entry},["debridApiKey"]]',
        );
        await expectMissing(phone, 'a', {'debridApiKey'});
      }
    });

    test('a later version wrote it: unreadable, and left alone', () async {
      final phone = await sealed();
      const later = '["sealed",2,"whatever"]';
      await phone.leave('a', later);
      final saved = await phone.launch().open('a');
      expect(saved.state, NuvioSettingsState.unreadable);
      await phone.vault.moveAll();
      await phone.vault.mark('a', _form);
      for (final values in [
        const {'debridApiKey': 'made-up-new'},
        const {'quality': '720p'},
      ]) {
        await expectLater(
          phone.vault.save('a', values),
          throwsA(isA<NuvioKeyUnreadable>()),
        );
      }
      expect(await phone.rowOf('a') == later, isTrue);
      await phone.vault.save('a', const {'quality': '720p'}, anyway: true);
      _expectWhole(await phone.vault.open('a'), const {
        'quality': '720p',
      }, 'saved anyway');
    });
  });

  group('a save', () {
    test('without a password never asks for a key, and is plain', () async {
      final phone = await _phone();
      const values = {'quality': '1080p', 'authMode': 'off', 'limit': 2};
      await phone.vault.save('a', values);
      expect(await phone.rowOf('a') == jsonEncode(values), isTrue);
      _expectWhole(await phone.vault.open('a'), values, 'plain');
      expect(phone.secrets.calls, isEmpty);
    });

    test('is one write, encrypted from the start, with the marks of the form '
        'or of the row', () async {
      final phone = await _phone();
      await phone.vault.mark('a', _form);
      const first = {'account': 'made-up-one', 'quality': '720p'};
      await phone.vault.save('a', first);
      expect(phone.writes, [NuvioSettingsRow.own(_slug, 'a').key]);
      expect(await phone.sealedIn('a'), {'account'});
      // The next launch has read no form.
      const second = {'account': 'made-up-two', 'quality': '720p'};
      await phone.launch().save('a', second);
      expect(await phone.sealedIn('a'), {'account'});
      _expectNone(await phone.rowOf('a'), ['made-up-two'], 'the row');
      _expectWhole(await phone.launch().open('a'), second, 'the second');
    });

    test('keeps the password it does not name, and takes out what it is '
        'told to', () async {
      final phone = await _phone();
      await phone.vault.save('a', _v2);
      await phone.launch().save('a', const {'quality': '480p'});
      _expectWhole(await phone.vault.open('a'), {
        'debridApiKey': _v2['debridApiKey'],
        'quality': '480p',
        'user_pin': _v2['user_pin'],
      }, 'both kept');
      await phone.vault.save(
        'a',
        const {'user_pin': ''},
        remove: {'debridApiKey'},
      );
      _expectWhole(await phone.vault.open('a'), const {
        'user_pin': '',
      }, 'both gone');
      expect(await phone.sealedIn('a'), isEmpty);
    });

    test(
      'killed at any step leaves the old settings or the new ones',
      () async {
        const old = {'apiKey': 'made-up-old', 'quality': '480p'};
        const next = {'apiKey': 'made-up-next', 'quality': '720p'};
        final seen = <String>{};
        for (final moved in [false, true]) {
          for (var steps = 0; ; steps++) {
            final phone = _Phone();
            await phone.update();
            await phone.leave('a', old);
            if (moved) await phone.vault.moveAll();
            final power = _Power(steps);
            unawaited(phone.launch(power: power).save('a', next));
            await pumpEventQueue(times: 60);
            phone.secrets.before = null;
            final saved = await phone.launch().open('a');
            final isNext = jsonEncode(saved.values) == jsonEncode(next);
            _expectWhole(saved, isNext ? next : old, 'step $steps, $moved');
            seen.add('$moved $isNext');
            await phone.db.close();
            if (!power.wentOff) break;
          }
        }
        expect(seen, hasLength(4));
      },
    );

    // The form knows of such a password (`NuvioSavedSettings.passwords`) and
    // can't show it, so it never names it.
    test('that does not name a password which still lies in the clear keeps '
        'it, whatever holds up the key', () async {
      const next = {'quality': '720p'};
      final holds = <String, Future<void> Function(_Phone)>{
        'the store is silent': (phone) async {
          phone.secrets.silence = Completer();
          unawaited(phone.vault.mark('a', const []));
          await pumpEventQueue();
        },
        'the store is locked': (phone) async => phone.secrets.refuses = true,
        'the key is a later version of the app\'s': (phone) async =>
            phone.secrets.held[_keyName] = 'made-up-no-key',
        'nobody has asked for it': (_) async {},
      };
      for (final MapEntry(key: why, value: hold) in holds.entries) {
        final phone = await _phone();
        await phone.leave('other', _v2);
        await phone.vault.moveAll();
        await phone.leave('a', _v2);
        final key = phone.secrets.held[_keyName]!;
        phone.launch();
        await hold(phone);

        await phone.vault.save('a', next);
        await pumpEventQueue(times: 60);
        final kept = {
          for (final name in ['debridApiKey', 'quality', 'user_pin'])
            name: next[name] ?? _v2[name],
        };
        final isHeld = why != 'nobody has asked for it';
        expect(
          await phone.sealedIn('a'),
          isHeld ? isEmpty : _byName,
          reason: why,
        );
        if (isHeld) _expectWhole(await phone.vault.open('a'), kept, why);

        // And it is encrypted once the key can be had.
        phone.secrets
          ..refuses = false
          ..held[_keyName] = key
          ..silence?.complete()
          ..silence = null;
        await pumpEventQueue();
        await phone.launch().moveAll();
        expect(await phone.sealedIn('a'), _byName, reason: why);
        _expectWhole(await phone.vault.open('a'), kept, '$why, later');
      }
    });

    test('lets a password go that nobody can read any more and the form does '
        'not have', () async {
      Future<_Phone> newPhone() async {
        final phone = await _phone();
        await phone.vault.save('a', const {
          'apiKey': 'made-up-old',
          'token': 'made-up-gone',
          'quality': '1080p',
        });
        phone.secrets.held.clear();
        phone.launch();
        expect((await phone.vault.open('a')).unread, {'apiKey', 'token'});
        return phone;
      }

      var phone = await newPhone();
      const entered = {'apiKey': 'made-up-new', 'quality': '720p'};
      await phone.vault.save('a', entered, form: {'apiKey', 'quality'});
      _expectWhole(await phone.vault.open('a'), entered, 'entered again');

      phone = await newPhone();
      await phone.vault.save('a', entered);
      final saved = await phone.vault.open('a');
      expect(saved.state, NuvioSettingsState.missing, reason: 'no form given');
      expect(saved.unread, {'token'});

      phone = await newPhone();
      await phone.vault.save(
        'a',
        const {'quality': '720p'},
        form: {'apiKey', 'quality'},
      );
      expect((await phone.vault.open('a')).unread, {
        'apiKey',
      }, reason: 'the form still asks for it');

      phone = await newPhone();
      await phone.vault.save('a', const {'quality': '720p'}, form: {'quality'});
      _expectWhole(await phone.vault.open('a'), const {
        'quality': '720p',
      }, 'a form without passwords');
      expect(phone.secrets.held, isEmpty, reason: 'it takes no key');
    });

    test('keeps one that the form does not have while it can be read, or may '
        'be again', () async {
      final phone = await _phone();
      const saved = {'apiKey': 'made-up-one', 'token': 'made-up-two'};
      await phone.vault.save('a', saved);
      await phone.vault.save('a', const {}, form: {'apiKey'});
      _expectWhole(await phone.vault.open('a'), saved, 'the key is there');
      phone.launch();
      phone.secrets.refuses = true;
      await phone.vault.save('a', const {}, form: {'apiKey'});
      phone.secrets.refuses = false;
      _expectWhole(await phone.launch().open('a'), saved, 'it was locked');
    });

    test('that fails says so, and changes nothing', () async {
      final phone = await _phone();
      await phone.vault.save('a', _v2);
      final row = await phone.rowOf('a');
      await expectLater(
        phone.vault.save('a', {'apiKey': Object()}),
        throwsA(isA<JsonUnsupportedObjectError>()),
      );
      expect(await phone.rowOf('a') == row, isTrue);
      final other = await _phone();
      other.secrets.refusesWrites = true;
      await expectLater(
        other.vault.save('a', const {'apiKey': 'made-up'}),
        throwsA(isA<StateError>()),
      );
      expect(await other.rowOf('a'), isNull);
    });
  });

  group('the question for the key', () {
    test('is asked once by all that run, and again by a form or after a '
        'while', () async {
      final phone = await _phone();
      final ids = [for (var i = 0; i < 6; i++) 'scraper$i'];
      for (final id in ids) {
        await phone.leave(id, _v2);
      }
      await phone.vault.moveAll();
      phone.launch();
      phone.secrets
        ..refuses = true
        ..calls.clear();
      final start = DateTime(2026, 12, 24);
      Future<void> title() async {
        for (final saved in await Future.wait(ids.map(phone.vault.open))) {
          expect(saved.state, NuvioSettingsState.unreadable);
        }
      }

      await withClock(Clock.fixed(start), () async {
        await title();
        expect(phone.secrets.count('read'), 1);
        await title();
        await phone.vault.mark(ids.first, _form);
        await phone.vault.moveAll();
        expect(phone.secrets.count('read'), 1, reason: 'the next title');
        await phone.vault.open(ids.first, anew: true);
        expect(phone.secrets.count('read'), 2, reason: 'a form');
      });
      await withClock(
        Clock.fixed(start.add(const Duration(minutes: 5))),
        title,
      );
      expect(phone.secrets.count('read'), 3, reason: 'later');
      phone.secrets.refuses = false;
      await phone.vault.open(ids.first, anew: true);
      _expectWhole(await phone.vault.open(ids.last), _v2, 'for all of them');
    });

    test('that is answered too late is asked again by the next run', () async {
      final phone = await _phone();
      await phone.leave('a', _v2);
      await phone.vault.moveAll();
      phone.launch();
      phone.secrets.before = (_) => throw TimeoutException('made up');
      final late = await phone.vault.open('a');
      expect(late.state, NuvioSettingsState.unreadable);
      phone.secrets.before = null;
      _expectWhole(await phone.vault.open('a'), _v2, 'back again');
    });
  });

  group('a removal', () {
    test('is not undone by a save that waited for the key', () async {
      final phone = await _phone();
      final repositories = ExtensionRepositoryStore(phone.db);
      Future<void> become(String state) =>
          repositories.setState(ExtensionSystem.nuvio, _repo, state);
      await phone.leave('a', const {'quality': '1080p'});
      phone.secrets.silence = Completer();
      final saving = phone.vault.save('a', _v2);
      await pumpEventQueue();
      expect(phone.secrets.calls, isNotEmpty, reason: 'it waits');
      await become(ExtensionRepository.removedState);
      phone.secrets.silence!.complete();
      phone.secrets.silence = null;
      await saving;
      expect(phone.writes, isEmpty);
      expect(await phone.rowOf('a') == null, isTrue);
      // Added again, a later one is a new one.
      await become(ExtensionRepository.activeState);
      await phone.vault.save('a', _v2);
      _expectWhole(await phone.vault.open('a'), _v2, 'saved again');
    });

    test('takes what v2 left once nobody shares it, and leaves the '
        'key', () async {
      final phone = await _phone(also: _other);
      for (final id in ['mine', 'shared', 'dropped']) {
        await phone.leave(id, _v2);
      }
      await ExtensionDataStore(phone.db).set('com.example:apiKey', 'made-up');
      await phone.vault.moveAll();
      phone.drops = 0;

      Future<List<String>> left() async => [
        for (final row in await NuvioSettingsStore(phone.db).rows()) row.key,
      ];
      await phone.vault.all.dropUnshared();
      expect(await left(), hasLength(3), reason: 'nobody was removed');
      expect(phone.drops, 0);

      await ExtensionRepositoryStore(phone.db).setState(
        ExtensionSystem.nuvio,
        _other,
        ExtensionRepository.removedState,
      );
      await phone.vault.all.dropUnshared(removed: _other);
      expect(await left(), hasLength(3), reason: 'the one there may list any');
      expect(phone.drops, 1, reason: 'what went with it is off the disk');
      await NuvioSettingsStore(phone.db).settle({
        _repo: ['shared', 'other'],
      });
      await phone.vault.all.dropUnshared();
      expect(await left(), ['nuvio/shared']);
      expect(phone.drops, 2, reason: 'and so are they');
      await phone.vault.all.dropUnshared();
      expect(phone.drops, 2);

      expect(
        await ExtensionDataStore(phone.db).get('com.example:apiKey') != null,
        isTrue,
      );
      expect(phone.secrets.held.keys, [_keyName]);
      _expectWhole(await phone.vault.open('shared'), _v2, 'the shared one');
    });
  });

  group('nothing secret', () {
    test('in a line of the log, a text of an object, or an error', () async {
      final phone = await _phone();
      final secrets = [
        ..._secretsOf({..._byName, ..._byForm}),
        'made-up-new',
      ];
      await phone.leave('a', _v2);
      phone.secrets.refusesWrites = true;
      await phone.vault.moveAll();
      phone.secrets.refusesWrites = false;
      await phone.vault.mark('a', _form);
      final said = <String>[
        '${await phone.vault.open('a')}',
        '${phone.vault}',
        '${NuvioRow.parse(await phone.rowOf('a'))}',
        '${NuvioValueKey.parse(phone.secrets.held[_keyName]!)}',
      ];
      phone.launch();
      phone.secrets.refuses = true;
      said.add('${await phone.vault.open('a')}');
      try {
        await phone.vault.save('a', const {'apiKey': 'made-up-new'});
      } on Object catch (error) {
        said.add('$error');
      }
      await phone.db.close();
      await phone.vault.open('a');
      await phone.vault.moveAll();
      expect(phone.logs, hasLength(3));
      _expectNone([...said, ...phone.logs].join('\n'), [
        ...secrets,
        phone.secrets.held[_keyName],
      ], 'what is said');
    });

    test(
      'what a run has to keep to itself: its passwords, however short',
      () async {
        final phone = await _phone();
        const values = {
          'pin': '739',
          'code': 'ab1',
          'keys': ['x1', 42],
          'quality': '4K',
          'authMode': 'off',
          'password2': ' z ',
        };
        List<String> secrets() => phone.vault.secretsIn('a', values);
        expect(
          secrets().toSet().difference({'739', 'x1', '42', ' z '}),
          isEmpty,
        );
        expect(secrets(), hasLength(4));
        await phone.vault.mark('a', const [
          NuvioSettingsField(type: 'text', key: 'code', isPassword: true),
        ]);
        expect(secrets(), hasLength(5));
        // A launch that has read no form knows it from the row.
        await phone.vault.save('a', values);
        phone.launch();
        expect(secrets(), hasLength(4));
        await phone.vault.open('a');
        expect(secrets(), hasLength(5));
      },
    );
  });

  group('the UI isolate', () {
    test('works on a small row itself, within a fifth of a frame', () {
      final key = NuvioValueKey.make();
      final values = {
        for (var i = 0; i < 8; i++) 'apiKey$i': 'made-up-key-$i' * 5,
      };
      final row = NuvioRow.parse(jsonEncode(values));
      late String text;
      expect(jsonEncode(values).length, lessThan(1024));
      Duration least(void Function() work) =>
          [for (var i = 0; i < 20; i++) threadTime(work)]
              .reduce((a, b) => a < b ? a : b);
      final sealing = least(
        () => text = row.sealing(values.keys, key, scraperId: 'a').text,
      );
      final opening = least(
        () => NuvioRow.parse(text).opened(key, scraperId: 'a'),
      );
      expect(sealing, lessThan(kFrameBudget ~/ 5));
      expect(opening, lessThan(kFrameBudget ~/ 5));
    });

    test('has a worker do a long one, to the letter', () async {
      final phone = await _phone();
      final values = {
        for (var i = 0; i < 40; i++) 'apiKey$i': 'made-up-long-$i' * 40,
        'quality': '1080p',
      };
      await phone.leave('a', values);
      debugNuvioRowsAway = 0;
      await phone.vault.moveAll();
      expect(debugNuvioRowsAway, 2, reason: 'before the key, and with it');
      expect(await phone.sealedIn('a'), hasLength(40));
      _expectWhole(await phone.launch().open('a'), values, 'moved');
      final saved = {...values, 'apiKey0': 'made-up-other'};
      await phone.vault.save('a', saved);
      _expectWhole(await phone.vault.open('a'), saved, 'saved');
      expect(debugNuvioRowsAway, greaterThan(4));
    });
  });
}
