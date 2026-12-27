// The settings form of a Nuvio scraper as the app is wired (plan 6G, 6G-R6 and
// 6G-R1): what is saved first and its script after it, for so long and no longer;
// what a save writes, and what its next run gets of it; a keychain that lost its
// key, refuses or stays silent. The scripts run in real workers on the host's
// QuickJS library.
//
// Every value is made up. One that stands for a password is compared as a truth
// value, and a test says where one was found, never what.
@Timeout(Duration(seconds: 90))
library;

import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:isolate' show Isolate, SendPort;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionIds, isDataStoreFull;
import 'package:sky_extensions/sky_extensions.dart';
// Only a channel of the worker's own can hang it, and the app gives it none.
// ignore: implementation_imports
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show debugExtraChannels;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        extensionDataStoreProvider,
        extensionFailureStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/extensions/extension_form.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider;
import 'package:skystream/common/extensions/form_more.dart';
import 'package:skystream/common/extensions/nuvio_form.dart';
import 'package:skystream/common/extensions/nuvio_passwords.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show
        nuvioCodeStoreProvider,
        nuvioRuntimeProvider,
        nuvioSettingsVaultProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import 'support/expect_settings.dart';
import 'support/nuvio_form_app.dart';

const _hidden = 'made-up-long-one';
const _typed = 'made-up-new-one';

const _values = <String, Object?>{
  'host': 'https://one.test',
  'password': _hidden,
};

/// Its form says in a note whether it was given the password, and its one stream
/// is named by its settings.
const _site = r'''
module.exports = {
  getStreams: function () {
    return [{ url: 'https://cdn.test/s', name: JSON.stringify(SCRAPER_SETTINGS) }];
  },
  onSettings: function () {
    return [
      { type: 'info', label: SCRAPER_SETTINGS.password ? 'with it' : 'without it' },
      { type: 'text', key: 'host', label: 'Host', defaultValue: 'https://own.test' },
      { type: 'text', key: 'password', label: 'Pass', isPassword: true },
      { type: 'toggle', key: 'hd', label: 'Only HD', defaultValue: true }
    ];
  }
};
''';

const _fails = r'''
module.exports = {
  getStreams: function () { return []; },
  onSettings: function () { throw new Error('nothing today'); }
};
''';

const _hasNone = r'''
module.exports = { getStreams: function () { return []; } };
''';

const _askMode = r'''
module.exports = {
  getStreams: function () {
    return [{ url: 'https://cdn.test/s', name: JSON.stringify(SCRAPER_SETTINGS) }];
  },
  onSettings: function () {
    return [{
      type: 'select', key: 'pinMode', label: 'Ask for the PIN',
      defaultValue: 'ask', options: ['ask', 'never']
    }];
  }
};
''';

/// No word of it but its label says that it is a password.
const _onlyLabelled = r'''
module.exports = {
  getStreams: function () {
    return [{ url: 'https://cdn.test/s', name: JSON.stringify(SCRAPER_SETTINGS) }];
  },
  onSettings: function () {
    return [{ type: 'text', key: 'entry', label: 'Password' }];
  }
};
''';

/// A run of it keeps its worker busy for longer than anybody waits here.
const _spins = '''
module.exports = {
  getStreams: function () {
    sendMessage('test_spin', JSON.stringify({ ms: 4000 }));
    return [];
  },
  onSettings: function () { return []; }
};
''';

/// [jsWorkerMain] with `test_spin`, which spins in Dart for the milliseconds it is
/// given: no deadline can stop that, so the pool gives the worker up.
void _spinningWorkerMain(SendPort events) {
  debugExtraChannels = {
    'test_spin': (args) {
      final ms = (args! as Map<Object?, Object?>)['ms']! as int;
      final watch = Stopwatch()..start();
      while (watch.elapsedMilliseconds < ms) {}
      return 'spun';
    },
  };
  jsWorkerMain(events);
}

/// The app's pool, but one that takes a worker for hung after a moment.
JsPool _impatientPool(Ref ref) => JsPool(
  scheduler: ref.read(extensionSchedulerProvider),
  limits: ref.read(deviceFactsProvider).limits,
  bridge: MainBridge(
    http: AppExtensionHttp(() => ref.read(skyDioProvider)),
    clearance: const AppClearanceAccess(),
    data: ref.read(extensionDataStoreProvider),
  ),
  failures: ref.read(extensionFailureStoreProvider),
  reportError: (worker, error, stack) {},
  spawnWorker:
      (events, {required onExit, required onError, required debugName}) =>
          Isolate.spawn(
            _spinningWorkerMain,
            events,
            onExit: onExit,
            onError: onError,
            errorsAreFatal: true,
            debugName: debugName,
          ),
  wedgeGrace: const Duration(milliseconds: 300),
  wedgeConfirmation: const Duration(milliseconds: 300),
);

/// The app's runtime on it, with half a second for a run.
NuvioRuntime _impatientRuntime(Ref ref) => NuvioRuntime(
  pool: ref.read(jsPoolProvider),
  scheduler: ref.read(extensionSchedulerProvider),
  http: AppExtensionHttp(() => ref.read(skyDioProvider)),
  vault: ref.read(nuvioSettingsVaultProvider),
  code: ref.read(nuvioCodeStoreProvider),
  tmdbKey: () => '',
  platform: 'android',
  ramClass: ref.read(deviceFactsProvider).ramClass,
  runBudget: const Duration(milliseconds: 500),
);

String _noteIn(ExtensionForm form) =>
    form.more!.fields['host']!.over.single.text;

void _expectNoLogOf(List<String> passwords) {
  for (final (at, entry) in talker.history.indexed) {
    final said = entry.generateTextMessage();
    expect(passwords.any(said.contains), isFalse, reason: 'a value in log $at');
  }
}

/// Leaves [db] no room for another page.
Future<void> _fill(AppDatabase db) async {
  final pages = (await db.customSelect('PRAGMA page_count').getSingle())
      .read<int>('page_count');
  await db.customSelect('PRAGMA max_page_count = $pages').get();
}

void main() {
  test('it opens at once with nothing, and then with the whole', () async {
    final app = await NuvioFormApp.start();
    final [id] = app.install({'a': _site});
    await app.leave('a', _values);
    final forms = await app.formsOf(id);
    expect(forms, hasLength(2));
    final [first, last] = forms;
    expect(first.asksScript, isTrue);
    expect(first.form.fields, isEmpty);
    expect(first.form.complete, isFalse);
    expect(first.form.fault, isNull);
    expect(first.more, isNotNull);
    expect(last.form.complete, isTrue);
    expect(last.form.fields.map((field) => field.key), [
      'host',
      'password',
      'hd',
    ]);
    expect(_noteIn(last), 'with it');
    expect(last.more!.fields['password']!.password, FormPassword.saved);
    expect(last.more!.isInTheOpen, isFalse);
    expect(
      '$last ${last.more} ${last.form} ${last.values}'.contains(_hidden),
      isFalse,
    );
    _expectNoLogOf([_hidden]);
  });

  test(
    'a keychain that is unlocked by now gives its key to the script',
    () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      await app.leave('a', _values);
      app.keychain.refuses = true;
      expect(await app.runs(id), isFalse);
      app.keychain.refuses = false;
      final form = (await app.formsOf(id)).last;
      expect(form.more!.trouble, isNull);
      expect(
        _noteIn(form),
        'with it',
        reason: 'the script ran before the store',
      );
    },
  );

  group('it ends after its time', () {
    const patience = Duration(milliseconds: 400);

    Future<NuvioFormPart> endOf(
      NuvioFormApp app,
      ExtensionId id,
      CallScope scope,
    ) => nuvioFormOf(
      id,
      runtime: app.runtime,
      scope: scope,
      isInTheOpen: () => false,
      patience: patience,
    ).last;

    test('which is 20 seconds', () {
      expect(kNuvioFormPatience, const Duration(seconds: 20));
    });

    test('while a script is fetched', () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      app.web.holds = Completer();
      final scope = CallScope();
      final (:form, values: _, :more) = await endOf(app, id, scope);
      expect(form.fault, isA<ExtensionTimedOut>());
      expect(form.complete, isFalse);
      expect(more.isUnread, isFalse);
      expect(scope.isCancelled, isTrue);
    });

    test('while a keychain asks the person, and no script runs then', () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      await app.leave('a', _values);
      app.keychain.silence = Completer();
      final (:form, values: _, more: _) = await endOf(app, id, CallScope());
      expect(form.fault, isA<ExtensionTimedOut>());
      app.keychain.silence!.complete();
      app.keychain.silence = null;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(app.web.asked, isEmpty);
    });
  });

  test('a close ends what it waits for', () async {
    final app = await NuvioFormApp.start();
    final [id] = app.install({'a': _site});
    app.web.holds = Completer();
    final open = app.container.listen(extensionFormProvider(id), (_, _) {});
    while (app.web.asked.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(app.web.givenUp, 0);
    open.close();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(app.web.givenUp, 1);
  });

  test('a script that fails says why, and what is saved stays', () async {
    final app = await NuvioFormApp.start();
    final [id] = app.install({'a': _fails});
    await app.leave('a', _values);
    final before = await app.rowOf('a');
    final form = (await app.formsOf(id)).last;
    expect(form.form.fault, isA<ExtensionFailed>());
    expect(form.form.fields, isEmpty);
    expect(form.more!.isUnread, isFalse);
    expect(await app.rowOf('a') == before, isTrue);
  });

  test('one that hung twice gets no other try before a restart', () async {
    final app = await NuvioFormApp.start(
      overrides: [
        jsPoolProvider.overrideWith(_impatientPool),
        nuvioRuntimeProvider.overrideWith(_impatientRuntime),
      ],
    );
    final [id] = app.install({'own': _spins});
    expect((await app.formsOf(id)).last.isLeftAlone, isFalse);
    for (var hung = 1; hung <= 2; hung++) {
      await app.runtime.test(id, scope: CallScope());
    }
    final form = (await app.formsOf(id)).last;
    expect(form.form.fault, isA<ExtensionCrashed>());
    expect(form.isLeftAlone, isTrue);
  });

  test('one without a form has none', () async {
    final app = await NuvioFormApp.start();
    final [id] = app.install({'a': _hasNone});
    final form = (await app.formsOf(id)).last;
    expect(form.form.complete, isTrue);
    expect(form.form.fields, isEmpty);
    expect(form.more!.fields, isEmpty);
  });

  test('a start without extensions makes no runtime for it', () async {
    final app = await NuvioFormApp.start(
      decision: const SafeStartDecision(skipExtensions: true, failedStarts: 2),
    );
    final id = ExtensionIds.nuvio(NuvioFormApp.repository, 'a');
    final [form] = await app.formsOf(id);
    expect(form.asksScript, isFalse);
    expect(form.more, isNotNull);
    expect(app.container.read(nuvioRuntimeProvider.exists), isFalse);
    expect(app.keychain.asked, 0);
  });

  test('it opens and saves while Nuvio is off', () async {
    final app = await NuvioFormApp.start();
    final [id] = app.install({'a': _site});
    app.runtime.setEnabled(false);
    expect(await app.save(id, const {'host': 'https://two.test'}), isTrue);
    final saved = await app.runtime.settingsOf(id);
    expect(saved.values['host'], 'https://two.test');
  });

  group('a save', () {
    test('writes the defaults too, and the next run gets it all', () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      expect(await app.save(id, const {'password': _typed}), isTrue);
      final saved = await app.runtime.settingsOf(id);
      expect(saved.values.keys, unorderedEquals(['host', 'password', 'hd']));
      expect(saved.values['host'], 'https://own.test');
      expect(saved.values['hd'], isTrue);
      expect(saved.values['password'] == _typed, isTrue);
      expect((await app.rowOf('a'))!.contains(_typed), isFalse);
      expect((await app.seenBy(id))!.contains(_typed), isTrue);
      _expectNoLogOf([_typed]);
    });

    test('keeps a password that it does not show', () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      await app.leave('a', {..._values, 'token': 'made-up-third-one'});
      await app.save(id, const {'host': 'https://two.test'});
      final saved = await app.runtime.settingsOf(id);
      expect(saved.values['host'], 'https://two.test');
      expect(saved.values['password'] == _hidden, isTrue);
      expect(saved.values['token'] == 'made-up-third-one', isTrue);
    });

    test('takes away the one that is to go, and no other', () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      await app.leave('a', {..._values, 'token': 'made-up-third-one'});
      await app.save(id, const {'password': ''});
      final saved = await app.runtime.settingsOf(id);
      expect(saved.values.containsKey('password'), isFalse);
      expect(saved.values['token'] == 'made-up-third-one', isTrue);
      expect(saved.state, NuvioSettingsState.fine);
    });

    test('reads a form anew that is still open', () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      final given = <ExtensionForm>[];
      final open = app.container.listen(extensionFormProvider(id), (_, next) {
        if (next case AsyncData(:final value, isLoading: false)
            when value.form.complete) {
          given.add(value);
        }
      });
      Future<void> until(int count) async {
        while (given.length < count) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }

      await until(1);
      await app.container.read(saveExtensionFormProvider)(
        given.last,
        const SkyStreamFormEdits(fields: {'host': 'https://two.test'}),
      );
      await until(2);
      expect(
        given.last.values.of(given.last.form, given.last.form.fields.first),
        'https://two.test',
      );
      open.close();
    });
  });

  group('a save of a form that nobody touched takes nothing away', () {
    // What each is called says why it is a password, or why it is none.
    const fields = [
      {'type': 'text', 'key': 'byForm', 'label': 'A', 'isPassword': true},
      {'type': 'text', 'key': 'byFormNo', 'label': 'B', 'isPassword': true},
      {
        'type': 'number',
        'key': 'byFormNumber',
        'label': 'C',
        'isPassword': true,
      },
      {'type': 'text', 'key': 'apiKey', 'label': 'D'},
      {'type': 'text', 'key': 'keyNo', 'label': 'E'},
      {'type': 'text', 'key': 'keyZero', 'label': 'F'},
      {'type': 'number', 'key': 'pin', 'label': 'G'},
      {'type': 'number', 'key': 'pinOne', 'label': 'H'},
      {'type': 'text', 'key': 'tokenTrue', 'label': 'I'},
      {'type': 'text', 'key': 'tokenList', 'label': 'J'},
      {'type': 'text', 'key': 'tokenMap', 'label': 'K'},
      {'type': 'text', 'key': 'tokens', 'label': 'L'},
      {'type': 'text', 'key': 'tokenNull', 'label': 'M'},
      {'type': 'text', 'key': 'tokenBlank', 'label': 'N'},
      {'type': 'text', 'key': 'byLabel', 'label': 'Password'},
      {'type': 'text', 'key': 'byLabelNo', 'label': 'Your PIN'},
      {'type': 'number', 'key': 'byLabelNumber', 'label': 'PIN'},
      {'type': 'toggle', 'key': 'secretSwitch', 'label': 'O'},
      {
        'type': 'select',
        'key': 'secretMode',
        'label': 'P',
        'options': ['ask', 'never'],
      },
      {
        'type': 'select',
        'key': 'secretOfNone',
        'label': 'Q',
        'options': <String>[],
      },
      {'type': 'text', 'key': 'host', 'label': 'R'},
    ];
    const values = <String, Object?>{
      'byForm': 'made-up-form-one',
      'byFormNo': 'no',
      'byFormNumber': 217,
      'apiKey': 'made-up-key-one',
      'keyNo': 'off',
      'keyZero': '0',
      'pin': 834,
      'pinOne': 1,
      'tokenTrue': true,
      'tokenList': <Object?>[],
      'tokenMap': <String, Object?>{},
      'tokens': ['made-up-first', 'made-up-second'],
      'tokenNull': null,
      'tokenBlank': ' ',
      'byLabel': 'made-up-label-one',
      'byLabelNo': '1',
      'byLabelNumber': 562,
      'secretSwitch': true,
      'secretMode': 'never',
      'secretOfNone': 'made-up-choice',
      'host': 'https://one.test',
      'notOnTheForm': 1.0,
      'tokenNotOnTheForm': 'made-up-other',
      'keyNotOnTheForm': 'yes',
    };

    for (final isSealed in [true, false]) {
      for (final answers in [true, false]) {
        test('that lay ${isSealed ? 'encrypted' : 'in the clear'}, with a '
            'keychain that ${answers ? 'answers' : 'refuses'}', () async {
          final app = await NuvioFormApp.start();
          final [id] = app.install({
            'a':
                '''
module.exports = {
  getStreams: function () {
    return [{ url: 'https://cdn.test/s', name: JSON.stringify(SCRAPER_SETTINGS) }];
  },
  onSettings: function () { return ${jsonEncode(fields)}; }
};
''',
          });
          await (isSealed
              ? app.leave('a', values)
              : app.leaveOpen('a', values));
          for (final time in ['once', 'twice']) {
            app.keychain.refuses = !answers;
            final form = (await app.formsOf(id)).last;
            expect(form.form.complete, isTrue);
            expect(
              form.form.fields.map((field) => field.key).toSet(),
              {for (final field in fields) field['key']}
                ..remove('secretOfNone'),
            );
            // Also where the keychain refuses: what it hides isn't named, so there
            // is nothing to encrypt.
            expect(await app.saveAll(form), isTrue);
            app.keychain.refuses = false;
            final saved = await app.runtime.settingsOf(id);
            expect(saved.state, NuvioSettingsState.fine);
            // JavaScript writes 1.0 as 1, so the row is what tells the types.
            expectSettings(saved.values, values, when: 'saved $time');
            final seen = jsonDecode((await app.seenBy(id))!) as Map;
            expect(equals(values).matches(seen, {}), isTrue);
          }
        });
      }
    }
  });

  test('a password that only its label tells is encrypted once its form was '
      'open', () async {
    final app = await NuvioFormApp.start();
    final [id] = app.install({'own': _onlyLabelled});
    await app.leaveOpen('own', const {'entry': _hidden});
    expect((await app.rowOf('own'))!.contains(_hidden), isTrue);
    final form = (await app.formsOf(id)).last;
    expect(form.more!.fields['entry']!.password, FormPassword.saved);
    for (var i = 0; i < 400; i++) {
      if (!(await app.rowOf('own'))!.contains(_hidden)) break;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect((await app.rowOf('own'))!.contains(_hidden), isFalse);
    expect((await app.seenBy(id))!.contains(_hidden), isTrue);
  });

  test(
    'a save that there is no room for says so, and leaves what was saved',
    () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'own': _site});
      expect(await app.save(id, const {'host': 'https://two.test'}), isTrue);
      final before = await app.rowOf('own');
      final db = app.container.read(appDatabaseProvider);
      await _fill(db);
      await expectLater(
        app.save(id, {'host': 'x' * 1024 * 1024}),
        throwsA(predicate(isDataStoreFull, 'one that says there is no room')),
      );
      expect(await app.rowOf('own') == before, isTrue);
    },
  );

  group('a phone that was set up from a backup', () {
    test('says which password is gone, and one save brings it back', () async {
      final app = await NuvioFormApp.start();
      final [a, b] = app.install({'a': _site, 'b': _site});
      await app.leave('a', _values);
      await app.leave('b', _values);
      app.loseKey();
      Set<ExtensionId> known() =>
          app.container.read(nuvioPasswordsMissingProvider);
      expect(known(), isEmpty, reason: 'nobody has asked yet');
      expect(await app.runs(a), isFalse);
      await pumpEventQueue();
      expect(known(), {a});

      final form = (await app.formsOf(b)).last;
      expect(form.more!.trouble, FormPassword.lost);
      expect(form.more!.fields['password']!.password, FormPassword.lost);
      expect(_noteIn(form), 'without it');
      await pumpEventQueue();
      expect(known(), {a, b});

      // Without the password it is as it was.
      await app.save(b, const {'host': 'https://two.test'});
      await pumpEventQueue();
      expect(known(), {a, b});
      expect(await app.runs(b), isFalse);

      await app.save(b, const {'password': _typed});
      await pumpEventQueue();
      expect(known(), {a});
      expect((await app.seenBy(b))!.contains(_typed), isTrue);
      expect(
        (await app.runtime.settingsOf(b)).values['host'],
        'https://two.test',
      );
    });

    test('has a choice that only its name made a secret as it is', () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _askMode});
      await app.leave('a', const {'pinMode': 'never'});
      expect((await app.rowOf('a'))!.contains('never'), isFalse);
      app.loseKey();
      final form = (await app.formsOf(id)).last;
      expect(form.form.fields.single.type, SkyStreamSettingType.select);
      expect(form.more!.fields['pinMode']!.password, isNull);
      expect(form.values.of(form.form, form.form.fields.single), 'ask');
      expect(await app.save(id), isTrue, reason: 'nothing was changed');
      expect((await app.runtime.settingsOf(id)).state, NuvioSettingsState.fine);
      expect(await app.seenBy(id) == '{"pinMode":"ask"}', isTrue);
    });
  });

  group('a keychain that refuses', () {
    test('has the save write nothing, and anyway writes it', () async {
      final app = await NuvioFormApp.start();
      final [a, b] = app.install({'a': _site, 'b': _site});
      await app.leave('a', _values);
      await app.leave('b', _values);
      app.keychain.refuses = true;
      final before = await app.rowOf('a');
      final form = (await app.formsOf(a)).last;
      expect(form.more!.trouble, FormPassword.shut);
      expect(form.more!.fields['password']!.password, FormPassword.shut);
      expect(app.container.read(nuvioPasswordsMissingProvider), isEmpty);

      const edits = SkyStreamFormEdits(fields: {'password': _typed});
      Object? thrown;
      try {
        await app.container.read(saveExtensionFormProvider)(form, edits);
      } on Object catch (error) {
        thrown = error;
      }
      expect(thrown, isA<FormKeyShut>());
      expect('$thrown'.contains(_typed), isFalse);
      expect(await app.rowOf('a') == before, isTrue);

      expect(await (thrown! as FormKeyShut).anyway(form, edits), isTrue);
      await pumpEventQueue();
      expect(app.container.read(nuvioPasswordsMissingProvider), {
        b,
      }, reason: 'the dot says it before the other one runs');
      expect((await app.seenBy(a))!.contains(_typed), isTrue);
      expect(
        (await app.runtime.settingsOf(b)).state,
        NuvioSettingsState.missing,
        reason: 'the price that the page says',
      );
      _expectNoLogOf([_hidden, _typed]);
    });

    test('says whom it cost their passwords when the device is full', () async {
      final app = await NuvioFormApp.start();
      final [a, b] = app.install({'a': _site, 'b': _site});
      await app.leave('a', _values);
      await app.leave('b', _values);
      app.keychain.refuses = true;
      final form = (await app.formsOf(a)).last;
      final edits = SkyStreamFormEdits(
        fields: {'password': _typed, 'host': 'x' * 1024 * 1024},
      );
      Object? thrown;
      try {
        await app.container.read(saveExtensionFormProvider)(form, edits);
      } on Object catch (error) {
        thrown = error;
      }
      expect(thrown, isA<FormKeyShut>());
      await _fill(app.container.read(appDatabaseProvider));
      await expectLater(
        (thrown! as FormKeyShut).anyway(form, edits),
        throwsA(predicate(isDataStoreFull, 'says that the device is full')),
      );
      await pumpEventQueue();
      final missing = app.container.read(nuvioPasswordsMissingProvider);
      for (final id in [a, b]) {
        final state = (await app.runtime.settingsOf(id)).state;
        expect(
          missing.contains(id),
          state == NuvioSettingsState.missing,
          reason: id.id,
        );
      }
      expect(missing, {a, b});
    });

    test('takes a change that is no password', () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      await app.leave('a', _values);
      app.keychain.refuses = true;
      await app.save(id, const {'host': 'https://two.test'});
      final saved = await app.runtime.settingsOf(id);
      expect(saved.values['host'], 'https://two.test');
      expect(saved.unread, {'password'});
    });

    test(
      'from the first day on leaves them in the open, and it says so',
      () async {
        final app = await NuvioFormApp.start();
        app.keychain.refuses = true;
        final [id] = app.install({'a': _site});
        await app.save(id, const {'password': _typed});
        final form = (await app.formsOf(id)).last;
        expect(form.more!.isInTheOpen, isTrue);
        expect(form.more!.fields['password']!.password, FormPassword.saved);
      },
    );
  });

  test(
    'a row of a newer version gives no form, so nothing writes over it',
    () async {
      final app = await NuvioFormApp.start();
      final [id] = app.install({'a': _site});
      await app.leave('a', _values);
      final row = (await app.rowOf('a'))!;
      // `["sealed", 1, …]`: the number of the stored form.
      final newer = row.replaceFirst('["sealed",1,', '["sealed",9,');
      expect(newer == row, isFalse);
      await app.data.setOwned('nuvio/a', newer, owner: 'nuvio/a');
      final form = (await app.formsOf(id)).last;
      expect(form.more!.isUnread, isTrue);
      expect(form.form.fields, isEmpty);
      expect(form.form.complete, isFalse);
      expect(app.web.asked, isEmpty);
    },
  );
}
