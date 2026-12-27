// What a SkyStream plugin can be set to, asked of its script in real workers,
// and what a save, a list the plugin makes and another try of a load do (plan
// 6D, Task 6D-2; 6D-R2, R3, R5 and R7).
//
// Synthetic plugins on `.test` hosts, and made-up values. A test that finds a
// password where it mustn't be says where, never what.
@Timeout(Duration(seconds: 90))
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'skystream_rig.dart';

const _pass = 'Gorse-7"heather';

const _settings = {
  'settings': [
    {'key': 'user', 'title': 'Name'},
    {'key': 'quality', 'title': 'Quality'},
  ],
};

/// Failure rows whose removal waits until the test lets it go on.
final class _SlowFailures extends ExtensionFailureStore {
  _SlowFailures(super.db);

  final clearing = Completer<void>();
  final goesOn = Completer<void>();

  @override
  Future<void> clear(ExtensionId id, {String? kind}) async {
    if (!clearing.isCompleted) clearing.complete();
    await goesOn.future;
    await super.clear(id, kind: kind);
  }
}

/// A script whose getSettings runs [body].
String _asks(String body) => 'function getSettings(cb) { $body }';

/// A plugin that makes its list, of the ids in its preference `ids`, and
/// answers `null`, a failure, for `fail`. Its search says what it was built of.
const _makes = r'''
function getProviders(cb) {
  const ids = getPreference('ids') || '';
  if (ids === 'fail') throw new Error('its site is down');
  if (ids === 'hang') return;
  cb(ok(ids.split(',').filter((id) => id).map((id) => ({ id: id, name: id }))));
}
function getSettings(cb) { cb([{ key: 'ids' }]); }
''';

void main() {
  /// All a form gives, to its end.
  Future<List<SkyStreamForm>> formsOf(SkyRig rig, String package) =>
      rig.runtime.formOf(package, scope: CallScope()).toList();

  List<String> keysOf(SkyStreamForm form) => [
    for (final field in form.fields) field.key,
  ];

  void expectGone(String text, String where) => expect(
    text.contains(_pass) || text.contains('heather'),
    isFalse,
    reason: 'the password is $where',
  );

  group('formOf (6D-R2)', () {
    test("gives the manifest's part first, then the whole, and keeps the "
        "script's answer", () async {
      final rig = skyRig();
      final source = rig.source(
        _asks("cb([{ key: 'user', title: 'Yours' }, { key: 'more' }]);"),
        manifest: _settings,
      );
      await rig.runtime.register(source);
      final [first, whole] = await formsOf(rig, source.packageName);
      expect(keysOf(first), ['user', 'quality']);
      expect(first.complete, isFalse);
      expect(keysOf(whole), ['user', 'quality', 'more']);
      expect(whole.fields.first.title, 'Yours');
      expect((whole.complete, whole.fault), (true, null));

      final calls = rig.scheduler.calls.length;
      final [again] = await formsOf(rig, source.packageName);
      expect(keysOf(again), ['user', 'quality', 'more']);
      expect(rig.scheduler.calls, hasLength(calls), reason: 'it is kept');
    });

    for (final (what, script) in [
      ('throws', _asks("throw new Error('no settings today');")),
      ('answers a failure', _asks("cb({ success: false, message: 'no' });")),
      ('does not load', 'this is no script'),
      ('answers what can\'t be read', _asks('cb({ success: 7 });')),
    ]) {
      test('a script that $what: the manifest\'s part again, with why, and the '
          'next form asks anew', () async {
        final rig = skyRig();
        final source = rig.source(script, manifest: _settings);
        await rig.runtime.register(source);
        final [first, whole] = await formsOf(rig, source.packageName);
        expect(first.fault, isNull);
        expect(keysOf(whole), ['user', 'quality']);
        expect(whole.complete, isFalse);
        expect(whole.fault, isA<ExtensionFailed>());
        expect(await formsOf(rig, source.packageName), hasLength(2));
      });
    }

    test('a script that could not be loaded is loaded anew for the next '
        'form', () async {
      final rig = skyRig();
      final source = rig.source('''
globalThis.loads = (globalThis.loads || 0) + 1;
if (globalThis.loads < 2) throw new Error('its site is down');
${_asks("cb([{ key: 'more' }]);")}''');
      await rig.runtime.register(source);
      final failed = (await formsOf(rig, source.packageName)).last;
      expect(failed.fault?.message, contains('its site is down'));
      final whole = (await formsOf(rig, source.packageName)).last;
      expect((whole.complete, whole.fault), (true, null));
      expect(keysOf(whole), ['more']);
    });

    test('10,000 settings, broken ones among them: the good ones of the first '
        'hundred', () async {
      final rig = skyRig();
      final source = rig.source(
        _asks('''
          const all = [];
          for (let i = 0; i < 10000; i++) {
            all.push(i % 2 ? { key: 'k' + i, title: 'x'.repeat(1000) }
                           : { key: 'b' + i, type: 'select', options: 3 });
          }
          cb(all);'''),
      );
      await rig.runtime.register(source);
      final form = (await formsOf(rig, source.packageName)).last;
      expect(form.fields, hasLength(kSkyStreamMaxSettings ~/ 2));
      expect(form.fields.last.key, 'k99');
      expect(form.fields.last.title.length, lessThan(1000));
    });

    test('a script in a loop: the limit is counted from the opening, the '
        'manifest\'s part has why, and another plugin on that worker answers '
        'after it', () async {
      const limit = Duration(seconds: 2);
      final rig = skyRig(formLimit: limit);
      final loops = rig.source(_asks('while (true) {}'), manifest: _settings);
      final other = rig.source('function search(q, cb) { cb([item(q)]); }');
      await rig.runtime.register(loops);
      await rig.runtime.register(other);
      final whole = (await formsOf(rig, loops.packageName)).last;
      expect(
        whole.fault,
        isA<ExtensionTimedOut>().having((f) => f.after, 'after', limit),
      );
      expect(keysOf(whole), ['user', 'quality']);
      // One worker, and it is free: the pool ended the loop itself.
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(other.packageName),
      )!;
      final found = await provider
          .search('q', scope: CallScope())
          .timeout(const Duration(seconds: 20));
      expect(found.single.title, 'q');
      expect(rig.reports, isEmpty, reason: 'no worker was given up');
    });

    test('a close ends the form at once, with nothing more, and the ask: a '
        'script that never answers holds nothing', () async {
      final rig = skyRig();
      final source = rig.source(_asks(''), manifest: _settings);
      await rig.runtime.register(source);
      final scope = CallScope();
      final forms = <SkyStreamForm>[];
      final done = rig.runtime
          .formOf(source.packageName, scope: scope)
          .forEach(forms.add);
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      scope.cancel();
      await done.timeout(const Duration(seconds: 5));
      expect(forms, hasLength(1));
      await rig.eventually(() => rig.pool.stats.openCalls == 0);
    });

    test('a close while the script is in a loop: another plugin on that worker '
        'answers, no later than the limit', () async {
      final rig = skyRig(formLimit: const Duration(seconds: 2));
      final loops = rig.source(_asks('while (true) {}'));
      final other = rig.source('function search(q, cb) { cb([item(q)]); }');
      await rig.runtime.register(loops);
      await rig.runtime.register(other);
      final scope = CallScope();
      final forms = rig.runtime
          .formOf(loops.packageName, scope: scope)
          .toList();
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      scope.cancel();
      expect(await forms, hasLength(1));
      final found = await rig.runtime
          .provider(SkyStreamRuntime.baseNamespaceOf(other.packageName))!
          .search('q', scope: CallScope())
          .timeout(const Duration(seconds: 20));
      expect(found.single.title, 'q');
      expect(rig.reports, isEmpty, reason: 'no worker was given up');
    });

    test('two forms at once share one ask, and closing one leaves the other '
        'its answer', () async {
      final rig = skyRig();
      final source = rig.source(
        _asks("setTimeout(() => cb([{ key: 'more' }]), 300);"),
      );
      await rig.runtime.register(source);
      final closed = CallScope();
      final first = rig.runtime
          .formOf(source.packageName, scope: closed)
          .toList();
      final second = formsOf(rig, source.packageName);
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      closed.cancel();
      expect(await first, hasLength(1));
      expect(keysOf((await second).last), ['more']);
      expect(rig.scheduler.calls, hasLength(1));
    });

    test('a list the plugin makes that fails: the form says why, what the '
        'script said stays, and the next form asks for the list alone '
        '(the review)', () async {
      final rig = skyRig();
      // Its state is the slot's, so the second ask is answered.
      final source = rig.source(
        '''
let asked = 0;
function getProviders(cb) {
  if (asked++ === 0) throw new Error('its site is down');
  cb(ok([{ id: 'one', name: 'One' }]));
}
function getSettings(cb) { cb([{ key: 'user' }]); }''',
        manifest: const {'providers': <Object?>[]},
      );
      await rig.runtime.register(source);
      int settingsAsks() => rig.scheduler.calls
          .where(
            (call) =>
                call.exclusiveKey ==
                (
                  source.id,
                  SkyStreamRuntime.settingsNamespaceOf(source.packageName),
                ),
          )
          .length;
      final failed = (await formsOf(rig, source.packageName)).last;
      expect(failed.complete, isFalse);
      expect(failed.fault?.message, contains('its site is down'));
      expect(keysOf(failed), ['user']);
      expect(settingsAsks(), 1);

      final [known, whole] = await formsOf(rig, source.packageName);
      expect((known.complete, known.fault), (false, null));
      expect(keysOf(known), ['user']);
      expect((whole.complete, whole.fault), (true, null));
      expect(whole.providers.map((provider) => provider.id), ['one']);
      expect(settingsAsks(), 1, reason: 'the script had answered that');
      expect(await formsOf(rig, source.packageName), hasLength(1));
    });

    test('a save, and an update, while it is open: it goes on with what the '
        'extension is now', () async {
      final rig = skyRig();
      final source = rig.source(
        _asks("if (getPreference('user')) cb([{ key: 'more' }]);"),
        manifest: _settings,
      );
      await rig.runtime.register(source);
      final saved = formsOf(rig, source.packageName);
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await rig.data.saveForm(source.id, {'user': 'me'});
      rig.runtime.preferencesChanged(source.packageName);
      final whole = (await saved).last;
      expect((whole.complete, whole.fault), (true, null));
      expect(keysOf(whole), ['user', 'quality', 'more']);

      final hangs = rig.source(_asks(''), packageName: source.packageName);
      await rig.runtime.register(hangs);
      final calls = rig.scheduler.calls.length;
      final updated = formsOf(rig, source.packageName);
      await rig.eventually(() => rig.scheduler.calls.length > calls);
      await rig.runtime.register(
        rig.source(
          _asks("cb([{ key: 'new' }]);"),
          packageName: source.packageName,
          version: 2,
        ),
      );
      final now = (await updated).last;
      expect((now.version, now.complete, now.fault), (2, true, null));
      expect(keysOf(now), ['new']);
    });

    test('one that is removed while it is open says so, and keeps what is '
        'drawn', () async {
      final rig = skyRig();
      final source = rig.source(_asks(''), manifest: _settings);
      await rig.runtime.register(source);
      final forms = formsOf(rig, source.packageName);
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await rig.runtime.unregister(source.packageName);
      final last = (await forms).last;
      expect(last.fault, isA<ExtensionCancelled>());
      expect(keysOf(last), ['user', 'quality']);
    });

    test('a package that is not registered gives an empty form with a fault, '
        'and fails nothing', () async {
      final rig = skyRig();
      final form = (await formsOf(rig, 'com.test.none')).single;
      expect((form.isEmpty, form.fault != null), (true, true));
    });
  });

  group('hasForm', () {
    test("the manifest's word needs no script; without one it is unknown until "
        'the script was asked', () async {
      final rig = skyRig();
      bool? has(SkyStreamPluginSource source) =>
          rig.runtime.hasForm(source.packageName);
      final said = rig.source(_asks('cb([]);'), manifest: _settings);
      final sites = rig.source(
        '',
        manifest: const {
          'domains': [
            {'url': 'https://a.test'},
          ],
        },
      );
      final inside = rig.source(
        '',
        manifest: const {
          'providers': [
            {'id': 'one'},
          ],
        },
      );
      final asks = rig.source(_asks("cb([{ key: 'a' }]);"));
      final none = rig.source('');
      final fails = rig.source(_asks('throw 1;'));
      for (final source in [said, sites, inside, asks, none, fails]) {
        await rig.runtime.register(source);
      }
      expect([said, sites, inside, asks, none, fails].map(has), [
        true,
        true,
        true,
        null,
        null,
        null,
      ]);
      expect(rig.scheduler.calls, isEmpty, reason: 'no script was run');
      for (final source in [asks, none, fails]) {
        await formsOf(rig, source.packageName);
      }
      expect([asks, none, fails].map(has), [true, false, null]);
      expect(rig.runtime.hasForm('com.test.none'), isNull);
    });

    test('a plugin that makes its list has nothing to set only once it has '
        'answered with none', () async {
      final rig = skyRig();
      const manifest = {'providers': <Object?>[]};
      final fails = rig.source(
        "function getProviders(cb) { throw new Error('down'); }",
        manifest: manifest,
      );
      final none = rig.source(
        'function getProviders(cb) { cb(ok([])); }',
        manifest: manifest,
      );
      for (final (source, has) in [(fails, null), (none, false)]) {
        await rig.runtime.register(source);
        expect(rig.runtime.hasForm(source.packageName), isNull);
        final form = (await formsOf(rig, source.packageName)).last;
        expect(form.fault == null, has != null);
        expect(form.complete, has != null);
        expect(rig.runtime.hasForm(source.packageName), has);
      }
    });
  });

  group('a save that is seen (6D-R3)', () {
    test('counts the registration one up, tells once, and what the script said '
        'of its settings is asked again', () async {
      final rig = skyRig();
      final source = rig.source(
        _asks("cb([{ key: getPreference('user') || 'none' }]);"),
      );
      await rig.runtime.register(source);
      expect(keysOf((await formsOf(rig, source.packageName)).last), ['none']);
      var told = 0;
      final heard = rig.runtime.registryChanged.listen((_) => told++);
      addTearDown(heard.cancel);

      await rig.data.saveForm(source.id, {'user': 'me'});
      rig.runtime.preferencesChanged(source.packageName);
      await pumpEventQueue();
      expect(rig.runtime.registered.single.registration, 2);
      expect(told, 1);
      expect(rig.runtime.hasForm(source.packageName), isNull);
      expect(keysOf((await formsOf(rig, source.packageName)).last), ['me']);
      rig.runtime.preferencesChanged('com.test.none');
      await pumpEventQueue();
      expect(told, 1, reason: 'one that is off counts nothing');
    });

    test('an ask that runs while the save comes keeps nothing of before '
        'it', () async {
      final rig = skyRig();
      // Before the save it never answers, and after it, it has no settings.
      final source = rig.source(
        _asks("if (getPreference('user')) cb([]);"),
        manifest: _settings,
      );
      await rig.runtime.register(source);
      final forms = formsOf(rig, source.packageName);
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await rig.data.set('${source.packageName}:user', 'me');
      rig.runtime.preferencesChanged(source.packageName);
      final given = await forms;
      expect(given.map((form) => form.complete), [false, false, true]);
      expect(given.last.fault, isNull);
      expect(rig.runtime.hasForm(source.packageName), isTrue);
    });
  });

  group('a list the plugin makes, after a save (6D-R3)', () {
    /// A rig with the plugin of [_makes] registered, whose list `one,two` has
    /// been read, and the ids it serves.
    Future<(SkyRig, SkyStreamPluginSource)> made() async {
      final rig = skyRig();
      final source = rig.source(
        _makes,
        manifest: const {'providers': <Object?>[]},
      );
      await rig.data.set('${source.packageName}:ids', 'one,two');
      await rig.runtime.register(source);
      await rig.runtime.providersOf(source.packageName);
      return (rig, source);
    }

    List<String?>? served(SkyStreamRuntime runtime) => runtime
        .registered
        .single
        .providers
        ?.map((provider) => provider.subId)
        .toList();

    /// Saves [ids] as the form does.
    Future<void> save(
      SkyRig rig,
      SkyStreamPluginSource source,
      String ids,
    ) async {
      final form = rig.runtime
          .formOf(source.packageName, scope: CallScope())
          .last;
      final save = SkyStreamFormValues(
        preferences: await rig.bridge.preferencesOf(source.id),
      ).changesOf(await form, SkyStreamFormEdits(fields: {'ids': ids}));
      await rig.data.saveForm(source.id, save.values);
      rig.runtime.preferencesChanged(source.packageName);
    }

    test('the old one serves while another is asked for, and the new one '
        'comes in its place', () async {
      final (rig, source) = await made();
      final seen = <List<String?>?>[];
      final heard = rig.runtime.registryChanged.listen(
        (_) => seen.add(served(rig.runtime)),
      );
      addTearDown(heard.cancel);
      await save(rig, source, 'two,three');
      expect(served(rig.runtime), ['one', 'two']);
      expect(
        (await rig.runtime.providersOf(source.packageName))
            .map((provider) => provider.id),
        ['one', 'two'],
        reason: 'the old one is given at once',
      );
      await rig.eventually(() => served(rig.runtime)!.contains('three'));
      expect(served(rig.runtime), ['two', 'three']);
      await pumpEventQueue();
      expect(seen, [
        ['one', 'two'],
        ['two', 'three'],
      ], reason: 'never empty, and never unread');
      expect(rig.runtime.registered.single.registration, 2);
    });

    for (final (what, ids) in [('fails', 'fail'), ('is empty', '')]) {
      test('an ask that $what keeps the old one, which is asked for again '
          'after a start and by the detail', () async {
        final (rig, source) = await made();
        int asks() => rig.scheduler.calls
            .where(
              (call) =>
                  call.exclusiveKey ==
                  (
                    source.id,
                    SkyStreamRuntime.bootstrapNamespaceOf(source.packageName),
                  ),
            )
            .length;
        await save(rig, source, ids);
        await rig.eventually(() => asks() == 2);
        await rig.eventually(() => rig.pool.stats.openCalls == 0);
        await pumpEventQueue();
        expect(served(rig.runtime), ['one', 'two']);

        // The app starts again: the list on disk serves, and is asked for.
        await rig.runtime.unregister(source.packageName);
        await rig.runtime.register(source);
        final read = await rig.runtime.providersOf(source.packageName);
        expect(read.map((provider) => provider.id), ['one', 'two']);
        await rig.eventually(() => asks() == 3);
        await rig.eventually(() => rig.pool.stats.openCalls == 0);
        await pumpEventQueue();
        expect(served(rig.runtime), ['one', 'two']);

        // Its site is back, and the detail opens.
        await rig.data.set('${source.packageName}:ids', 'three');
        await rig.bridge.preferencesOf(source.id);
        rig.runtime.formOf(source.packageName, scope: CallScope()).listen(null);
        await rig.eventually(() => asks() == 4);
      });
    }

    test('two saves in a row: the list of the first never stays', () async {
      final (rig, source) = await made();
      await save(rig, source, 'hang');
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await save(rig, source, 'four');
      await rig.eventually(() => served(rig.runtime)!.contains('four'));
      expect(served(rig.runtime), ['four']);
      expect(rig.runtime.registered.single.registration, 3);

      // And on disk it is no old one: a start asks for nothing.
      await rig.eventually(() => rig.pool.stats.openCalls == 0);
      await pumpEventQueue();
      final calls = rig.scheduler.calls.length;
      await rig.runtime.unregister(source.packageName);
      await rig.runtime.register(source);
      await rig.runtime.providersOf(source.packageName);
      await pumpEventQueue();
      expect(rig.scheduler.calls, hasLength(calls));
    });

    test('a changed website address, registered anew, serves the old one too, '
        'and is one count', () async {
      final (rig, source) = await made();
      var told = 0;
      final heard = rig.runtime.registryChanged.listen((_) => told++);
      addTearDown(heard.cancel);
      await rig.runtime.register(
        rig.source(
          _makes,
          packageName: source.packageName,
          manifest: const {'providers': <Object?>[]},
          customBaseUrl: 'https://new.test',
        ),
      );
      expect(served(rig.runtime), ['one', 'two']);
      expect(rig.runtime.registered.single.registration, 2);
      await rig.eventually(() => rig.pool.stats.openCalls == 0);
      await pumpEventQueue();
      expect(told, 1, reason: 'the same list again tells nothing');
    });

    test('no script sees the mark a save leaves', () async {
      final (rig, source) = await made();
      await save(rig, source, 'two');
      expect((await rig.bridge.preferencesOf(source.id)).keys, ['ids']);
    });
  });

  group('try again (6D-R7)', () {
    Future<Map<String, String>> rows(SkyRig rig) async => {
      for (final row in await rig.failures.list(
        system: ExtensionSystem.skystream,
      ))
        row.kind: row.message,
    };

    /// A script that loads once its preference `site` is `up`.
    const wants = r'''
if (getPreference('site') !== 'up') throw new Error('its site is down');
function search(q, cb) { cb([item(q)]); }
''';

    test('forgets the load that failed, loads it, and its row goes', () async {
      final rig = skyRig();
      final source = rig.source(wants);
      await rig.runtime.register(source);
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(source.packageName),
      )!;
      Future<Object?> search() => provider.search('q', scope: CallScope());
      expect(await failureOf(search()), isA<ExtensionFailed>());

      // It fails again: the row says why, anew.
      final failed = await failureOf(
        rig.runtime.loadAgain(source.packageName, scope: CallScope()),
      );
      expect(failed.message, contains('its site is down'));
      expect(await rows(rig), {
        ExtensionFailureKinds.load: contains('its site is down'),
      });

      await rig.data.set('${source.packageName}:site', 'up');
      rig.runtime.preferencesChanged(source.packageName);
      await rig.runtime.loadAgain(source.packageName, scope: CallScope());
      expect(await rows(rig), isEmpty);
      expect(await search(), hasLength(1));
    });

    test('one that worked counts the registration one up, told once, so that '
        'Home asks it again; one that failed counts nothing', () async {
      final rig = skyRig();
      final source = rig.source(wants);
      await rig.runtime.register(source);
      var told = 0;
      final heard = rig.runtime.registryChanged.listen((_) => told++);
      addTearDown(heard.cancel);
      int registration() => rig.runtime.registered.single.registration;
      await failureOf(
        rig.runtime.loadAgain(source.packageName, scope: CallScope()),
      );
      await pumpEventQueue();
      expect((registration(), told), (1, 0));

      await rig.data.set('${source.packageName}:site', 'up');
      rig.runtime.preferencesChanged(source.packageName);
      await pumpEventQueue();
      expect((registration(), told), (2, 1));
      await rig.runtime.loadAgain(source.packageName, scope: CallScope());
      await pumpEventQueue();
      expect((registration(), told), (3, 2));
    });

    test('of one that is registered anew meanwhile, the new one is not '
        'counted', () async {
      late final _SlowFailures failures;
      final rig = skyRig(failuresOf: (db) => failures = _SlowFailures(db));
      final source = rig.source('');
      await rig.runtime.register(source);
      final trying = rig.runtime.loadAgain(
        source.packageName,
        scope: CallScope(),
      );
      // The script is loaded, and only the row is still to go.
      await failures.clearing.future;
      await rig.runtime.register(
        rig.source('', packageName: source.packageName, version: 2),
      );
      await pumpEventQueue();
      var told = 0;
      final heard = rig.runtime.registryChanged.listen((_) => told++);
      addTearDown(heard.cancel);
      failures.goesOn.complete();
      await trying;
      await pumpEventQueue();
      expect((rig.runtime.registered.single.registration, told), (2, 0));
    });

    test('one that hung twice is refused: another try is not offered, fails, '
        'and leaves the row as the pool wrote it', () async {
      final rig = skyRig(
        formLimit: const Duration(seconds: 1),
        wedgeWait: const Duration(milliseconds: 300),
      );
      final source = rig.source(
        'function search(q, cb) { cb([item(q)]); }'
        '${_asks("sendMessage('test_spin', JSON.stringify({ ms: 4000 }));")}',
      );
      await rig.runtime.register(source);
      final provider = rig.runtime.provider(
        SkyStreamRuntime.baseNamespaceOf(source.packageName),
      )!;
      for (var hung = 1; hung <= 2; hung++) {
        expect(rig.runtime.canLoadAgain(source.packageName), isTrue);
        await rig.runtime.loadAgain(source.packageName, scope: CallScope());
        // The pool starts another worker a second after it gave one up. The
        // form's short limit must run in the script, not in that second.
        await provider.search('q', scope: CallScope());
        expect(
          (await formsOf(rig, source.packageName)).last.fault,
          isA<ExtensionTimedOut>(),
        );
        await rig.eventually(() => rig.reports.length == hung);
      }
      await rig.eventually(() async => (await rows(rig)).isNotEmpty);
      final before = await rows(rig);
      expect(rig.runtime.canLoadAgain(source.packageName), isFalse);
      await failureOf(
        rig.runtime.loadAgain(source.packageName, scope: CallScope()),
      );
      expect(await rows(rig), before);

      // Switched off, its row goes with the switch (the store's); on again, it
      // still doesn't run, and says so (plan 6C-2).
      await rig.runtime.unregister(source.packageName);
      await rig.failures.clear(source.id, kind: ExtensionFailureKinds.load);
      await rig.runtime.register(source);
      await rig.eventually(() async => (await rows(rig)).isNotEmpty);
      expect(await rows(rig), before);
      // So fast off and on that nobody unregistered it.
      await rig.failures.clear(source.id, kind: ExtensionFailureKinds.load);
      await rig.runtime.register(source);
      await rig.eventually(() async => (await rows(rig)).isNotEmpty);
      expect(await rows(rig), before);
      expect(
        loadFaultOf(before[ExtensionFailureKinds.load]!).fault.code,
        CatalogFaultCode.hung,
      );
    });

    test('forgets it without a save too: a script that failed is compiled '
        'again', () async {
      final rig = skyRig();
      final source = rig.source('throw new Error("no");');
      await rig.runtime.register(source);
      Future<int> loadsOfATry() async {
        final before = rig.loadsSent;
        await failureOf(
          rig.runtime.loadAgain(source.packageName, scope: CallScope()),
        );
        return rig.loadsSent - before;
      }

      expect(await loadsOfATry(), greaterThan(0));
      expect(await loadsOfATry(), greaterThan(0));
    });

    test('a plugin that makes its list is asked for it, and is listed '
        'then', () async {
      final rig = skyRig();
      final source = rig.source(
        _makes,
        manifest: const {'providers': <Object?>[]},
      );
      await rig.data.set('${source.packageName}:ids', 'fail');
      await rig.runtime.register(source);
      await failureOf(rig.runtime.providersOf(source.packageName));
      await rig.data.set('${source.packageName}:ids', 'one');
      rig.runtime.preferencesChanged(source.packageName);
      await rig.runtime.loadAgain(source.packageName, scope: CallScope());
      expect(rig.runtime.registered.single.providers, hasLength(1));

      // In the next run of the app the list is a stored one, which says nothing
      // of the script: that is loaded too, before the row goes.
      await rig.runtime.unregister(source.packageName);
      await rig.failures.record(
        source.id,
        ExtensionFailureKinds.load,
        storedLoadFault(CatalogFaultCode.loadFailed, 'Error: its site is down'),
      );
      await rig.runtime.register(source);
      final loads = rig.loadsSent;
      await rig.runtime.loadAgain(source.packageName, scope: CallScope());
      expect(rig.loadsSent, greaterThan(loads));
      expect(rig.runtime.registered.single.providers, hasLength(1));
      expect(await rows(rig), isEmpty);
    });

    test(
      'a cancel writes no row, and one that is not registered fails',
      () async {
        final rig = skyRig();
        final source = rig.source('while (true) {}');
        await rig.runtime.register(source);
        final scope = CallScope();
        final trying = rig.runtime.loadAgain(source.packageName, scope: scope);
        await rig.eventually(() => rig.loadsSent > 0);
        scope.cancel();
        expect(await failureOf(trying), isA<ExtensionCancelled>());
        expect(await rows(rig), isEmpty);
        expect(rig.runtime.canLoadAgain(source.packageName), isTrue);
        expect(rig.runtime.canLoadAgain('com.test.none'), isFalse);
        await expectLater(
          rig.runtime.loadAgain('com.test.none', scope: CallScope()),
          throwsStateError,
        );
      },
    );
  });

  group('a password in what a plugin says (6D-R5)', () {
    /// The ways a script can quote its password, each a body of `search`.
    const quotes = {
      'throws it': 'throw new Error("no sign-in with " + p + "!");',
      'rejects with it': 'return Promise.reject("no sign-in with " + p + "!");',
      'answers a failure with it':
          'cb({ success: false, message: "no sign-in with " + p + "!" });',
      'throws it encoded': 'throw new Error("no sign-in with ?p=" + encodeURIComponent(p) + "!");',
      'throws it as JSON': 'throw new Error("no sign-in with " + JSON.stringify({ x: p }) + "!");',
      'throws it at the end of a long text':
          'throw new Error("no sign-in with " + "x ".repeat(985) + p);',
    };
    for (final MapEntry(key: how, value: body) in quotes.entries) {
      for (final (where, key, manifest) in [
        (
          'named so in the manifest',
          'p1',
          const {
            'settings': [
              {'key': 'p1', 'title': 'Password'},
            ],
          },
        ),
        ('that no form has named yet', 'p1', const <String, Object?>{}),
        ('by its key alone', 'password', const <String, Object?>{}),
        (
          'whose manifest gives it a harmless title',
          'p1',
          const {
            'settings': [
              {'key': 'p1', 'title': 'Login code'},
            ],
          },
        ),
      ]) {
        test('a script $how, a password $where: not in the failure', () async {
          final rig = skyRig();
          final source = rig.source(
            'function search(q, cb) { const p = getPreference("$key"); $body }',
            manifest: manifest,
          );
          await rig.data.set('${source.packageName}:$key', _pass);
          await rig.runtime.register(source);
          final failure = await failureOf(
            rig.runtime
                .provider(SkyStreamRuntime.baseNamespaceOf(source.packageName))!
                .search('q', scope: CallScope()),
          );
          expect(failure.message.contains('no sign-in with'), isTrue);
          expectGone(failure.message, 'in the message');
          expectGone('$failure', 'in the toString');
        });
      }
    }

    test('one that the script changed a moment ago is cut too, old and '
        'new', () async {
      final rig = skyRig();
      final source = rig.source(r'''
function search(q, cb) {
  const old = getPreference('token');
  setPreference('token', q);
  throw new Error('neither ' + old + ' nor ' + q + ' will do');
}''');
      await rig.data.set('${source.packageName}:token', _pass);
      await rig.runtime.register(source);
      const next = 'Bramble-9-thistle';
      final failure = await failureOf(
        rig.runtime
            .provider(SkyStreamRuntime.baseNamespaceOf(source.packageName))!
            .search(next, scope: CallScope()),
      );
      expectGone('$failure', 'the old one, in the failure');
      expect(
        '$failure'.contains(next),
        isFalse,
        reason: 'the new one is in the failure',
      );
    });

    test('a load that fails, its row, the form\'s fault and the list ask hold '
        'none', () async {
      final rig = skyRig();
      final source = rig.source(
        'throw new Error("no sign-in with " + getPreference("p1"));',
        manifest: const {
          'settings': [
            {'key': 'p1', 'title': 'Password'},
          ],
          'providers': <Object?>[],
        },
      );
      await rig.data.set('${source.packageName}:p1', _pass);
      await rig.runtime.register(source);
      expectGone(
        '${await failureOf(rig.runtime.providersOf(source.packageName))}',
        "in the list ask's failure",
      );
      // Remembered by the slot, and thrown again.
      expectGone(
        '${await failureOf(rig.runtime.providersOf(source.packageName))}',
        'in the remembered failure',
      );
      final form = (await formsOf(rig, source.packageName)).last;
      expect(form.fault, isNotNull);
      expectGone('${form.fault}', "in the form's fault");
      await failureOf(
        rig.runtime.loadAgain(source.packageName, scope: CallScope()),
      );
      final row = (await rig.failures.list()).single;
      final told = loadFaultOf(row.message);
      expect(told.fault.code, CatalogFaultCode.loadFailed);
      expect(told.words!.startsWith('Error: no sign-in'), isTrue);
      expectGone(row.message, 'in the stored row');
      expectGone(rig.logs.join('\n'), 'in a log line');
      expectGone(rig.consoles.join('\n'), 'in a console line');
    });

    test('what was kept of a package goes with it', () async {
      final rig = skyRig();
      final source = rig.source('');
      await rig.data.set('${source.packageName}:token', _pass);
      await rig.runtime.register(source);
      await rig.runtime.loadAgain(source.packageName, scope: CallScope());
      bool holds() => !rig.bridge
          .secretsOf(source.id)
          .scrub('it is $_pass')
          .contains('heather');
      expect(holds(), isTrue);
      await rig.runtime.unregister(source.packageName);
      expect(holds(), isFalse);
    });

    test("a script's console holds none, whether the script read it or wrote "
        'it', () async {
      final rig = skyRig();
      final source = rig.source(r'''
function search(q, cb) {
  console.log('read ' + getPreference('p1'));
  console.error({ password: getPreference('p1') });
  setPreference('cookie', q);
  console.log('wrote ' + q);
  cb([]);
}''');
      await rig.data.set('${source.packageName}:p1', _pass);
      await rig.runtime.register(source);
      const next = 'Bramble-9-thistle';
      await rig.runtime
          .provider(SkyStreamRuntime.baseNamespaceOf(source.packageName))!
          .search(next, scope: CallScope());
      await rig.eventually(() => rig.consoles.length == 3);
      final all = rig.consoles.join('\n');
      expect(all.contains('read '), isTrue, reason: 'the rest of it stays');
      expectGone(all, 'in a console line');
      expect(
        all.contains(next),
        isFalse,
        reason: 'the one it wrote is in a console line',
      );
    });

    test('a request that fails with it is logged without it', () async {
      final rig = skyRig();
      final source = rig.source(r'''
function search(q, cb) {
  http_get('https://site.test/', { 'X-Sign-In': getPreference('p1') })
    .then((answer) => { throw new Error(answer.error); })
    .catch((error) => cb({ success: false, message: 'site: ' + error }));
}''');
      await rig.data.set('${source.packageName}:p1', _pass);
      // As dart:io refuses a header, whose value it quotes.
      rig.http.failWith = (request) => FormatException(
        'Invalid HTTP header field value: '
        '${jsonEncode(request.headers['X-Sign-In'])}',
      );
      await rig.runtime.register(source);
      final failure = await failureOf(
        rig.runtime
            .provider(SkyStreamRuntime.baseNamespaceOf(source.packageName))!
            .search('q', scope: CallScope()),
      );
      expectGone('$failure', 'in the failure');
      expect(
        rig.logs.any((line) => line.contains('http_request failed')),
        isTrue,
      );
      expectGone(rig.logs.join('\n'), 'in a log line');
    });
  });
}
