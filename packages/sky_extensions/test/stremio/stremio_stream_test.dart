import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/thread_time.dart';

void main() {
  const addon = ExtensionId(
    ExtensionSystem.stremio,
    'https://addon.test/manifest.json',
  );

  group('StremioStream', () {
    StremioStream parse(Map<String, Object?> json) =>
        StremioStream.fromJson(json, addon: addon, addonName: 'Addon');

    test('reads direct links, including those hidden in behaviorHints', () {
      final stream = parse(const {
        'name': 'Server 1',
        'behaviorHints': {'directUrl': 'https://cdn.example/movie.mp4'},
      });
      expect(stream.kind, StremioStreamKind.direct);
      expect(stream.url, 'https://cdn.example/movie.mp4');
    });

    test('upgrades protocol-relative urls', () {
      final stream = parse(const {'url': '//cdn.example/a.mp4'});
      expect(stream.url, 'https://cdn.example/a.mp4');
    });

    test('drops magnet, rtmp and stremio links as addresses', () {
      final stream = parse(const {
        'url': 'rtmp://cdn.example/a',
        'externalUrl': 'stremio:///detail/movie/tt1',
        'behaviorHints': {'url': 'magnet:?xt=urn:btih:abc'},
      });
      expect(stream.url, isNull);
      expect(stream.externalUrl, isNull);
      expect(stream.kind, StremioStreamKind.unknown);
    });

    test('builds a magnet with the add-on trackers', () {
      final stream = parse(const {
        'infoHash': 'ABC123',
        'fileIdx': 2,
        'sources': ['tracker:udp://tracker.invalid:80', 'dht:abc123'],
        'behaviorHints': {'filename': 'Movie.2019.mkv'},
      });
      expect(stream.kind, StremioStreamKind.torrent);
      expect(stream.infoHash, 'abc123');
      expect(stream.fileIdx, 2);
      expect(stream.trackers, ['udp://tracker.invalid:80']);
      expect(stream.magnetUri, contains('magnet:?xt=urn:btih:abc123'));
      expect(stream.magnetUri, contains('tracker.invalid'));
      expect(stream.magnetUri, isNot(contains('dht:')));
      expect(stream.magnetUri, contains('dn=Movie.2019.mkv'));
      // The episode a season pack's row was for (BEP 53's select-only).
      expect(stream.magnetUri, contains('&so=2'));
    });

    test('reads HDR, size and seeders from free text', () {
      final stream = parse(const {
        'name': 'Lumentrio 1080p',
        'title': 'Movie.2019.1080p.HDR.WEB-DL 👤 42 💾 2.4 GB',
        'infoHash': 'deadbeef',
      });
      expect(stream.isHdr, isTrue);
      expect(stream.isCam, isFalse);
      expect(stream.seeders, 42);
      expect(stream.sizeBytes, (2.4 * 1024 * 1024 * 1024).round());
      expect(
        parse(const {'url': 'https://x/a', 'title': 'HDCAM'}).isCam,
        isTrue,
      );
    });

    test('sizeBytes answers v2\'s on its forms of size text', () {
      int? size(String title) =>
          parse({'url': 'https://x/a', 'title': title}).sizeBytes;
      const gib = 1024 * 1024 * 1024;
      const mib = 1024 * 1024;
      expect(size('1.5 GB'), (1.5 * gib).round());
      expect(size('1,5GiB'), (1.5 * gib).round());
      expect(size('700 MB'), 700 * mib);
      expect(size('700mib'), 700 * mib);
      expect(size('no size here'), isNull);
      expect(size('2.4 TB'), isNull);
    });

    test('sizeBytes stays fast on a very long run of digits', () {
      final title = '1' * 100000;
      late final int? size;
      final used = threadTime(
        () => size = parse({'url': 'https://x/a', 'title': title}).sizeBytes,
      );
      expect(size, isNull);
      expect(used.inMilliseconds, lessThan(200));
      final trailing = parse({
        'url': 'https://x/a',
        'title': '${'1' * 100000} GB',
      }).sizeBytes;
      expect(trailing, isNull);
    });

    // The final review's C1: `[:\s]*\s*` split one run of whitespace two ways
    // at every length, so "seeders" before a long run of it backtracked
    // quadratically, on the UI isolate for an answer under 16 KiB.
    test('the seeders pattern stays fast on "seeders" and 100,000 spaces, '
        'through the parser', () {
      final title = 'seeders${' ' * 100000}';
      final used = threadTime(
        () => expect(
          stremioStreamsParser(addon, 'Addon')({
            'streams': [
              {'url': 'https://x.invalid/a.mkv', 'title': title},
            ],
          }),
          hasLength(1),
        ),
      );
      expect(used.inMilliseconds, lessThan(200));
    });

    test('the seeders pattern stays fast on "seeders" and 100,000 spaces, '
        'through seeders', () {
      final title = 'seeders${' ' * 100000}';
      late final int? seeders;
      final used = threadTime(
        () => seeders = StremioStream(
          addon: addon,
          addonName: 'Addon',
          url: 'https://x.invalid/a.mkv',
          title: title,
        ).seeders,
      );
      expect(seeders, isNull);
      expect(used.inMilliseconds, lessThan(200));
    });

    test('the seeders pattern still reads the count after the emoji or the '
        'word, across a run of spaces, colons and tabs', () {
      int? seeders(String title) =>
          parse({'url': 'https://x/a', 'title': title}).seeders;
      expect(seeders('👤 51 💾 20.5 GB'), 51);
      expect(seeders('👤51'), 51);
      expect(seeders('seeders: 12'), 12);
      expect(seeders('Seeders 7'), isNull, reason: 'case-sensitive, as v2');
      expect(seeders('seeder:3'), 3);
      expect(seeders('seeders:  \t 99'), 99);
      expect(seeders('seeders::: : 66'), 66);
      expect(seeders('x 👤 \n 4 y'), 4);
      expect(seeders('seeders: x seeders 8'), 8);
      expect(seeders('seeders'), isNull);
      expect(seeders('1080p seeds 40'), isNull);
    });

    test('videoSize hint wins over parsed text', () {
      final stream = parse(const {
        'url': 'https://x/y.mkv',
        'title': '💾 1.0 GB',
        'behaviorHints': {'videoSize': 5368709120},
      });
      expect(stream.sizeBytes, 5368709120);
    });

    test(
      'dedupe folds by manifest id, else the label, with no address in it',
      () {
        const json = {'infoHash': 'aa', 'name': 'x'};
        const a = ExtensionId(
          ExtensionSystem.stremio,
          'https://addon.invalid/c2VjcmV0/manifest.json',
        );
        const b = ExtensionId(
          ExtensionSystem.stremio,
          'https://addon.invalid/b3RoZXI/manifest.json',
        );
        StremioStream make(ExtensionId id, String manifestId) =>
            StremioStream.fromJson(
              json,
              addon: id,
              addonName: 'A',
              manifestId: manifestId,
            );
        // Two installs of one add-on fold their equal links.
        expect(make(a, 'com.x').dedupeKey, make(b, 'com.x').dedupeKey);
        expect(make(a, 'com.x').dedupeKey, startsWith('com.x|'));
        // Without a manifest id the label stands in; no key is in it.
        expect(make(a, '').dedupeKey, startsWith('stremio:addon.invalid|'));
        expect(make(a, '').dedupeKey, isNot(contains('c2VjcmV0')));
        expect(make(a, 'com.x').dedupeKey, isNot(make(a, 'com.y').dedupeKey));
      },
    );

    test('dedupe keys differ per file index and per add-on', () {
      final a = parse(const {'infoHash': 'aa', 'fileIdx': 1, 'name': 'x'});
      final b = parse(const {'infoHash': 'aa', 'fileIdx': 2, 'name': 'x'});
      expect(a.dedupeKey, isNot(b.dedupeKey));
      final other = StremioStream.fromJson(
        const {'infoHash': 'aa', 'fileIdx': 1, 'name': 'x'},
        addon: const ExtensionId(
          ExtensionSystem.stremio,
          'https://b.test/manifest.json',
        ),
        addonName: 'Addon',
      );
      expect(a.dedupeKey, isNot(other.dedupeKey));
    });

    test('proxy headers are read from behaviorHints', () {
      final stream = parse(const {
        'url': 'https://x/a.mkv',
        'behaviorHints': {
          'proxyHeaders': {
            'request': {'Referer': 'https://site', 'X-N': 5},
            'response': {'Ignored': 'yes'},
          },
        },
      });
      expect(stream.proxyHeaders, {'Referer': 'https://site', 'X-N': '5'});
    });

    test('a header value that is a map, list or boolean drops that header', () {
      final stream = parse(const {
        'url': 'https://x/a.mkv',
        'behaviorHints': {
          'proxyHeaders': {
            'request': {
              'Referer': 'https://site',
              'X-Map': {'a': 1},
              'X-List': [1, 2],
              'X-Bool': true,
              'X-Null': null,
            },
          },
        },
      });
      expect(stream.proxyHeaders, {'Referer': 'https://site'});
    });

    // Deep links into a streaming service: recognised, not dropped.
    test('deep-link streams (WatchHub style) are recognised, not dropped', () {
      final stream = StremioStream.fromJson(
        const {
          'name': 'Amazon Video',
          'title': 'Rent, Buy',
          'externalUrl': 'https://app.example.com/detail?gti=x',
        },
        addon: addon,
        addonName: 'WatchHub',
      );

      expect(stream.kind, StremioStreamKind.external);
      expect(stream.isExternal, isTrue);
      expect(stream.isPlayable, isFalse);
      expect(stream.launchUrl, startsWith('https://app.example.com'));
    });

    test('YouTube streams resolve to a watch URL', () {
      final stream = StremioStream.fromJson(
        const {'name': 'Trailer', 'ytId': 'abc123'},
        addon: addon,
        addonName: 'X',
      );
      expect(stream.isExternal, isTrue);
      expect(stream.launchUrl, 'https://www.youtube.com/watch?v=abc123');
    });

    test('a stream with both an info hash and an address is a torrent', () {
      final stream = parse(const {'infoHash': 'aa', 'url': 'https://x/a.mkv'});
      expect(stream.kind, StremioStreamKind.torrent);
      expect(stream.url, 'https://x/a.mkv');
      expect(stream.isPlayable, isTrue);
    });
  });

  group('tolerance (Ruling 2G-4)', () {
    StremioStream parse(Map<String, Object?> json) =>
        StremioStream.fromJson(json, addon: addon, addonName: 'Addon');

    test(
      'numeric fields read as v2\'s meta did: "2" is 2, "two" is absent',
      () {
        final quoted = parse(const {
          'url': 'https://x/a.mkv',
          'fileIdx': '2',
          'behaviorHints': {'videoSize': ' 1024.0 '},
        });
        expect(quoted.fileIdx, 2);
        expect(quoted.videoSize, 1024);

        final words = parse(const {
          'url': 'https://x/a.mkv',
          'fileIdx': 'two',
          'behaviorHints': {'videoSize': 'big'},
        });
        expect(words.fileIdx, isNull);
        expect(words.videoSize, isNull);
        expect(words.url, 'https://x/a.mkv');
      },
    );

    test('"infoHash": 5 and "ytId": 7 are absent, and the stream stays', () {
      final stream = parse(const {
        'url': 'https://x/a.mkv',
        'name': 'Kept',
        'infoHash': 5,
        'ytId': 7,
        'behaviorHints': {'filename': 'a.mkv'},
      });
      expect(stream.infoHash, isNull);
      expect(stream.ytId, isNull);
      expect(stream.url, 'https://x/a.mkv');
      expect(stream.name, 'Kept');
      expect(stream.filename, 'a.mkv');
      expect(stream.kind, StremioStreamKind.direct);
    });

    test('labels read a number as its text, other types are absent', () {
      final stream = parse(const {
        'url': 'https://x/a.mkv',
        'name': 1080,
        'title': ['x'],
        'description': {'a': 1},
      });
      expect(stream.name, '1080');
      expect(stream.title, isNull);
      expect(stream.description, isNull);
    });

    test('a hints value that is a list, and sources that are not strings, are ignored', () {
      final stream = parse(const {
        'url': 'https://x/a.mkv',
        'behaviorHints': ['x'],
        'sources': ['', 5, 'tracker:udp://t:1', null],
        'subtitles': 'nope',
      });
      expect(stream.proxyHeaders, isNull);
      expect(stream.sources, ['tracker:udp://t:1']);
      expect(stream.subtitles, isEmpty);
    });

    test('a subtitle with "id": 9 keeps 9 as its id', () {
      final stream = parse(const {
        'url': 'https://x/a.mkv',
        'subtitles': [
          {'id': 9, 'url': 'https://x/a.srt', 'lang': 'eng'},
        ],
      });
      expect(stream.subtitles.single.id, '9');
    });
  });

  // Ruling 2G-4, as Ruling 2G-33 amends it: tolerance keeps more of what
  // add-ons send, never unbounded text.
  group('text caps at parse', () {
    StremioStream read(Map<String, Object?> json) =>
        StremioStream.fromJson(json, addon: addon, addonName: 'Addon');

    test('the caps', () {
      expect(kStremioMaxStreamNameLength, 256);
      expect(kStremioMaxStreamTextLength, 4096);
      expect(kStremioMaxStreamFilenameLength, 512);
      expect(kStremioMaxSubtitleFieldLength, 256);
    });

    test("a stream's name is cut to 256, its title and description to 4,096, "
        'and its file name to 512', () {
      final stream = read({
        'url': 'https://x.invalid/a.mkv',
        'name': 'n' * 300,
        'title': 't' * 5000,
        'description': 'd' * 5000,
        'behaviorHints': {'filename': 'f' * 600},
      });
      expect(stream.name, 'n' * 256);
      expect(stream.title, 't' * 4096);
      expect(stream.description, 'd' * 4096);
      expect(stream.filename, 'f' * 512);
    });

    test('text at its cap, or under it, is kept as it is', () {
      final stream = read({
        'url': 'https://x.invalid/a.mkv',
        'name': 'n' * 256,
        'title': 'Movie.2019.1080p',
        'behaviorHints': {'filename': 'f' * 512},
      });
      expect(stream.name, 'n' * 256);
      expect(stream.title, 'Movie.2019.1080p');
      expect(stream.filename, 'f' * 512);
    });

    test('a cut never splits a surrogate pair: one that the cap would split '
        'is left out whole', () {
      // 255 units, then a pair at 255 and 256: the cap falls inside it.
      final split = read({
        'url': 'https://x.invalid/a.mkv',
        'name': '${'a' * 255}😀b',
      });
      expect(split.name, 'a' * 255);
      // A pair that ends at the cap is kept.
      final whole = read({
        'url': 'https://x.invalid/a.mkv',
        'name': '${'a' * 254}😀b',
      });
      expect(whole.name, '${'a' * 254}😀');
    });

    test("each of a subtitle's text fields is cut to 256: its id, language "
        'and release; its address is kept whole', () {
      final url = 'https://subs.invalid/${'u' * 300}.srt';
      final sub = StremioSubtitle.fromJson(
        {
          'id': 'i' * 300,
          'url': url,
          'lang': 'l' * 300,
          'movieReleaseName': 'r' * 300,
        },
        addonName: 'Addon',
        index: 0,
      )!;
      expect(sub.id, 'i' * 256);
      expect(sub.lang, 'l' * 256);
      expect(sub.release, 'r' * 256);
      expect(sub.url, url, reason: 'an address cut short is no address');

      final fromFile = StremioSubtitle.fromJson(
        {'url': url, 'subtitleFileName': '${'f' * 300}.srt'},
        addonName: 'A' * 300,
        index: 3,
      )!;
      expect(fromFile.release, 'f' * 256);
      // A made id cuts its name part, keeping its index (Ruling 2G-35).
      expect(fromFile.id, '${'A' * 128}-en-3');
    });

    // Ruling 2G-35 (the re-review's N1): the whole made id was cut to 256, so
    // a long add-on name or language cut off its index, and every subtitle of
    // that add-on had one id.
    test('a made id keeps its index whole: a long add-on name or language '
        'still gives distinct ids, each at most 256', () {
      List<String> ids({String addonName = 'Addon', String lang = 'en'}) => [
        for (final sub in stremioSubtitlesParser(addonName)({
          'subtitles': [
            for (var i = 0; i < 3; i++)
              {'url': 'https://subs.invalid/$i.srt', 'lang': lang},
          ],
        })!)
          sub.id,
      ];
      for (final made in [ids(addonName: 'A' * 300), ids(lang: 'l' * 300)]) {
        expect(made.toSet(), hasLength(3));
        expect(made, everyElement(hasLength(lessThanOrEqualTo(256))));
        expect([for (final id in made) id.split('-').last], ['0', '1', '2']);
      }
      // A name and a language of usual lengths make v2's id.
      expect(ids(), ['Addon-en-0', 'Addon-en-1', 'Addon-en-2']);
    });

    test("a stream's own subtitles are capped as a subtitles answer's are", () {
      final stream = read({
        'url': 'https://x.invalid/a.mkv',
        'subtitles': [
          {'url': 'https://subs.invalid/a.srt', 'lang': 'l' * 300},
        ],
      });
      expect(stream.subtitles.single.lang, 'l' * 256);
    });
  });

  // The final review's Recommendation 3: each pattern that reads add-on text
  // here, fed 100,000 characters of its worst input, in well under 200 ms.
  // A stream made by hand cuts nothing, so the whole input reaches it. Making
  // a stream runs every pattern of this file and of the ranking's over its
  // text: each case names the one its input is worst for. The seeders
  // pattern's case is C1's, above, and the size pattern's run of digits is
  // 2G-2's.
  group("every pattern over a stream's text stays fast on 100,000 "
      'characters of its worst input', () {
    void fast(String text) {
      expect(text.length, greaterThanOrEqualTo(100000));
      late final StremioStream stream;
      final used = threadTime(
        () => stream = StremioStream(
          addon: addon,
          addonName: 'Addon',
          url: 'https://x.invalid/a.mkv',
          title: text,
        ),
      );
      expect(stream.score, isA<int>());
      expect(used.inMilliseconds, lessThan(200));
    }

    test('HDR: "dolby" before a run of spaces, with no "vision"', () {
      fast('dolby${' ' * 100000}x');
    });

    test('CAM: near misses, "camri" over and over', () {
      fast('camri' * 20000);
    });

    test('size: a number before a run of spaces, with no unit', () {
      fast('1${' ' * 100000}x');
    });

    test('seeders: the emoji before a run of spaces, with no count', () {
      fast('👤${' ' * 100000}x');
    });
  });

  group('stremioStreamsParser', () {
    final parse = stremioStreamsParser(addon, 'Addon');

    test('is absent for a shape it does not take', () {
      expect(parse(null), isNull);
      expect(parse(const ['x']), isNull);
      expect(parse(const {'streams': 'x'}), isNull);
      expect(parse(const <String, Object?>{'other': <Object?>[]}), isNull);
      expect(parse(const <String, Object?>{'streams': <Object?>[]}), isEmpty);
    });

    test('hands the manifest id to the streams', () {
      final withId = stremioStreamsParser(addon, 'Addon', manifestId: 'com.x')({
        'streams': [
          {'url': 'https://x/a.mkv'},
        ],
      })!;
      expect(withId.single.manifestId, 'com.x');
    });

    test('one budget of 500 subtitles spans the whole answer', () {
      Map<String, Object?> stream(int i) => {
        'url': 'https://x/$i.mkv',
        'subtitles': [
          for (var j = 0; j < 300; j++)
            {'url': 'https://x/$i-$j.srt', 'lang': 'en'},
        ],
      };
      final out = parse({
        'streams': [for (var i = 0; i < 4; i++) stream(i)],
      })!;
      expect(out, hasLength(4));
      expect(out.fold<int>(0, (n, s) => n + s.subtitles.length), 500);
      expect(out[0].subtitles, hasLength(300));
      expect(out[1].subtitles, hasLength(200));
      expect(out[2].subtitles, isEmpty);
    });

    test('a stream keeps at most 100 sources', () {
      final out = parse({
        'streams': [
          {
            'infoHash': 'aa',
            'sources': [
              for (var i = 0; i < 150; i++) 'tracker:udp://t$i.invalid:1',
            ],
          },
        ],
      })!;
      expect(out.single.sources, hasLength(kStremioMaxSourcesPerStream));
      expect(kStremioMaxSourcesPerStream, 100);
    });

    test('drops a stream with nothing to play or open, and skips junk', () {
      final out = parse({
        'streams': [
          'junk',
          {'name': 'nothing'},
          {'url': 'https://x/a.mkv'},
          {'infoHash': 'aa'},
          {'externalUrl': 'https://x/e'},
        ],
      })!;
      expect(out.map((s) => s.kind), [
        StremioStreamKind.direct,
        StremioStreamKind.torrent,
        StremioStreamKind.external,
      ]);
      expect(out.first.addon, addon);
      expect(out.first.addonName, 'Addon');
    });

    test('700 streams keep 500', () {
      final out = parse({
        'streams': [
          for (var i = 0; i < 700; i++) {'url': 'https://x/$i.mkv'},
        ],
      })!;
      expect(out, hasLength(kStremioMaxStreams));
      expect(out.last.url, 'https://x/499.mkv');
    });
  });

  group('StremioSubtitle', () {
    StremioSubtitle? read(Map<String, Object?> json, {int index = 0}) =>
        StremioSubtitle.fromJson(json, addonName: 'A', index: index);

    test('rejects non-http urls', () {
      expect(read(const {'url': 'ftp://x/a.srt', 'lang': 'eng'}), isNull);
      expect(read(const {'lang': 'eng'}), isNull);
      expect(read(const {'url': 'https://x/a.srt', 'lang': 'urd'}), isNotNull);
    });

    test(
      'defaults the language to en and the id to <addon>-<lang>-<index>',
      () {
        final sub = read(const {'url': 'https://x/a.srt'}, index: 3)!;
        expect(sub.lang, 'en');
        expect(sub.id, 'A-en-3');
        expect(
          read(const {'url': 'https://x/a.srt', 'lang': ' fr '}, index: 1)!.id,
          'A-fr-1',
        );
        expect(read(const {'url': 'https://x/a.srt', 'lang': 9})!.lang, '9');
      },
    );

    // The OpenSubtitles add-on names the release a subtitle was made for, and
    // its file; a plain Stremio subtitle names neither.
    test('takes the release the add-on names, else its file', () {
      StremioSubtitle? withExtra(Map<String, Object?> extra) =>
          read({'url': 'https://x/a.srt', 'lang': 'eng', ...extra});
      expect(
        withExtra({
          'movieReleaseName': 'Breaking.Bad.S02E05.720p.BluRay.x264-EbP',
          'subtitleFileName': 'Breaking.Bad.S02E05.720p.BluRay.x264-EbP.srt',
        })!.release,
        'Breaking.Bad.S02E05.720p.BluRay.x264-EbP',
      );
      expect(
        withExtra({'subtitleFileName': 'S02E05 Breakage.srt'})!.release,
        'S02E05 Breakage',
      );
      expect(withExtra({})!.release, isNull);
      // A number is its text, as in every other field.
      expect(withExtra({'movieReleaseName': 2049})!.release, '2049');
      expect(withExtra({'subtitleFileName': 7})!.release, '7');
    });
  });

  group('stremioSubtitlesParser', () {
    final parse = stremioSubtitlesParser('OpenSubs');

    test('is absent for a shape it does not take', () {
      expect(parse(null), isNull);
      expect(parse(const ['x']), isNull);
      expect(parse(const {'subtitles': 3}), isNull);
      expect(parse(const <String, Object?>{'subtitles': <Object?>[]}), isEmpty);
    });

    test('drops non-http subtitles; the id counts list positions', () {
      final out = parse({
        'subtitles': [
          'junk',
          {'url': 'ftp://x/a.srt', 'lang': 'eng'},
          {'url': 'https://x/b.srt', 'lang': 'fra'},
          {'id': 9, 'url': 'https://x/c.srt', 'lang': 'deu'},
        ],
      })!;
      expect(out.map((s) => s.id), ['OpenSubs-fra-2', '9']);
    });

    test('700 subtitles keep 500', () {
      final out = parse({
        'subtitles': [
          for (var i = 0; i < 700; i++)
            {'url': 'https://x/$i.srt', 'lang': 'en'},
        ],
      })!;
      expect(out, hasLength(kStremioMaxSubtitles));
    });
  });
}
