// A made-up repository, or add-on, of each system in each of its forms, for the
// tests that give one system's to another (plan 6C-9). Hosts are synthetic.

import 'package:sky_core/sky_core.dart' show ExtensionSystem;

/// The plugin list the documents here name.
const pluginListAt = 'https://lists.test/plugins.json';

/// An entry of SkyStream's list, whose archive is at [url].
Map<String, Object?> skyEntry(
  String name, [
  String url = 'https://cdn.test/a.sky',
]) => {
  'packageName': 'com.example.$name',
  'name': name,
  'version': 1,
  'url': url,
};

/// An entry of CloudStream's list, whose plugin is at [url].
Map<String, Object?> csEntry(
  String name, [
  String url = 'https://cdn.test/A.cs3',
]) => {
  'internalName': name,
  'name': name,
  'version': 1,
  'status': 1,
  'url': url,
};

final skyList = [
  skyEntry('alpha'),
  skyEntry('beta', 'https://cdn.test/dl/Beta.SKY?token=x#y'),
];

final csList = [
  csEntry('Alpha'),
  csEntry('Beta', 'https://cdn.test/dl/Beta.cs3?raw=true'),
];

/// One form of a system's own file: the file, and the lists it names.
typedef SystemFile = ({Object? file, Map<String, Object?> lists});

SystemFile _alone(Object? file) => (file: file, lists: const {});

/// Each system's forms, by name.
final Map<ExtensionSystem, Map<String, SystemFile>> systemFiles = {
  ExtensionSystem.skystream: {
    'a repository': (
      file: const {
        'name': 'R',
        'packageName': 'test.repo',
        'description': 'A repository',
        'manifestVersion': 1,
        'pluginLists': [pluginListAt],
      },
      lists: {pluginListAt: skyList},
    ),
    'a repository with an id alone': (
      file: const {
        'name': 'R',
        'id': 'test.repo',
        'pluginLists': [pluginListAt],
      },
      lists: {pluginListAt: skyList},
    ),
    'a collection': _alone(const {
      'name': 'C',
      'id': 'test.all',
      'repos': ['https://one.test/repo.json', 'two.test/repo.json'],
    }),
    'a list of archives': _alone(skyList),
  },
  ExtensionSystem.cloudstream: {
    'a repository': (
      file: const {
        'name': 'R',
        'description': 'A repository',
        'manifestVersion': 1,
        'pluginLists': [pluginListAt],
      },
      lists: {pluginListAt: csList},
    ),
    'a list of plugins': _alone(csList),
  },
  ExtensionSystem.nuvio: {
    'a repository': _alone(const {
      'name': 'R',
      'version': '1.0.0',
      'scrapers': [
        {'id': 'a', 'name': 'A', 'filename': 'providers/a.js'},
      ],
    }),
    'a repository with an id': _alone(const {
      'id': 'test.repo',
      'name': 'R',
      'version': '1.0.0',
      'author': 'Someone',
      'scrapers': [
        7,
        {'id': 'a', 'name': 'A', 'filename': 'a.js', 'enabled': true},
      ],
    }),
  },
  ExtensionSystem.stremio: {
    'an add-on': _alone(const {
      'id': 'test.addon',
      'name': 'A',
      'version': '1.0.0',
      'resources': ['stream'],
      'types': ['movie', 'series'],
      'catalogs': <Object?>[],
    }),
    'an add-on whose resources are objects': _alone(const {
      'id': 'test.addon',
      'name': 'A',
      'version': '1.0.0',
      'description': 'An add-on',
      'resources': [
        {
          'name': 'stream',
          'types': ['movie'],
          'idPrefixes': ['tt'],
        },
      ],
      'types': <Object?>[],
    }),
  },
};

/// The one of [systemLinks] by which SkyStream's own add asks for the same
/// address: it takes any scheme.
const String linkBothAskFor = 'cloudstreamrepo://links.test/repo.json';

/// The links that name their system, all to one host.
const Map<ExtensionSystem, List<String>> systemLinks = {
  ExtensionSystem.cloudstream: [
    linkBothAskFor,
    'cloudstreamrepo://https://links.test/repo.json',
    'https://cs.repo/links.test/all',
    'https://cs.repo/?https://links.test/repo.json',
  ],
  ExtensionSystem.nuvio: ['nuvio://links.test/manifest.json'],
  ExtensionSystem.stremio: [
    'stremio://links.test/manifest.json',
    '  stremio://links.test/a=b/manifest.json ',
  ],
};
