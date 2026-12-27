// The settings form of a SkyStream extension and its save, through the app's
// own providers (plan 6D, Task 6D-2; 6D-R2, R3 and R5): what the form shows of
// an extension that runs, of one that is off and in a safe start, what a save
// writes, what it leaves when it fails, and that no log, file or failure row of
// the app gets a password.
//
// Synthetic extensions on `.test` hosts, and made-up values. A test that finds a
// password where it mustn't be says where, never what.
@Timeout(Duration(seconds: 90))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' hide LogLevel;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/extension_form.dart';
import 'package:skystream/common/extensions/extension_providers.dart';
import 'package:skystream/core/logger/app_logger.dart'
    show appLogRing, attachLogFileSink;

import 'support/saved_settings_app.dart';

const _package = 'com.test.site';
const _pass = 'Gorse-7"heather';

/// Two settings of the manifest and a second address.
const _manifest = {
  'settings': [
    {'key': 'user', 'title': 'Name'},
    {'key': 'p1', 'title': 'Password'},
  ],
  'domains': [
    {'name': 'New', 'url': 'https://new.test'},
  ],
};

/// A script with a setting of its own, whose search says what it runs with.
const _script = r'''
function getSettings(cb) { cb([{ key: 'quality' }]); }
function search(q, cb) {
  cb([item([manifest.baseUrl, getPreference('quality')].join(' '))]);
}''';

void main() {
  List<String> keysOf(ExtensionForm form) => [
    for (final field in form.form.fields) field.key,
  ];

  void expectGone(String text, String where) => expect(
    text.contains(_pass) || text.contains('heather'),
    isFalse,
    reason: 'the password is $where',
  );

  test("the form of one that runs: the manifest's part, then the whole, with "
      'what was stored as it opened', () async {
    final app = await SavedSettingsApp.start();
    await app.install(_package, script: _script, manifest: _manifest);
    await app.data.set('$_package:p1', _pass);
    await app.data.set('$_package:quality', '720');
    await app.data.set('com_test_site::quality', 'its own storage');
    final [first, whole] = await app.formsOf(_package);
    expect(keysOf(first), ['user', 'p1']);
    expect(keysOf(whole), ['user', 'p1', 'quality']);
    expect((whole.asksScript, whole.form.addressApplies), (true, true));
    expect(
      whole.values.of(whole.form, whole.form.fields.last),
      '720',
      reason: 'the preference, not its own storage',
    );
    expect(whole.values.of(whole.form, whole.form.fields[1]) == _pass, isTrue);
    expectGone('$whole ${whole.values} ${whole.form}', 'in a toString');
  });

  for (final (what, decision) in [
    ('that is off', SafeStartDecision.normal),
    (
      'in a safe start',
      const SafeStartDecision(skipExtensions: true, failedStarts: 3),
    ),
  ]) {
    test("the form of one $what is the manifest's part, and a save of it runs "
        'nothing', () async {
      final app = await SavedSettingsApp.start(decision: decision);
      await app.install(
        _package,
        script: _script,
        manifest: _manifest,
        enabled: decision.skipExtensions,
      );
      final form = (await app.formsOf(_package)).single;
      expect(keysOf(form), ['user', 'p1']);
      expect((form.asksScript, form.form.fault), (false, null));
      expect(form.isOff, !decision.skipExtensions);
      expect(
        await app.save(
          _package,
          const SkyStreamFormEdits(
            fields: {'user': 'me'},
            address: (url: 'https://new.test'),
          ),
        ),
        isTrue,
      );
      await app.settle();
      expect(await app.data.valuesOf(_package), {'$_package:user': 'me'});
      final row = await app.plugins.get(SavedSettingsApp.idOf(_package));
      expect(row?.customBaseUrl, 'https://new.test');
      if (decision.skipExtensions) {
        expect(app.container.read(skyStreamRuntimeProvider.exists), isFalse);
      } else {
        expect(app.registrationOf(_package), isNull);
        expect(app.container.read(jsPoolProvider).stats.workers, 0);
      }
    });
  }

  test('a save writes only what was changed, leaves what the extension wrote '
      'meanwhile, and the next call runs with it', () async {
    final app = await SavedSettingsApp.start();
    await app.install(_package, script: _script, manifest: _manifest);
    await app.data.set('$_package:user', 'me');
    await app.data.set('$_package:quality', '720');
    final opened = (await app.formsOf(_package)).last;
    // While the form is open.
    await app.data.set('$_package:user', 'you');
    final save = app.container.read(saveExtensionFormProvider);
    expect(
      await save(
        opened,
        const SkyStreamFormEdits(
          fields: {'user': 'me', 'quality': '1080'},
          address: (url: 'new.test/some/page'),
        ),
      ),
      isTrue,
    );
    expect(await app.data.valuesOf(_package), {
      '$_package:user': 'you',
      '$_package:quality': '1080',
    });
    await app.until(() => app.registrationOf(_package) == 2);
    expect(await app.search(_package), ['https://new.test 1080']);
    await app.settle();
    expect(app.registrationOf(_package), 2);
  });

  // Its settings go with the address its code came from (plan 6C, 6C-13).
  test('a save of a form that was opened before its code came from another '
      'address writes nothing, and says so', () async {
    final app = await SavedSettingsApp.start();
    await app.install(_package, script: _script, manifest: _manifest);
    await app.data.set('$_package:user', 'me');
    final opened = (await app.formsOf(_package)).last;
    await app.data.replacing(
      const ExtensionId(ExtensionSystem.skystream, _package),
      repositoryUrl: 'https://other.test/repo.json',
      install: () async => true,
      isWritten: (_) => true,
    );
    final save = app.container.read(saveExtensionFormProvider);
    await expectLater(
      save(
        opened,
        const SkyStreamFormEdits(
          fields: {'user': 'you', 'quality': '1080'},
          address: (url: 'new.test'),
        ),
      ),
      throwsStateError,
    );
    expect(await app.data.valuesOf(_package), isEmpty);
    await app.settle();
  });

  test('two saves, each before the last is taken up, end with the last '
      'one', () async {
    final app = await SavedSettingsApp.start();
    await app.install(_package, script: _script, manifest: _manifest);
    final opened = (await app.formsOf(_package)).last;
    final save = app.container.read(saveExtensionFormProvider);
    final there = save(
      opened,
      const SkyStreamFormEdits(address: (url: 'https://new.test')),
    );
    final again = save(
      opened,
      const SkyStreamFormEdits(
        fields: {'quality': '480'},
        address: (url: 'https://last.test'),
      ),
    );
    await (there, again).wait;
    await app.until(
      () => app.runtime.addressOf(_package) == 'https://last.test',
    );
    await app.settle();
    expect(await app.search(_package), ['https://last.test 480']);
  });

  test('a save that moves the address, and one that puts it back before the '
      'first is taken up: the last one holds, its values too', () async {
    final app = await SavedSettingsApp.start();
    await app.install(_package, script: _script, manifest: _manifest);
    final opened = (await app.formsOf(_package)).last;
    final save = app.container.read(saveExtensionFormProvider);
    final there = save(
      opened,
      const SkyStreamFormEdits(
        fields: {'quality': '720'},
        address: (url: 'https://new.test'),
      ),
    );
    // As a form opened after that save has it, before the join has run.
    final back = save(
      ExtensionForm(
        id: opened.id,
        form: opened.form,
        values: const SkyStreamFormValues(
          preferences: {'quality': '720'},
          address: 'https://new.test',
        ),
        asksScript: true,
      ),
      const SkyStreamFormEdits(
        fields: {'quality': '480'},
        address: (url: null),
      ),
    );
    expect(await (there, back).wait, (true, true));
    await app.settle();
    expect(app.runtime.addressOf(_package), isNull);
    expect(await app.search(_package), ['https://site.test 480']);
  });

  test('a form that is still open after its save shows what was '
      'saved', () async {
    final app = await SavedSettingsApp.start();
    await app.install(_package, script: _script, manifest: _manifest);
    for (final (edits, quality, address) in [
      (const SkyStreamFormEdits(fields: {'quality': '1080'}), '1080', null),
      (
        const SkyStreamFormEdits(
          fields: {'quality': '480'},
          address: (url: 'https://new.test'),
        ),
        '480',
        'https://new.test',
      ),
    ]) {
      ExtensionForm? shown;
      final open = app.container.listen(
        extensionFormProvider(SavedSettingsApp.idOf(_package)),
        (_, next) => shown = next.value,
        fireImmediately: true,
      );
      await app.until(() => shown?.form.complete ?? false);
      expect(
        await app.container.read(saveExtensionFormProvider)(shown!, edits),
        isTrue,
      );
      await app.until(
        () =>
            (shown?.form.complete ?? false) &&
            shown!.values.preferences['quality'] == quality,
      );
      await app.settle();
      expect((shown!.form.complete, shown!.form.fault), (true, null));
      expect(shown!.values.address, address);
      open.close();
    }
  });

  test("an address that can't be one writes nothing, and is not "
      'quoted', () async {
    final app = await SavedSettingsApp.start();
    await app.install(_package, script: _script, manifest: _manifest);
    final opened = (await app.formsOf(_package)).last;
    const typed = 'ftp://someone:heather@site.test';
    Object? failure;
    try {
      await app.container.read(saveExtensionFormProvider)(
        opened,
        const SkyStreamFormEdits(
          fields: {'quality': '1080'},
          address: (url: typed),
        ),
      );
    } on Object catch (error) {
      failure = error;
    }
    expect(failure, isA<FormatException>());
    expectGone('$failure', 'in the error');
    expect(await app.data.valuesOf(_package), isEmpty);
    expect(app.registrationOf(_package), 1);
  });

  test('a full disk: neither the values nor the address are written, the '
      'extension runs on as it was, and the error holds no value', () async {
    final app = await SavedSettingsApp.start();
    await app.install(_package, script: _script, manifest: _manifest);
    await app.data.set('$_package:quality', '720');
    final opened = (await app.formsOf(_package)).last;
    // The values are written first, so one table was written when this fails.
    await app.db.customStatement(
      'CREATE TRIGGER full BEFORE UPDATE ON extension_plugins '
      "BEGIN SELECT RAISE(ABORT, 'database or disk is full'); END",
    );
    Object? failure;
    try {
      await app.container.read(saveExtensionFormProvider)(
        opened,
        const SkyStreamFormEdits(
          fields: {'quality': '1080', 'p1': _pass},
          address: (url: 'https://new.test'),
        ),
      );
    } on Object catch (error) {
      failure = error;
    }
    expect(failure, isNotNull);
    expectGone('$failure', 'in the error');
    await app.settle();
    expect((await app.data.valuesOf(_package)).keys, ['$_package:quality']);
    expect(app.registrationOf(_package), 1);
    expect(await app.search(_package), ['https://site.test 720']);
  });

  test('a password an extension quotes in a console line, a failure and a '
      'load that fails is in no log line, no log file and no failure '
      'row', () async {
    final folder = await Directory.systemTemp.createTemp('form_log_');
    addTearDown(() => folder.delete(recursive: true));
    appLogRing.clear();
    final sink = LogFileSink(dir: folder);
    addTearDown(sink.close);
    attachLogFileSink(sink);

    final app = await SavedSettingsApp.start();
    await app.install(
      _package,
      manifest: _manifest,
      script: r'''
function search(q, cb) {
  console.log('signing in with ' + getPreference('p1'));
  throw new Error('no sign-in with ' + getPreference('p1'));
}''',
    );
    const broken = 'com.test.broken';
    await app.install(
      broken,
      manifest: _manifest,
      script: "throw new Error('no sign-in with ' + getPreference('p1'));",
    );
    for (final package in [_package, broken]) {
      expect(
        await app.save(
          package,
          const SkyStreamFormEdits(fields: {'p1': _pass}),
        ),
        isTrue,
      );
      Object? failure;
      try {
        await app.search(package);
      } on Object catch (error) {
        failure = error;
      }
      expect('$failure'.contains('no sign-in with'), isTrue);
      expectGone('$failure', 'in the failure of $package');
    }
    await expectLater(
      app.runtime.loadAgain(broken, scope: CallScope()),
      throwsA(isA<ExtensionFailed>()),
    );
    final rows = await app.failures.list();
    expect(rows.any((row) => row.message.contains('no sign-in with')), isTrue);
    expectGone([for (final row in rows) row.message].join('\n'), 'in a row');

    await app.until(
      () => appLogRing.snapshot().any(
        (entry) => entry.message.contains('signing in with'),
      ),
    );
    expectGone(
      [for (final entry in appLogRing.snapshot()) '$entry ${entry.message}']
          .join('\n'),
      'in the log',
    );
    await sink.flushNow();
    final file = await sink.currentFile.readAsString();
    expect(file.contains('signing in with'), isTrue);
    expectGone(file, 'in the log file');
  });
}
