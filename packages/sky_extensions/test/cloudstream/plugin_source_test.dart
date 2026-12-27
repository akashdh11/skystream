// CloudStream plugin sources, read from 2C's rows (plan 2F-3, Ruling 2F-11).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionPluginRecord;
import 'package:sky_extensions/sky_extensions.dart';

const _root = '/data/ext/cloudstream';

ExtensionPluginRecord _record(
  String internalName, {
  String? name,
  String? version = '3',
}) => ExtensionPluginRecord(
  id: ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$internalName'),
  name: name ?? internalName,
  repositoryUrl: 'https://repo.test/repo.json',
  installedVersion: version,
);

String _details({
  String? file = 'plugins/a1b2c3d4e5/Test.cs3',
  Object? providers,
  int extractors = 0,
  bool? hasSettings,
  String? legacyFilePath,
}) => jsonEncode({
  'info': {
    'internalName': 'Test',
    'name': 'Test',
    'url': 'https://dl.test/Test.cs3',
    'version': 3,
  },
  'repositoryUrl': 'https://repo.test/repo.json',
  'file': ?file,
  'filePath': ?legacyFilePath,
  'providers':
      providers ??
      [
        {
          'name': 'Test Provider',
          'mainUrl': 'https://site.test',
          'lang': 'en',
          'types': ['Movie', 'TvSeries'],
          'hasMainPage': true,
          'sections': ['Trending', 'New'],
        },
      ],
  'extractors': extractors,
  'hasSettings': ?hasSettings,
});

void main() {
  test('reads a row as v2 read an installed plugin', () async {
    final sources = await CloudStreamPluginSource.readAll([
      (_record('Test'), _details(extractors: 2, hasSettings: true)),
    ], cloudStreamRoot: _root);
    expect(sources, hasLength(1));
    final s = sources.single;
    expect(s.id.id, 'a1b2c3d4e5/Test');
    expect(s.name, 'Test');
    expect(s.version, '3');
    expect(s.repositoryUrl, 'https://repo.test/repo.json');
    expect(s.url, 'https://dl.test/Test.cs3');
    expect(s.filePath, '$_root/plugins/a1b2c3d4e5/Test.cs3');
    expect(s.extractors, 2);
    expect(s.hasSettings, isTrue);
    final p = s.providers.single;
    expect(p.name, 'Test Provider');
    expect(p.mainUrl, 'https://site.test');
    expect(p.lang, 'en');
    expect(p.types, ['Movie', 'TvSeries']);
    expect(p.hasMainPage, isTrue);
    expect(p.sections, ['Trending', 'New']);
    expect(s.extractorOnly, isFalse);
    expect(s.utility, isFalse);
  });

  test('resolves relative, absolute and Windows paths as v2 did', () async {
    Future<String> resolve(String? file, {String? legacy}) async =>
        (await CloudStreamPluginSource.readAll([
          (_record('Test'), _details(file: file, legacyFilePath: legacy)),
        ], cloudStreamRoot: _root)).single.filePath;

    expect(await resolve('plugins/x/Test.cs3'), '$_root/plugins/x/Test.cs3');
    expect(await resolve('/abs/Test.cs3'), '/abs/Test.cs3');
    expect(await resolve(r'C:\ext\Test.cs3'), r'C:\ext\Test.cs3');
    expect(
      await resolve(
        null,
        legacy: '/old/home/extensions/cloudstream/plugins/x/Test.cs3',
      ),
      '$_root/plugins/x/Test.cs3',
    );
  });

  test('a plugin with no providers is extractor-only or a utility', () async {
    final sources = await CloudStreamPluginSource.readAll([
      (_record('Test'), _details(providers: <Object>[], extractors: 1)),
      (_record('Test'), _details(providers: <Object>[], extractors: 0)),
    ], cloudStreamRoot: _root);
    expect(sources[0].extractorOnly, isTrue);
    expect(sources[0].utility, isFalse);
    expect(sources[1].extractorOnly, isFalse);
    expect(sources[1].utility, isTrue);
  });

  test('skips a row without details, or with unreadable ones, and says '
      'so', () async {
    final lines = <String>[];
    final sources = await CloudStreamPluginSource.readAll(
      [
        (_record('A'), null),
        (_record('B'), '{not json'),
        (_record('C'), _details()),
      ],
      cloudStreamRoot: _root,
      log: (line, {warning = false}) => lines.add(line),
    );
    expect(sources, hasLength(1));
    expect(lines, hasLength(2));
    expect(lines.join(), isNot(contains('not json')));
  });

  test('decodes off the calling isolate', () async {
    CloudStreamPluginSource.debugLastDecodedOn = null;
    await CloudStreamPluginSource.readAll([
      (_record('Test'), _details()),
    ], cloudStreamRoot: _root);
    expect(CloudStreamPluginSource.debugLastDecodedOn, 'cloudstream-sources');
  });

  test('zero rows answer at once, with no isolate', () async {
    CloudStreamPluginSource.debugLastDecodedOn = 'untouched';
    expect(
      await CloudStreamPluginSource.readAll(const [], cloudStreamRoot: _root),
      isEmpty,
    );
    expect(CloudStreamPluginSource.debugLastDecodedOn, 'untouched');
  });

  test('what the version before it had is read, and kept by copyWith; '
      'anything but a yes or a no counts as nothing', () async {
    for (final (had, read) in [(true, true), (false, false), ('x', null)]) {
      final sources = await CloudStreamPluginSource.readAll([
        (
          _record('Test'),
          jsonEncode({
            ...jsonDecode(_details()) as Map<String, Object?>,
            'hadSettings': had,
          }),
        ),
      ], cloudStreamRoot: _root);
      expect(sources.single.hadSettings, read);
      expect(sources.single.hasSettings, isNull);
      expect(sources.single.copyWith(extractors: 2).hadSettings, read);
    }
  });

  test('copyWith(hasSettings:) gives the source with that answer and every '
      'other field kept; with no answer it keeps its own (review M3)', () {
    const source = CloudStreamPluginSource(
      id: ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Test'),
      name: 'Test',
      version: '3',
      repositoryUrl: 'https://repo.test/repo.json',
      filePath: '$_root/plugins/a1b2c3d4e5/Test.cs3',
      url: 'https://dl.test/Test.cs3',
      providers: [
        CloudStreamProviderInfo(name: 'Test Provider', hasMainPage: true),
      ],
      extractors: 2,
    );
    List<Object?> fields(CloudStreamPluginSource s) => [
      s.id,
      s.name,
      s.version,
      s.repositoryUrl,
      s.filePath,
      s.url,
      s.providers,
      s.extractors,
    ];
    final learned = source.copyWith(hasSettings: true);
    expect(learned.hasSettings, isTrue);
    expect(fields(learned), fields(source));
    expect(learned.copyWith(hasSettings: false).hasSettings, isFalse);
    expect(learned.copyWith().hasSettings, isTrue);
    expect(source.copyWith().hasSettings, isNull);
    expect(fields(source.copyWith()), fields(source));
  });

  test("a provider's toJson is v2's CsProviderInfo.toJson, and fromJson reads "
      'it back as it was (plan 2H-7)', () {
    const info = CloudStreamProviderInfo(
      name: 'Test Provider',
      mainUrl: 'https://site.test',
      lang: 'en',
      types: ['Movie', 'TvSeries'],
      hasMainPage: true,
      sections: ['Trending', 'New'],
    );
    expect(info.toJson(), {
      'name': 'Test Provider',
      'mainUrl': 'https://site.test',
      'lang': 'en',
      'types': ['Movie', 'TvSeries'],
      'hasMainPage': true,
      'sections': ['Trending', 'New'],
    });
    final back = CloudStreamProviderInfo.fromJson(
      jsonDecode(jsonEncode(info.toJson())) as Map<String, dynamic>,
    );
    expect(
      [
        back.name,
        back.mainUrl,
        back.lang,
        back.types,
        back.hasMainPage,
        back.sections,
      ],
      [
        'Test Provider',
        'https://site.test',
        'en',
        ['Movie', 'TvSeries'],
        true,
        ['Trending', 'New'],
      ],
    );
    // v3's own, which v2's never had: written only where it is so.
    const oneByOne = CloudStreamProviderInfo(
      name: 'Bare',
      oneSectionAtATime: true,
    );
    expect(oneByOne.toJson()['sequentialMainPage'], isTrue);
    expect(CloudStreamProviderInfo.fromJson(oneByOne.toJson()), oneByOne);
    expect(oneByOne, isNot(const CloudStreamProviderInfo(name: 'Bare')));
    expect(const CloudStreamProviderInfo(name: 'Bare').toJson(), {
      'name': 'Bare',
      'mainUrl': '',
      'lang': null,
      'types': <String>[],
      'hasMainPage': false,
      'sections': <String>[],
    });
  });

  test('copyWith(providers:, extractors:) gives the source with what a load '
      'told of them, every other field kept (plan 2H-7)', () {
    const source = CloudStreamPluginSource(
      id: ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Test'),
      name: 'Test',
      version: '3',
      repositoryUrl: 'https://repo.test/repo.json',
      filePath: '$_root/plugins/a1b2c3d4e5/Test@3.cs3',
      url: 'https://dl.test/Test.cs3',
      hasSettings: true,
    );
    List<Object?> fields(CloudStreamPluginSource s) => [
      s.id,
      s.name,
      s.version,
      s.repositoryUrl,
      s.filePath,
      s.url,
      s.hasSettings,
    ];
    const told = [CloudStreamProviderInfo(name: 'Told')];
    final learned = source.copyWith(providers: told, extractors: 2);
    expect(learned.providers, same(told));
    expect(learned.extractors, 2);
    expect(fields(learned), fields(source));
    expect(learned.copyWith().providers, same(told));
    expect(learned.copyWith().extractors, 2);
    expect(source.copyWith().providers, isEmpty);
    expect(source.copyWith().extractors, 0);
  });
}
