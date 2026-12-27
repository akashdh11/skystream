// The update pass's report (plan 2H-2, Ruling 2H-12): its counts, when it
// has no news, and when the pass completed.

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  test('two changes of one list, one after the other, are one', () {
    ExtensionId id(String name) => ExtensionId(ExtensionSystem.nuvio, name);
    final both =
        CatalogListChange(
          url: 'https://n.test/k3y/manifest.json',
          updated: {id('a'): '2', id('b'): '2'},
          added: {id('c'), id('d')},
          removed: {id('e'), id('f')},
        ).followedBy(
          CatalogListChange(
            url: 'https://n.test/k3y/manifest.json',
            updated: {id('a'): '3'},
            added: {id('e')},
            removed: {id('b'), id('c')},
          ),
        );
    expect(both.updated, {id('a'): '3'});
    expect(both.added, {id('d')});
    expect(both.removed, {id('f'), id('b')});
    expect(both.isEmpty, isFalse);
    expect('$both', isNot(contains('k3y')));
  });

  test('the counts, isEmpty and completed', () {
    const quiet = CatalogUpdateReport([
      CatalogSystemReport(system: ExtensionSystem.skystream),
      CatalogSystemReport(
        system: ExtensionSystem.cloudstream,
        skipped: CatalogSkip.switchedOff,
      ),
      CatalogSystemReport(
        system: ExtensionSystem.nuvio,
        failures: [
          CatalogUnreachable(
            system: ExtensionSystem.nuvio,
            subject: 'nuvio:n.test',
          ),
        ],
      ),
      CatalogSystemReport(
        system: ExtensionSystem.stremio,
        skipped: CatalogSkip.safeStart,
      ),
    ]);
    expect(quiet.updatedCount, 0);
    expect(quiet.newPluginCount, 0);
    expect(quiet.addedRepositoryCount, 0);
    expect(quiet.isEmpty, isTrue, reason: 'failures and skips are no news');
    expect(quiet.completed, isTrue);

    const busy = CatalogUpdateReport([
      CatalogSystemReport(
        system: ExtensionSystem.skystream,
        updated: ['Alpha', 'Bravo'],
        addedRepositories: {
          'Faraway': ['Stars', 'Moons'],
        },
        newPlugins: {
          'Stars': ['Charlie'],
          'Moons': ['Delta', 'Echo'],
        },
      ),
      CatalogSystemReport(
        system: ExtensionSystem.nuvio,
        updated: ['Scraper'],
        newPlugins: {
          'Nuvio Repo': ['Foxtrot'],
        },
      ),
      CatalogSystemReport(system: ExtensionSystem.stremio, stopped: true),
    ]);
    expect(busy.updatedCount, 3);
    expect(busy.newPluginCount, 4);
    expect(busy.addedRepositoryCount, 2);
    expect(busy.isEmpty, isFalse);
    expect(busy.completed, isFalse, reason: 'Stremio stopped');

    // Each kind of news alone is news; a name with no entries is none.
    for (final report in const [
      CatalogSystemReport(system: ExtensionSystem.stremio, updated: ['A']),
      CatalogSystemReport(
        system: ExtensionSystem.skystream,
        addedRepositories: {
          'U': ['R'],
        },
      ),
      CatalogSystemReport(
        system: ExtensionSystem.cloudstream,
        newPlugins: {
          'R': ['P'],
        },
      ),
    ]) {
      expect(CatalogUpdateReport([report]).isEmpty, isFalse);
    }
    expect(
      const CatalogUpdateReport([
        CatalogSystemReport(
          system: ExtensionSystem.skystream,
          newPlugins: {'R': []},
        ),
      ]).isEmpty,
      isTrue,
    );
    expect(const CatalogUpdateReport([]).isEmpty, isTrue);
    expect(const CatalogUpdateReport([]).completed, isTrue);
  });
}
