// The hub as a person has it (board K2): what the page's pictures and its tests
// of the whole page stand on. Every name is made up.
import 'package:clock/clock.dart';
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;

import '../domain/support/hub_shelf.dart';
import 'hub_fakes.dart';

/// [duration] before the test's own time.
DateTime ago(Duration duration) => clock.now().subtract(duration);

ShelfInstalled _installed(
  ShelfItem item, {
  required String from,
  ShelfFailure? failure,
}) => ShelfInstalled(
  item: item,
  version: item.version!,
  enabled: true,
  repository: tokenOf(from),
  fromOwn: true,
  failure: failure,
);

/// Four installed, three new, two repositories and a collection: a quiet day.
/// With [failing], one of the installed didn't load.
ShelfView showcase({bool failing = false}) {
  ShelfItem item(
    String id,
    String name, {
    String version = '4',
    List<String> languages = const ['en'],
    List<String> authors = const ['Mira'],
    String? description,
    bool isNew = false,
    ShelfStatus status = ShelfStatus.ok,
  }) => itemOf(
    id,
    name: name,
    version: version,
    languages: languages,
    authors: authors,
    description: description,
    isNew: isNew,
    status: status,
  );
  final movies = item(
    'nimbus-movies',
    'Nimbus Movies',
    version: '12',
    description: 'Films and series in English, with subtitles',
  );
  final live = item(
    'nimbus-live',
    'Nimbus Live',
    version: '7',
    languages: const ['en', 'hi'],
    description: 'Channels from public broadcasters',
  );
  final anime = item(
    'harbour-anime',
    'Harbour Anime',
    version: '31',
    languages: const ['ja', 'en'],
    authors: const ['Oto'],
    description: 'Seasons as they air',
    status: ShelfStatus.slow,
  );
  final shorts = item(
    'harbour-shorts',
    'Harbour Shorts',
    authors: const ['Oto'],
    description: 'Short films from festivals',
  );
  return ShelfView(
    installed: [
      _installed(
        movies,
        from: 'nimbus',
        failure: failing
            ? failureOf(
                ExtensionFailureKinds.load,
                CatalogFaultCode.loadFailed,
                // The first time it is tried again by itself.
                attempts: 2,
              )
            : null,
      ),
      _installed(live, from: 'nimbus'),
      _installed(anime, from: 'harbour'),
      _installed(shorts, from: 'harbour'),
    ],
    repositories: [
      repositoryOf(
        'nimbus',
        title: 'Nimbus Official',
        checkedAt: ago(const Duration(hours: 2)),
        items: [
          movies,
          live,
          item(
            'nimbus-kids',
            'Nimbus Kids',
            isNew: true,
            languages: const ['en', 'hi', 'kn'],
            description: 'Cartoons and stories for children',
          ),
          item(
            'nimbus-docs',
            'Nimbus Documentaries',
            version: '2',
            isNew: true,
            description: 'Nature, history and science',
          ),
        ],
      ),
      repositoryOf(
        'harbour',
        title: 'Harbour',
        checkedAt: ago(const Duration(hours: 2)),
        items: [
          anime,
          shorts,
          item(
            'harbour-classics',
            'Harbour Classics',
            version: '1',
            isNew: true,
            authors: const ['Oto'],
            description: 'Old films in the public domain',
          ),
        ],
      ),
      collectionOf(
        'lantern',
        follows: 5,
        checkedAt: ago(const Duration(hours: 2)),
      ),
    ],
  );
}

/// The same with what needs the person: one that didn't load, a repository
/// whose site checks for a person, and one that can't be reached.
void needsAttention(HubStage stage) {
  final view = showcase(failing: true);
  final repositories = view.repositories!;
  stage
    ..shelve(
      ShelfView(
        installed: view.installed,
        repositories: [
          repositories[0],
          repositoryOf(
            'harbour',
            title: 'Harbour',
            checkedAt: ago(const Duration(days: 3)),
            items: repositories[1].items,
            fault: faultOf(CatalogFaultCode.needsPerson, host: 'harbour.test'),
          ),
          repositoryOf(
            'meadow',
            title: 'Meadow',
            items: null,
            fault: faultOf(CatalogFaultCode.noHost, host: 'meadow.test'),
          ),
          repositories[2],
        ],
      ),
    )
    ..siteCheck('harbour.test', HostCheckState.needsPerson);
}
