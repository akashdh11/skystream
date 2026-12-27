// Which of the two built-in add-ons a runtime asks beside the ones installed
// (6G-R7): Cinemeta for details and as the search's fallback, OpenSubtitles v3
// for subtitles, each only while it helps.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'stremio_rig.dart' show RigAddon;
import 'stremio_runtime_rig.dart';

const _noDetails = StremioHelp(details: false);
const _noSubtitles = StremioHelp(subtitles: false);
const _nobody = StremioHelp(details: false, subtitles: false);

/// An add-on with links alone: the search has none of its catalogs to ask.
final _links = rigAddonAt('links.invalid', resources: ['stream']);

/// An add-on with details and subtitles of its own.
final _full = rigAddonAt('full.invalid', resources: ['meta', 'subtitles']);

/// Cinemeta as a person installs it, at [url].
RigAddon _cinemetaAt(String url) => RigAddon(url, const {
  'id': 'com.linvo.cinemeta',
  'name': 'Cinemeta',
  'version': '3.0.14',
  'resources': ['catalog', 'meta'],
  'types': ['movie', 'series'],
  'idPrefixes': ['tt'],
});

const _elsewhere = 'https://copy.invalid/manifest.json';

/// The hosts asked for the details of `tt1`, in order.
Future<List<String>> _detailsFrom(RuntimeRig r) async {
  r.http.sent.clear();
  r.runtime.clearCache();
  await r.runtime.meta('movie', 'tt1', scope: CallScope());
  return [for (final request in r.http.requests) request.url.host];
}

void main() {
  group('Cinemeta', () {
    test('gives details after the add-ons installed while it helps, and none '
        'once it is told not to', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_full)]);
      expect(await _detailsFrom(r), ['full.invalid', 'v3-cinemeta.strem.io']);

      r.runtime.setAddons([addonOf(_full)], help: _noDetails);
      expect(await _detailsFrom(r), ['full.invalid']);

      r.runtime.setAddons(const [], help: _noDetails);
      expect(await r.runtime.meta('movie', 'tt1', scope: CallScope()), isNull);
    });

    test('its row switched off stands in for nobody: only the help says '
        'whether it is asked', () async {
      final r = runtimeRig();
      final off = addonOf(
        _cinemetaAt(StremioBuiltIns.cinemetaUrl),
        enabled: false,
      );
      r.runtime.setAddons([off]);
      expect(await _detailsFrom(r), ['v3-cinemeta.strem.io']);
      r.runtime.setAddons([off], help: _noDetails);
      expect(await _detailsFrom(r), isEmpty);
    });

    test('installed and switched on, it is asked as any add-on, help or '
        'no help', () async {
      final r = runtimeRig();
      final on = addonOf(_cinemetaAt(StremioBuiltIns.cinemetaUrl));
      for (final help in [const StremioHelp(), _noDetails]) {
        r.runtime.setAddons([on], help: help);
        expect(await _detailsFrom(r), ['v3-cinemeta.strem.io']);
      }
    });

    test('a copy of it at another address, by its manifest id, is asked '
        'in its place: once', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_cinemetaAt(_elsewhere))]);
      expect(await _detailsFrom(r), ['copy.invalid']);
      r.runtime.setAddons([addonOf(_cinemetaAt(_elsewhere), enabled: false)]);
      expect(await _detailsFrom(r), ['v3-cinemeta.strem.io']);
    });

    test('stands in for a search only while it helps', () async {
      final r = runtimeRig();
      r.runtime.setAddons([addonOf(_links)]);
      expect(r.runtime.searchCatalogs, hasLength(2));

      r.runtime.setAddons([addonOf(_links)], help: _noDetails);
      expect(r.runtime.searchCatalogs, isEmpty);
      expect(await r.runtime.search('x', scope: CallScope()).toList(), isEmpty);
      expect(r.http.sent, isEmpty);
    });

    test("the app's own lookup of a title's IMDb number stays, for every "
        'source', () async {
      final r = runtimeRig();
      r.runtime.setAddons(const [], help: _noDetails);
      r.http.json(imdbSearch('movie', 'Heat'), {
        'metas': [
          {'id': 'tt0113277', 'type': 'movie', 'name': 'Heat'},
        ],
      });
      expect(
        await r.runtime.resolveImdbId('Heat', 'movie', scope: CallScope()),
        'tt0113277',
      );
    });
  });

  group('OpenSubtitles v3', () {
    test('is asked after the installed ones while it helps, and not once it '
        'is told not to', () {
      final r = runtimeRig();
      final full = addonOf(_full);
      r.runtime.setAddons([full]);
      expect(r.runtime.subtitleSources, [full, StremioBuiltIns.openSubtitles]);

      r.runtime.setAddons([full], help: _noSubtitles);
      expect(r.runtime.subtitleSources, [full]);
    });

    test('the rule a caller with its own list uses says the same', () {
      final full = addonOf(_full);
      expect(StremioRuntime.subtitleSourcesOf([full]), [
        full,
        StremioBuiltIns.openSubtitles,
      ]);
      expect(StremioRuntime.subtitleSourcesOf([full], help: _noSubtitles), [
        full,
      ]);
      expect(StremioRuntime.subtitleSourcesOf(const [], help: _noDetails), [
        StremioBuiltIns.openSubtitles,
      ], reason: "Cinemeta's help says nothing of subtitles");
    });
  });

  group('the help', () {
    test('is what the add-ons were handed over with, and each change of it '
        'is told', () async {
      final r = runtimeRig();
      var told = 0;
      r.runtime.registryChanged.listen((_) => told++);
      r.runtime.setAddons(const []);
      expect(r.runtime.help, const StremioHelp());
      r.runtime.setAddons(const [], help: _noDetails);
      expect(r.runtime.help, _noDetails);
      await pumpEventQueue();
      expect(told, 2);
    });

    test('is nobody before the add-ons are handed over: it asks neither '
        'until it knows', () async {
      final r = runtimeRig();
      expect(r.runtime.help, _nobody);
      expect(r.runtime.subtitleSources, isEmpty);
      expect(await _detailsFrom(r), isEmpty);
    });

    test('is handed on to the runtime built in the place of another, and '
        'nothing is when that was told nothing', () async {
      final old = runtimeRig().runtime
        ..setAddons([addonOf(_links)], help: _nobody);
      await old.close();
      final next = runtimeRig();
      next.runtime.takeOverFrom(old);
      expect(next.runtime.help, _nobody);
      expect(next.runtime.searchCatalogs, isEmpty);
      expect(await _detailsFrom(next), isEmpty);

      final untold = runtimeRig().runtime;
      await untold.close();
      final after = runtimeRig().runtime..takeOverFrom(untold);
      expect(after.isRegistryReady, isFalse);
      expect(after.help, _nobody);
    });

    test('of a runtime closed before it was told anything is both: nobody '
        'switched one off, and it asks nothing', () async {
      final r = runtimeRig();
      await r.runtime.close();
      expect(r.runtime.help, const StremioHelp());
      expect(r.http.sent, isEmpty);
    });

    test('is equal by what it says', () {
      expect(_noDetails, isNot(_noSubtitles));
      expect(_noDetails, StremioHelp(details: _nobody.details));
      expect(
        _noDetails.hashCode,
        StremioHelp(details: _nobody.details).hashCode,
      );
    });
  });
}
