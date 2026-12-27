// Nuvio's manifests, scrapers, versions and settings forms (plan 2E-3): v2's
// `nuvio_models.dart`, read tolerantly.
//
// The manifest, metadata, updates, settings-form and overrides cases are
// v2's (`test/core/nuvio/nuvio_test.dart`), their values kept and their hosts
// moved to `.invalid`. The tolerance cases are new. Manifests stay Dart maps.

import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/src/nuvio/nuvio_models.dart';
import 'package:sky_test/thread_time.dart';

/// The repository the manifests below are read from, as its row stores it.
const repo = 'https://repo.invalid/Owner/Repo/main/manifest.json';

/// [json] read as the manifest of [repositoryUrl].
NuvioManifest manifestOf(
  Map<String, Object?> json, {
  String repositoryUrl = repo,
}) => NuvioManifest.parse(json, repositoryUrl: repositoryUrl)!;

/// The one scraper [json] describes, read as a manifest lists it.
NuvioScraper scraperOf(Map<String, Object?> json) => manifestOf({
  'name': 'Repo',
  'version': '1.0.0',
  'scrapers': [json],
}).scrapers.single;

/// Times one warm run of [read], which feeds 100,000 characters of its worst
/// input to one pattern or read: under 200 ms (Ruling 2E-18, 2G's C1). The
/// first, untimed run compiles the path; a super-linear one fails either way.
void fast(void Function() read) {
  read();
  expect(threadTime(read).inMilliseconds, lessThan(200));
}

/// Whether [read] grows linearly: fed [atFourN], four times [atN], it takes
/// under eight times as long, linear about four and quadratic sixteen
/// (Ruling 2E-33). The reading at n is four runs back to back, so both
/// readings last about as long on a loaded machine, and each is the best of
/// three warm runs. [backstop], at least ten times the idle run at 4n, bounds
/// that run alone.
void growsLinearly(
  void Function(String input) read,
  String atN,
  String atFourN, {
  Duration backstop = const Duration(seconds: 1),
}) {
  final small = bestOfThree(() {
    for (var i = 0; i < 4; i++) {
      read(atN);
    }
  });
  final large = bestOfThree(() => read(atFourN));
  expect(large, lessThan(2 * small));
  expect(large, lessThan(backstop.inMicroseconds));
}

/// The least of three warm runs of [read], in microseconds.
int bestOfThree(void Function() read) {
  read();
  var best = 1 << 62;
  for (var i = 0; i < 3; i++) {
    final used = threadTime(read).inMicroseconds;
    if (used < best) best = used;
  }
  return best;
}

/// U+1F600: one character, two UTF-16 code units.
const emoji = '\u{1F600}';

void main() {
  const manifestJson = {
    'name': 'All-in-One-Nuvio',
    'version': '1.0.0',
    'scrapers': [
      {
        'id': '4khdpod',
        'name': '4KHDPod',
        'version': '1.0.0',
        'filename': 'providers/4khdpod.js',
        'supportedTypes': ['movie', 'tv'],
        'enabled': true,
      },
      {
        'id': 'animecove',
        'name': 'AnimeCove',
        'version': '1.0.0',
        'filename': 'providers/animecove.js',
        'supportedTypes': ['movie', 'tv', 'anime'],
        'enabled': false,
      },
    ],
  };

  group('manifest', () {
    test('parses a real repository manifest', () {
      final manifest = manifestOf(manifestJson);
      expect(manifest.isValid, isTrue);
      expect(manifest.name, 'All-in-One-Nuvio');
      expect(manifest.version, '1.0.0');
      expect(manifest.scrapers, hasLength(2));
      expect(manifest.scrapers.first.filename, 'providers/4khdpod.js');
    });

    test('scraper code resolves relative to the manifest', () {
      final scraper = manifestOf(
        manifestJson,
        repositoryUrl: 'https://raw.invalid/Owner/Repo/main/manifest.json',
      ).scrapers.first;
      expect(
        scraper.codeUrl.toString(),
        'https://raw.invalid/Owner/Repo/main/providers/4khdpod.js',
      );
    });

    test('a file name with spaces, ( ) or # does not break the code URL', () {
      // Uri keeps the escaping only where the path cannot hold the
      // character as a literal: spaces stay %20, # and ? stay escaped
      // (a literal # would start a fragment, a ? a query), while
      // ( v2 ) is legal in a path and comes back unescaped.
      for (final (filename, expected) in const [
        (
          'providers/4k hd hub (v2).js',
          'https://raw.invalid/main/providers/4k%20hd%20hub%20(v2).js',
        ),
        // A raw # would start a fragment and the fetch would 404.
        ('providers/a#1.js', 'https://raw.invalid/main/providers/a%231.js'),
        // A raw ? would start a query string.
        ('providers/a?b.js', 'https://raw.invalid/main/providers/a%3Fb.js'),
      ]) {
        final scraper = NuvioScraper(
          repositoryUrl: 'https://raw.invalid/main/manifest.json',
          scraperId: 'x',
          name: 'X',
          version: '1.0.0',
          filename: filename,
        );
        expect(scraper.codeUrl.toString(), expected, reason: filename);
      }
    });

    test('an absolute file name is the code URL as it is', () {
      final scraper = NuvioScraper(
        repositoryUrl: repo,
        scraperId: 'x',
        name: 'X',
        version: '1.0.0',
        filename: 'https://cdn.invalid/bundles/x.js',
      );
      expect(scraper.codeUrl.toString(), 'https://cdn.invalid/bundles/x.js');
    });

    test('a file name that resolves to nothing gives an empty code URL', () {
      // v2's resolveCodeUrl answered null here, and its codeFor refused the
      // scraper ("has no usable file name"); the code store refuses this.
      for (final filename in const ['   ', 'http://[bad']) {
        final scraper = NuvioScraper(
          repositoryUrl: repo,
          scraperId: 'x',
          name: 'X',
          version: '1.0.0',
          filename: filename,
        );
        expect(scraper.codeUrl, Uri(), reason: filename);
      }
    });

    test('a scraper the manifest ships disabled reads as off', () {
      // v2's "manifest-disabled scrapers stay off, user toggles persist":
      // the person's toggles are the choice rows now (2E-6).
      final scrapers = manifestOf(manifestJson).scrapers;
      expect(scrapers[0].manifestEnabled, isTrue);
      expect(scrapers[1].manifestEnabled, isFalse);
    });

    test('type aliases: series/anime map onto Nuvio tv', () {
      final scraper = manifestOf(manifestJson).scrapers.first;
      expect(scraper.supportsType('tv'), isTrue);
      expect(scraper.supportsType('series'), isTrue);
      expect(scraper.supportsType('movie'), isTrue);
      // v2's normalizeType, on both sides, ignoring case.
      expect(scraper.supportsType('show'), isTrue);
      expect(scraper.supportsType('anime'), isTrue);
      expect(scraper.supportsType('Film'), isTrue);
      expect(scraper.supportsType('music'), isFalse);

      final animeOnly = scraperOf({
        'id': 'a',
        'filename': 'a.js',
        'supportedTypes': ['anime'],
      });
      expect(animeOnly.supportsType('series'), isTrue);
      expect(animeOnly.supportsType('movie'), isFalse);
    });

    test('URLs normalise from bare hosts', () {
      NuvioScraper at(String repositoryUrl) =>
          manifestOf(manifestJson, repositoryUrl: repositoryUrl).scrapers.first;

      expect(
        at('repo.invalid/repo').manifestUrl,
        'https://repo.invalid/repo/manifest.json',
      );
      expect(
        at('https://raw.invalid/a/b/main/manifest.json').manifestUrl,
        'https://raw.invalid/a/b/main/manifest.json',
      );
    });

    test('the id hashes the address as stored, not as normalised', () {
      final scraper = manifestOf(
        manifestJson,
        repositoryUrl: 'repo.invalid/repo',
      ).scrapers.first;
      expect(scraper.id, ExtensionIds.nuvio('repo.invalid/repo', '4khdpod'));
      expect(
        scraper.id,
        isNot(
          ExtensionIds.nuvio(
            'https://repo.invalid/repo/manifest.json',
            '4khdpod',
          ),
        ),
      );
      expect(scraper.id.system, ExtensionSystem.nuvio);
      expect(scraper.scraperId, '4khdpod');
      // The code still resolves against the normalised address.
      expect(
        scraper.codeUrl.toString(),
        'https://repo.invalid/repo/providers/4khdpod.js',
      );
    });

    test('is valid only with a name, a version and a scraper', () {
      expect(manifestOf({...manifestJson, 'name': '  '}).isValid, isFalse);
      expect(manifestOf({...manifestJson, 'version': ''}).isValid, isFalse);
      expect(
        manifestOf({...manifestJson, 'scrapers': <Object?>[]}).isValid,
        isFalse,
      );
      final bare = manifestOf(const {});
      expect(bare.name, '');
      expect(bare.version, '');
      expect(bare.description, '');
      expect(bare.author, isNull);
      expect(bare.scrapers, isEmpty);
      expect(bare.isValid, isFalse);
    });

    test('keeps a scraper only with an id and a file name', () {
      final manifest = manifestOf({
        'name': 'Repo',
        'version': '1.0.0',
        'scrapers': [
          {'id': 'kept', 'filename': 'kept.js'},
          {'id': '', 'filename': 'no-id.js'},
          {'filename': 'no-id.js'},
          {'id': 'no-file', 'filename': ''},
          {'id': 'no-file'},
          'not a map',
          null,
          42,
        ],
      });
      expect([for (final s in manifest.scrapers) s.scraperId], ['kept']);
    });

    test('both entries are kept, in order', () {
      // Ruling 2E-23, as v2 kept them: entries that share an id may be
      // variants for two platforms, or one switched off and one on. The
      // runtime picks, per id, the first that this platform supports and
      // that is switched on, so each variant runs where it is meant to.
      final manifest = manifestOf(const {
        'name': 'Repo',
        'version': '1.0.0',
        'scrapers': [
          {
            'id': 'x',
            'filename': 'x-android.js',
            'supportedPlatforms': ['android'],
          },
          {'id': 'b', 'filename': 'b.js'},
          {
            'id': 'x',
            'filename': 'x-ios.js',
            'supportedPlatforms': ['ios'],
          },
          {'id': 'y', 'filename': 'y-off.js', 'enabled': false},
          {'id': 'y', 'filename': 'y-on.js'},
          // A number is its text, so this is "42" twice.
          {'id': 42, 'filename': 'number.js'},
          {'id': '42', 'filename': 'text.js'},
        ],
      });
      final scrapers = manifest.scrapers;
      expect(
        [for (final s in scrapers) (s.scraperId, s.filename)],
        [
          ('x', 'x-android.js'),
          ('b', 'b.js'),
          ('x', 'x-ios.js'),
          ('y', 'y-off.js'),
          ('y', 'y-on.js'),
          ('42', 'number.js'),
          ('42', 'text.js'),
        ],
      );

      // Each keeps its own platforms and its own switch, under one id.
      expect(scrapers[0].isSupportedOn('android'), isTrue);
      expect(scrapers[0].isSupportedOn('ios'), isFalse);
      expect(scrapers[2].isSupportedOn('ios'), isTrue);
      expect(scrapers[2].isSupportedOn('android'), isFalse);
      expect(scrapers[3].manifestEnabled, isFalse);
      expect(scrapers[4].manifestEnabled, isTrue);
      expect(scrapers[0].id, scrapers[2].id);
    });

    test('json that is not a map is no manifest', () {
      for (final json in const <Object?>[null, 'text', 42, true, <Object?>[]]) {
        expect(
          NuvioManifest.parse(json, repositoryUrl: repo),
          isNull,
          reason: '$json',
        );
      }
    });

    test('a manifest parsed in a worker crosses back', () async {
      // The join parses listings off the UI isolate (2E-7).
      final manifest = await Isolate.run(
        () => NuvioManifest.parse(manifestJson, repositoryUrl: repo),
      );
      expect(manifest!.scrapers, hasLength(2));
      expect(manifest.scrapers.first.id, ExtensionIds.nuvio(repo, '4khdpod'));
      expect(
        manifest.scrapers.first.codeUrl.toString(),
        'https://repo.invalid/Owner/Repo/main/providers/4khdpod.js',
      );
    });
  });

  group('plugin metadata (real All-in-One-Nuvio shapes)', () {
    const scraperJson = {
      'id': 'alltoons',
      'name': 'AllToons',
      'description': 'AllToons - Anime and Manga content streaming',
      'version': '1.0.5',
      'author': 'nuvio',
      'supportedTypes': ['movie', 'tv'],
      'filename': 'providers/alltoons.js',
      'enabled': true,
      'hasSettings': true,
      'formats': ['mp4', 'mkv', 'm3u8'],
      'logo': 'https://img.invalid/DwpqLJWV/alltoons.png',
      'contentLanguage': ['en', 'ja'],
      'limited': true,
      'disabledPlatforms': ['ios'],
    };

    test('keeps everything the manifest publishes', () {
      final scraper = scraperOf(scraperJson);
      expect(scraper.version, '1.0.5');
      expect(scraper.author, 'nuvio');
      expect(scraper.hasSettings, isTrue);
      expect(scraper.formats, ['mp4', 'mkv', 'm3u8']);
      expect(scraper.logo, contains('img.invalid'));
      expect(scraper.contentLanguage, ['en', 'ja']);
      expect(scraper.limited, isTrue);
      expect(scraper.name, 'AllToons');
      expect(
        scraper.description,
        'AllToons - Anime and Manga content streaming',
      );
      expect(scraper.supportedTypes, ['movie', 'tv']);
      expect(scraper.disabledPlatforms, ['ios']);
      expect(scraper.supportedPlatforms, isEmpty);
    });

    test('platform gating matches Nuvio', () {
      final scraper = scraperOf(scraperJson);
      expect(scraper.isSupportedOn('android'), isTrue);
      expect(scraper.isSupportedOn('iOS'), isFalse);

      final windowsOnly = scraperOf({
        ...scraperJson,
        'disabledPlatforms': <String>[],
        'supportedPlatforms': ['windows'],
      });
      expect(windowsOnly.isSupportedOn('windows'), isTrue);
      expect(windowsOnly.isSupportedOn('android'), isFalse);

      // disabledPlatforms wins over supportedPlatforms.
      final both = scraperOf({
        ...scraperJson,
        'supportedPlatforms': ['Android', 'ios'],
        'disabledPlatforms': ['IOS'],
      });
      expect(both.isSupportedOn('android'), isTrue);
      expect(both.isSupportedOn('ios'), isFalse);
      expect(both.isSupportedOn('linux'), isFalse);
    });

    test('a listing v2 stored keeps the version', () {
      // v2's "a round trip through storage keeps the version": 2C imported
      // each listing as v2's re-encoding (NuvioManifest.toJson), so a
      // scraper reads back from that shape (facts-v2 §9.2).
      final scraper = scraperOf(const {
        'id': 'alltoons',
        'name': 'AllToons',
        'version': '1.0.5',
        'filename': 'providers/alltoons.js',
        'description': 'AllToons - Anime and Manga content streaming',
        'author': 'nuvio',
        'supportedTypes': ['movie', 'tv'],
        'enabled': true,
        'logo': 'https://img.invalid/DwpqLJWV/alltoons.png',
        'contentLanguage': ['en', 'ja'],
        'hasSettings': true,
        'formats': ['mp4', 'mkv', 'm3u8'],
        'limited': true,
        'supportedPlatforms': <String>[],
        'disabledPlatforms': ['ios'],
      });
      expect(scraper.version, '1.0.5');
      expect(scraper.hasSettings, isTrue);
      expect(scraper.limited, isTrue);
    });

    test('defaults fill what the manifest leaves out', () {
      final scraper = scraperOf(const {
        'id': 'bare',
        'filename': 'bare.js',
        'version': '   ',
        'supportedFormats': ['mkv', '  ', 'torrent'],
      });
      expect(scraper.version, '0.0.0');
      expect(scraper.name, '');
      expect(scraper.description, '');
      expect(scraper.author, '');
      expect(scraper.supportedTypes, ['movie', 'tv']);
      expect(scraper.manifestEnabled, isTrue);
      expect(scraper.logo, isNull);
      expect(scraper.contentLanguage, isEmpty);
      expect(scraper.hasSettings, isFalse);
      // formats, else supportedFormats; blanks dropped.
      expect(scraper.formats, ['mkv', 'torrent']);
      expect(scraper.limited, isFalse);
      expect(
        scraperOf(const {'id': 'v', 'filename': 'v.js', 'version': ' 2.1 '})
            .version,
        '2.1',
      );
    });
  });

  group('plugin updates', () {
    test('compares versions numerically, not as text', () {
      expect(compareNuvioVersions('1.0.10', '1.0.9') > 0, isTrue);
      expect(compareNuvioVersions('2.0.0', '1.9.9') > 0, isTrue);
      expect(compareNuvioVersions('1.0.0', '1.0.0'), 0);
      expect(compareNuvioVersions('v1.1.0', '1.1.0'), 0);
      expect(compareNuvioVersions('1.0.0', '1.0.1') < 0, isTrue);
    });

    test('a missing part is 0, and other parts compare as text', () {
      expect(compareNuvioVersions('1.0', '1.0.0'), 0);
      expect(compareNuvioVersions('1.0-beta', '1.0-alpha') > 0, isTrue);
      expect(compareNuvioVersions('1.0+2', '1.0+10') < 0, isTrue);
    });
  });

  group('scraper settings form', () {
    const layout = [
      {'type': 'header', 'label': 'Account'},
      {
        'type': 'text',
        'key': 'apiKey',
        'label': 'API key',
        'placeholder': 'paste here',
        'isPassword': true,
        'description': 'From your provider dashboard',
      },
      {
        'type': 'select',
        'key': 'quality',
        'label': 'Max quality',
        'defaultValue': '1080p',
        'options': [
          {'label': '4K', 'value': '2160p'},
          {'label': '1080p', 'value': '1080p'},
        ],
      },
      {
        'type': 'toggle',
        'key': 'dubbed',
        'label': 'Dubbed',
        'defaultValue': true,
      },
      {'type': 'nonsense', 'key': 'x'},
    ];

    test('parses the field types Nuvio renders and drops unknown ones', () {
      final fields = NuvioSettingsField.parseLayout(layout);
      expect(fields, hasLength(4));
      expect(fields[0].type, 'header');
      expect(fields[1].isPassword, isTrue);
      expect(fields[1].placeholder, 'paste here');
      expect(fields[2].options.map((o) => o.value), ['2160p', '1080p']);
      expect(fields[3].defaultValue, true);
    });

    test(
      'defaults are what the plugin sees before the user edits anything',
      () {
        final defaults = NuvioSettingsField.defaults(
          NuvioSettingsField.parseLayout(layout),
        );
        expect(defaults, {'quality': '1080p', 'dubbed': true});
      },
    );

    test('a malformed layout is empty, not a crash', () {
      expect(NuvioSettingsField.parseLayout('nope'), isEmpty);
      expect(NuvioSettingsField.parseLayout(null), isEmpty);
    });

    test('reads the aliases real plugins use', () {
      final fields = NuvioSettingsField.parseLayout(const [
        // `name` for `key`, `default` for `defaultValue`, plain options.
        {
          'type': 'SELECT',
          'name': 'lang',
          'default': 'en',
          'options': ['en', 'ja', 5],
        },
        // No type is an info line.
        {'label': 'Read me'},
        {
          'type': 'number',
          'key': 'limit',
          'defaultValue': 20,
          'options': [
            {'value': ''},
            {'value': 10},
            {'label': 'Twenty', 'value': '20'},
          ],
        },
      ]);
      expect([for (final f in fields) f.type], ['select', 'info', 'number']);
      expect(fields[0].key, 'lang');
      expect(fields[0].defaultValue, 'en');
      expect(fields[0].options, [
        (label: 'en', value: 'en'),
        (label: 'ja', value: 'ja'),
        (label: '5', value: '5'),
      ]);
      expect(fields[1].label, 'Read me');
      expect(fields[1].key, '');
      expect(fields[2].options, [
        (label: '10', value: '10'),
        (label: 'Twenty', value: '20'),
      ]);
      expect(NuvioSettingsField.defaults(fields), {'lang': 'en', 'limit': 20});
    });

    test(
      'a field of the wrong type is absent, and no entry sinks the form',
      () {
        final fields = NuvioSettingsField.parseLayout(const [
          'not a map',
          null,
          7,
          {
            'type': 'text',
            'key': 'token',
            'label': 9,
            'isPassword': 'yes',
            'description': <String>['no'],
            'placeholder': {'no': 1},
            'options': 'none',
          },
          {'type': true, 'key': 'shown'},
        ]);
        expect(fields, hasLength(2));
        expect(fields[0].key, 'token');
        expect(fields[0].label, '9');
        expect(fields[0].isPassword, isFalse);
        expect(fields[0].description, isNull);
        expect(fields[0].placeholder, isNull);
        expect(fields[0].options, isEmpty);
        // A type that is no text is absent: an info line.
        expect(fields[1].type, 'info');
      },
    );
    test('a boolean where v2 read text is its text, as v2 had it', () {
      // v2 read the key, the label, the description, the placeholder and each
      // option's value and label with toString() (Ruling 2E-19).
      final field = NuvioSettingsField.parseLayout(const [
        {
          'type': 'select',
          'key': true,
          'label': false,
          'description': true,
          'placeholder': false,
          'options': [
            {'label': true, 'value': false},
            {'value': true},
            // v2 kept only plain options that were text.
            true,
            false,
          ],
        },
      ]).single;
      expect(field.key, 'true');
      expect(field.label, 'false');
      expect(field.description, 'true');
      expect(field.placeholder, 'false');
      expect(field.options, [
        (label: 'true', value: 'false'),
        (label: 'true', value: 'true'),
      ]);

      // v2 cast the type: a boolean there is absent, an info line.
      expect(
        NuvioSettingsField.parseLayout(const [
          {'type': true},
        ]).single.type,
        'info',
      );
    });
  });

  group('caps (Ruling 2E-18)', () {
    test("a settings field's key, label and description are cut at 1,024", () {
      final long = 'k' * 2000;
      final field = NuvioSettingsField.parseLayout([
        {'type': 'text', 'key': long, 'label': long, 'description': long},
      ]).single;
      expect(kNuvioMaxSettingsTextLength, 1024);
      expect(field.key, 'k' * 1024);
      expect(field.label, 'k' * 1024);
      expect(field.description, 'k' * 1024);

      // `name`, the key's alias, is cut the same way, and a cut never
      // splits a surrogate pair.
      expect(
        NuvioSettingsField.parseLayout([
          {'name': long},
        ]).single.key,
        'k' * 1024,
      );
      expect(
        NuvioSettingsField.parseLayout([
          {'label': '${'l' * 1023}$emoji'},
        ]).single.label,
        'l' * 1023,
      );
    });

    test('a form keeps 200 fields, and a field 200 options', () {
      final layout = NuvioSettingsField.parseLayout([
        // A field that is dropped does not count.
        {'type': 'nonsense'},
        for (var i = 0; i < 250; i++)
          {
            'type': 'select',
            'key': 'k$i',
            'options': [for (var j = 0; j < 250; j++) 'o$j'],
          },
      ]);
      expect(kNuvioMaxSettingsFields, 200);
      expect(kNuvioMaxSettingsOptions, 200);
      expect(layout, hasLength(200));
      expect(layout.first.key, 'k0');
      expect(layout.last.key, 'k199');
      expect(layout.first.options, hasLength(200));
      expect(layout.first.options.last.value, 'o199');

      // An option that is dropped does not count either.
      final skipped = NuvioSettingsField.parseLayout([
        {
          'type': 'select',
          'options': [
            {'value': ''},
            for (var j = 0; j < 250; j++) 'o$j',
          ],
        },
      ]).single;
      expect(skipped.options, hasLength(200));
      expect(skipped.options.first.value, 'o0');
    });

    test('a hint and an option\'s label are cut as well; a value never is', () {
      final long = 'x' * 1000000;
      final kept = 'v' * kNuvioMaxSettingsValueLength;
      final [select, text, list] = NuvioSettingsField.parseLayout([
        {
          'type': 'select',
          'key': 'quality',
          'placeholder': long,
          'options': [
            {'label': long, 'value': 'one'},
            {'label': 'Two', 'value': long},
            long,
            kept,
          ],
        },
        {'type': 'text', 'key': 'host', 'defaultValue': long},
        {
          'type': 'text',
          'key': 'more',
          'default': {'of': long},
        },
      ]);
      expect(select.placeholder, 'x' * kNuvioMaxSettingsTextLength);
      expect(
        [for (final (:label, :value) in select.options) (label.length, value)],
        [(1024, 'one'), (1024, kept)],
      );
      expect(text.defaultValue, isNull);
      expect(list.defaultValue, isNull);
    });

    test('a form ends before the field that makes it too long', () {
      List<NuvioSettingsField> formOf(int options) =>
          NuvioSettingsField.parseLayout([
            for (var i = 0; i < 200; i++)
              {
                'type': 'select',
                'key': 'k$i',
                'label': 'x' * 1000,
                'placeholder': 'x' * 1000,
                'options': [for (var j = 0; j < options; j++) 'y' * 900 + '$j'],
              },
          ]);
      expect(formOf(0), hasLength(149), reason: 'each has 2,002 or more');
      final long = formOf(200);
      expect(long, isEmpty, reason: 'its first field alone is too long');
      final some = formOf(9);
      expect(some, hasLength(16), reason: 'each has about 18,200');
      expect(some.last.options, hasLength(9), reason: 'none is cut in half');
    });
  });

  // Ruling 2E-18 (2G's C1): every pattern over manifest text, fed 100,000
  // characters of its worst input, in under 200 ms, or, where that idles over
  // a tenth of the bound, in time linear in its input (Ruling 2E-33). A
  // manifest's fields are not cut, so each pattern reads all of it.
  group('every pattern over manifest text stays fast on 100,000 characters '
      'of its worst input', () {
    test('the leading v: 100,000 of them', () {
      final vs = 'v' * 100000;
      fast(() => expect(compareNuvioVersions(vs, vs), 0));
    });

    // Each input is timed on its own, against its own 200 ms (Ruling
    // 2E-23): the four together came near the bound on a slow run.
    final dots = '.' * 100000;
    final numbered = 'v${List.filled(50000, '1').join('.')}';
    final mixed = '1.-+' * 25000;

    // A compare idles at some 26 ms, over a tenth of the 200 ms bound, so it
    // measures growth instead (Ruling 2E-33): 25,000 dots against 100,000.
    // Each reading is twelve compares, some 0.3 s idle, so that a loaded
    // machine's pauses weigh little in it (Ruling 2E-63).
    test('the separators: 100,000 dots', () {
      growsLinearly(
        (dots) {
          for (var i = 0; i < 12; i++) {
            expect(compareNuvioVersions(dots, dots), 0);
          }
        },
        '.' * 25000,
        dots,
        backstop: const Duration(seconds: 10),
      );
    });

    test('the separators: 50,000 numbered parts', () {
      fast(() => expect(compareNuvioVersions(numbered, numbered), 0));
    });

    test('the separators: 50,000 numbered parts against one more', () {
      fast(
        () => expect(compareNuvioVersions('$numbered.1', numbered) > 0, isTrue),
      );
    });

    // A compare idles at some 22 ms, over a tenth of the 200 ms bound, so it
    // measures growth instead (Ruling 2E-33): 25,000 characters against
    // 100,000. Each reading is twelve compares, some 0.3 s idle, so that a
    // loaded machine's pauses weigh little in it (Ruling 2E-63).
    test('the separators: "1.-+" over and over', () {
      growsLinearly(
        (mixed) {
          for (var i = 0; i < 12; i++) {
            expect(compareNuvioVersions(mixed, mixed), 0);
          }
        },
        '1.-+' * 6250,
        mixed,
        backstop: const Duration(seconds: 10),
      );
    });

    test('the code address: a file name of 100,000 characters', () {
      fast(() {
        final up = NuvioScraper(
          repositoryUrl: repo,
          scraperId: 'x',
          name: 'X',
          version: '1',
          filename: '../' * 33334,
        );
        expect(up.codeUrl.host, 'repo.invalid');
        final deep = NuvioScraper(
          repositoryUrl: repo,
          scraperId: 'x',
          name: 'X',
          version: '1',
          filename: 'a/' * 50000,
        );
        expect(deep.codeUrl.pathSegments.length, greaterThan(50000));
      });
    });
  });

  group('enabling plugins the repository ships disabled', () {
    // v2's three cases switched NuvioRepo's overrides. The person's choices
    // are 2C's choice rows now, which 2E-6's runtime reads; what is left here
    // is the manifest's own switch, with v2's values.
    test('a manifest-disabled plugin reads as off until a choice says', () {
      final off = scraperOf(const {
        'id': 'lumentrio',
        'name': 'Lumentrio',
        'version': '1.0.0',
        'filename': 'providers/lumentrio.js',
        'enabled': false,
      });
      expect(off.manifestEnabled, isFalse);
    });

    test(
      'a manifest-enabled plugin, or one that says nothing, reads as on',
      () {
        for (final enabled in const <Object?>[true, null]) {
          final on = scraperOf({
            'id': 'lumentrio',
            'name': 'Lumentrio',
            'version': '1.0.0',
            'filename': 'providers/lumentrio.js',
            'enabled': ?enabled,
          });
          expect(on.manifestEnabled, isTrue, reason: '$enabled');
        }
      },
    );
  });

  group('tolerance', () {
    test('a scraper whose id is longer than one can be is left out '
        'alone', () {
      final longest = 'x' * ExtensionIds.longestNuvioScraperId;
      final manifest = NuvioManifest.parse({
        'name': 'Repo',
        'version': '1.0.0',
        'scrapers': [
          for (final id in [longest, '${longest}y', 'short'])
            {'id': id, 'name': 'N', 'version': '1', 'filename': 'a.js'},
        ],
      }, repositoryUrl: 'https://repo.test/manifest.json');
      expect(
        [for (final one in manifest!.scrapers) one.scraperId],
        [longest, 'short'],
      );
    });

    test('a numeric id is its text, and the other scrapers stay', () {
      // v2's strict cast threw a TypeError here, and the whole manifest
      // failed.
      final manifest = manifestOf(const {
        'name': 'Repo',
        'version': 1,
        'scrapers': [
          {'id': 42, 'filename': 'providers/42.js', 'version': 3},
          {'id': 'b', 'filename': 'providers/b.js'},
        ],
      });
      expect(manifest.version, '1');
      expect([for (final s in manifest.scrapers) s.scraperId], ['42', 'b']);
      expect(manifest.scrapers.first.id, ExtensionIds.nuvio(repo, '42'));
      expect(manifest.scrapers.first.version, '3');
    });

    test('a string enabled is absent, and the scraper stays on', () {
      final manifest = manifestOf(const {
        'name': 'Repo',
        'version': '1.0.0',
        'scrapers': [
          {'id': 'a', 'filename': 'a.js', 'enabled': 'false'},
          {'id': 'b', 'filename': 'b.js', 'enabled': false},
        ],
      });
      expect(manifest.scrapers, hasLength(2));
      expect(manifest.scrapers[0].manifestEnabled, isTrue);
      expect(manifest.scrapers[1].manifestEnabled, isFalse);
    });

    test('each field of the wrong type is absent on its own', () {
      final scraper = scraperOf(const {
        'id': 'a',
        'filename': 'a.js',
        'name': {'no': 1},
        'description': <String>[],
        'author': true,
        'logo': 5,
        'hasSettings': 'true',
        'limited': 1,
        'supportedTypes': 'movie',
        'contentLanguage': ['en', 7, null, true],
        'formats': {'mkv': true},
        'supportedPlatforms': 'android',
      });
      expect(scraper.name, '');
      expect(scraper.description, '');
      expect(scraper.author, '');
      expect(scraper.logo, '5');
      expect(scraper.hasSettings, isFalse);
      expect(scraper.limited, isFalse);
      expect(scraper.supportedTypes, ['movie', 'tv']);
      expect(scraper.contentLanguage, ['en', '7']);
      expect(scraper.formats, isEmpty);
      expect(scraper.supportedPlatforms, isEmpty);
      expect(scraper.isSupportedOn('android'), isTrue);
    });

    test('a manifest field of the wrong type is absent', () {
      final manifest = manifestOf(const {
        'name': ['Repo'],
        'version': '1.0.0',
        'description': 7,
        'author': {'name': 'x'},
        'scrapers': {'id': 'a', 'filename': 'a.js'},
      });
      expect(manifest.name, '');
      expect(manifest.description, '7');
      expect(manifest.author, isNull);
      expect(manifest.scrapers, isEmpty);
    });
  });
}
