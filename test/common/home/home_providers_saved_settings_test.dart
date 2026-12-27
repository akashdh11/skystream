// Home asks a SkyStream extension again once for one save of its settings
// (plan 6D, 6D-R3): never twice, and never not at all. Home asks again when a
// provider's registration in the Home-providers view is another one, so these
// tests count the registrations that view shows, over the app's own providers
// and start-up's join. So does one "Try again" that loaded an extension (6D-R7):
// what Home keeps of the failure goes by that.
@Timeout(Duration(seconds: 90))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_providers.dart';

import '../extensions/support/saved_settings_app.dart';

const _package = 'com.test.site';

void main() {
  for (final (what, edits) in [
    ('values alone', const SkyStreamFormEdits(fields: {'quality': '1080'})),
    (
      'the website address alone',
      const SkyStreamFormEdits(address: (url: 'https://new.test')),
    ),
    (
      'both',
      const SkyStreamFormEdits(
        fields: {'quality': '1080'},
        address: (url: 'https://new.test'),
      ),
    ),
  ]) {
    test('a save of $what is one new registration in the view of '
        'Home', () async {
      final app = await SavedSettingsApp.start();
      final seen = <String?>[];
      final states = <SearchableState>{};
      app.container.listen(homeProvidersProvider, (_, next) {
        for (final entry in next.value?.providers ?? const <HomeProvider>[]) {
          states.add(entry.state);
          if (seen.lastOrNull != entry.registration) {
            seen.add(entry.registration);
          }
        }
      }, fireImmediately: true);
      await app.install(
        _package,
        script: '''
function getSettings(cb) { cb([{ key: 'quality' }]); }
function getHome(cb) { cb({ success: true, data: {} }); }''',
        manifest: const {
          'domains': [
            {'name': 'New', 'url': 'https://new.test'},
          ],
        },
      );
      await app.until(() => seen.lastOrNull == '1');
      seen.clear();
      states.clear();

      expect(await app.save(_package, edits), isTrue);
      await app.until(() => seen.isNotEmpty);
      await app.settle();
      expect(seen, ['2']);
      expect(states, {SearchableState.ready}, reason: 'it never went away');

      // Saved again as it stands: nothing changed, and Home asks nothing.
      expect(await app.save(_package, edits), isFalse);
      await app.settle();
      expect(seen, ['2']);
    });
  }

  test('a try that loads an extension which had failed is one new registration '
      'in the view of Home, and one that fails again is none', () async {
    final app = await SavedSettingsApp.start();
    final seen = <String?>[];
    app.container.listen(homeProvidersProvider, (_, next) {
      for (final entry in next.value?.providers ?? const <HomeProvider>[]) {
        if (seen.lastOrNull != entry.registration) seen.add(entry.registration);
      }
    }, fireImmediately: true);
    // Its site is back at the third load.
    await app.install(
      _package,
      script: '''
globalThis.loads = (globalThis.loads || 0) + 1;
if (globalThis.loads < 3) throw new Error('its site is down');
function getHome(cb) { cb({ success: true, data: {} }); }
function search(q, cb) { cb([item(q)]); }''',
    );
    await app.until(() => seen.lastOrNull == '1');
    Future<void> again() => app.runtime.loadAgain(_package, scope: CallScope());
    await expectLater(app.search(_package), throwsA(isA<ExtensionFailed>()));
    await expectLater(again(), throwsA(isA<ExtensionFailed>()));
    await app.settle();
    expect(seen, ['1']);
    await again();
    await app.settle();
    expect(seen, ['1', '2']);
    expect(await app.search(_package), ['q']);
  });
}
