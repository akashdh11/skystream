// Which extensions have a gear (plan 6D, R2 and R8), over the app's own runtime
// and real workers; and what a save of the switches inside one does to Home,
// Search and a title page (6D-R1).
@Timeout(Duration(seconds: 90))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/features/extensions/application/extension_settings.dart';
import 'package:skystream/features/extensions/presentation/extension_form.dart';

import '../../../common/extensions/support/saved_settings_app.dart';

const _package = 'com.test.site';
final _id = SavedSettingsApp.idOf(_package);

void main() {
  test('is known of what the manifest says, and of the rest once a form has '
      'asked its script', () async {
    final app = await SavedSettingsApp.start();
    app.container.listen(extensionSettingsProvider, (_, _) {});
    Map<Object, bool> known() => app.container.read(extensionSettingsProvider);
    await app.install(
      'com.test.manifest',
      manifest: const {
        'settings': [
          {'key': 'hd', 'title': 'HD', 'type': 'toggle'},
        ],
      },
    );
    await app.install(
      _package,
      script: '''
function getSettings(cb) {
  cb([{ key: 'hd', title: 'HD', type: 'toggle' }]);
}''',
    );
    await app.install('com.test.plain');
    // It is read from the rows, however long that takes on a busy machine.
    await app.until(
      () => known()[SavedSettingsApp.idOf('com.test.manifest')] ?? false,
    );
    expect(known().containsKey(_id), isFalse);

    for (final package in [_package, 'com.test.plain']) {
      await app.formsOf(package);
    }
    app.container.read(extensionSettingsProvider.notifier).look();
    expect(known()[_id], isTrue);
    expect(known()[SavedSettingsApp.idOf('com.test.plain')], isFalse);

    // A new version may have what the last one hadn't.
    await app.install(
      'com.test.plain',
      version: 2,
      script: 'function getSettings(cb) { cb([]); }',
    );
    await app.until(
      () => !known().containsKey(SavedSettingsApp.idOf('com.test.plain')),
    );

    // A save has the script asked anew, and the gear stays meanwhile.
    expect(
      await app.save(
        _package,
        const SkyStreamFormEdits(fields: {'hd': 'true'}),
      ),
      isTrue,
    );
    await app.settle();
    expect(app.runtime.hasForm(_package), isNull);
    expect(known()[_id], isTrue);
  });

  test('has the one script asked that a page shows, and nobody of what is not '
      'loaded', () async {
    final app = await SavedSettingsApp.start();
    app.container.listen(extensionSettingsProvider, (_, _) {});
    Map<Object, bool> known() => app.container.read(extensionSettingsProvider);
    Future<void> ask(String package, {CallScope? scope}) => app.container
        .read(extensionSettingsProvider.notifier)
        .ask(SavedSettingsApp.idOf(package), scope: scope ?? CallScope());
    await app.install(
      _package,
      script: '''
function getSettings(cb) {
  cb([{ key: 'hd', title: 'HD', type: 'toggle' }]);
}''',
    );
    await app.install('com.test.plain');
    await app.until(() => app.runtime.isRegistered('com.test.plain'));

    await ask(_package, scope: CallScope()..cancel());
    expect(known(), isEmpty, reason: 'the page was closed');
    await ask(_package);
    expect(known(), {_id: true});
    await ask('com.test.plain');
    expect(known()[SavedSettingsApp.idOf('com.test.plain')], isFalse);
    await ask('com.test.nowhere');
    expect(known(), hasLength(2));
  });

  test('providers that are switched off go from Home, Search and a title page '
      'with the save, and come back with the next', () async {
    final app = await SavedSettingsApp.start();
    app.container
      ..listen(searchableProvidersProvider, (_, _) {})
      ..listen(homeProvidersProvider, (_, _) {});
    SearchableProviders? found() =>
        app.container.read(searchableProvidersProvider).value;
    Set<String?> searched() => {
      for (final one in found()?.providers ?? const <SearchableProvider>[])
        one.provider,
    };
    Set<String?> atHome() => {
      for (final one
          in app.container.read(homeProvidersProvider).value?.providers ??
              const <HomeProvider>[])
        one.provider,
    };
    Set<String?> titled() => {
      for (final id in ['films', 'shows'])
        if (found()?.entryFor(_id, provider: id) != null) id,
    };
    ({int all, int off})? off() =>
        providersOffOf(_id, view: found(), registered: app.runtime.registered);
    Future<void> save(Map<String, bool> providers) async {
      expect(
        await app.save(_package, SkyStreamFormEdits(providers: providers)),
        isTrue,
      );
      await app.settle();
    }

    await app.install(
      _package,
      script: '''
function getHome(cb) { cb({ success: true, data: {} }); }
function search(q, cb) { cb([item(q)]); }''',
      manifest: const {
        'providers': [
          {'id': 'films', 'name': 'Films'},
          {'id': 'shows', 'name': 'Shows'},
        ],
      },
    );
    await app.until(() => searched().length == 2 && atHome().length == 2);
    expect(titled(), {'films', 'shows'});
    expect(off(), isNull);

    await save({'films': false});
    expect(searched(), {'shows'});
    expect(atHome(), {'shows'});
    expect(titled(), {'shows'});
    expect(off(), (off: 1, all: 2));

    await save({'shows': false});
    expect(searched(), isEmpty);
    expect(atHome(), isEmpty);
    expect(titled(), isEmpty);
    expect(off(), (off: 2, all: 2));

    await save({'films': true, 'shows': true});
    expect(searched(), {'films', 'shows'});
    expect(atHome(), {'films', 'shows'});
    expect(titled(), {'films', 'shows'});
    expect(off(), isNull);
  });
}
