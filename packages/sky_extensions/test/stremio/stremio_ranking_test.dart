import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, StreamQualityTier;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/thread_time.dart';

/// Scraper bridges search their sites by title and sometimes take the wrong
/// page. Asked for The Vvaan (2026), QRSVerse answered with 81 links, 14 of
/// them FourKHDPod's 4K links to The Twilight Saga: Breaking Dawn - Part 2,
/// and the resolution score alone made one of those the top pick. The names
/// below are QRSVerse's own, as it sent them.
void main() {
  ExtensionId idOf(String host) => ExtensionId(
    ExtensionSystem.stremio,
    'https://$host.invalid/manifest.json',
  );

  final addon = idOf('addon');

  StremioStream parse(
    Map<String, Object?> json, {
    String addonName = 'Addon',
    ExtensionId? id,
  }) => StremioStream.fromJson(json, addon: id ?? addon, addonName: addonName);

  group('quality, score and labels', () {
    test('parses quality, HDR, size and seeders from free text', () {
      final stream = parse(const {
        'name': 'Lumentrio 1080p',
        'title': 'Movie.2019.1080p.HDR.WEB-DL 👤 42 💾 2.4 GB',
        'infoHash': 'deadbeef',
      });
      expect(stream.qualityScore, 1080);
      expect(stream.qualityLabel, '1080p');
      expect(stream.isHdr, isTrue);
      expect(stream.seeders, 42);
      expect(stream.sizeBytes, isNotNull);
      // The size as the add-on wrote it, where v2 showed 2.6 GB.
      expect(describeStremioStream(stream), contains('2.4 GB'));
    });

    test('ranking puts resolution first and buries CAM rips', () {
      final direct1080 = parse(const {
        'url': 'https://x/a.mkv',
        'title': '1080p WEB-DL',
      });
      final torrent4k = parse(const {
        'infoHash': 'aa',
        'title': '2160p BluRay',
      });
      final direct720 = parse(const {
        'url': 'https://x/b.mkv',
        'title': '720p WEB',
      });
      final cachedDebrid4k = parse(const {
        'url': 'https://x/c.mkv',
        'name': '[RD+] 4K',
        'title': '2160p',
      });
      final cam = parse(const {'url': 'https://x/cam.mkv', 'title': 'CAM'});

      // Torrents are first-class: a 4K torrent outranks a 1080p direct link.
      expect(torrent4k.score, greaterThan(direct1080.score));
      // ...but at equal resolution the instantly playable link wins.
      expect(cachedDebrid4k.score, greaterThan(torrent4k.score));
      expect(direct1080.score, greaterThan(direct720.score));
      expect(cam.score, lessThan(direct720.score));
      expect(cam.score, lessThan(0));
    });

    // Multi-provider bridges (QRSVerse, MovieUrn aggregators) put the real
    // source in `name`. The row must show "Add-on · Provider" and still
    // surface a resolution badge when the free text only says "1080".
    test('provider chip and bare resolution for multi-provider bridges', () {
      final movieUrn = parse(const {
        'name': 'MovieUrn\n1080p WEB-DL',
        'title': 'Waiting Hai',
        'url': 'https://cdn.invalid/a.mp4',
      }, addonName: 'QRSVerse Bridge');
      expect(movieUrn.providerName, 'MovieUrn');
      expect(movieUrn.headline, 'QRSVerse Bridge · MovieUrn');
      expect(movieUrn.qualityLabel, '1080p');

      final bracket = parse(const {
        'name': '[LyraMovies] 4K',
        'url': 'https://cdn.invalid/b.mp4',
      }, addonName: 'QRSVerse Bridge');
      expect(bracket.providerName, 'LyraMovies');
      expect(bracket.qualityLabel, '4K');

      final bare = parse(const {
        'name': 'MoviesLedge 1080',
        'url': 'https://cdn.invalid/c.mp4',
      }, addonName: 'QRSVerse Bridge');
      expect(bare.providerName, 'MoviesLedge');
      expect(bare.qualityScore, 1080);
      expect(bare.qualityLabel, '1080p');

      // A pure quality name is NOT a provider: the headline stays the add-on.
      final qualityOnly = parse(const {
        'name': '1080p',
        'url': 'https://cdn.invalid/d.mp4',
      }, addonName: 'Lumentrio');
      expect(qualityOnly.providerName, isNull);
      expect(qualityOnly.headline, 'Lumentrio');
      expect(qualityOnly.qualityLabel, '1080p');
    });

    test('an add-on without a name leaves the headline to the provider, else '
        'to its system', () {
      for (final blank in ['', '  ']) {
        String headline(String name) => parse({
          'name': name,
          'url': 'https://cdn.invalid/a.mp4',
        }, addonName: blank).headline;
        expect(headline('MovieUrn\n1080p'), 'MovieUrn');
        expect(headline('1080p'), 'Stremio');
      }
    });

    test('qualityLabel falls back to CAM, Torrent and Auto', () {
      expect(
        parse(const {'url': 'https://x/a', 'title': 'HDCAM'}).qualityLabel,
        'CAM',
      );
      expect(parse(const {'infoHash': 'aa'}).qualityLabel, 'Torrent');
      expect(parse(const {'url': 'https://x/a'}).qualityLabel, 'Auto');
      expect(
        parse(const {'url': 'https://x/a', 'name': '2K'}).qualityLabel,
        '2K',
      );
    });

    test('subtitleLine joins the label and text, else the file or quality', () {
      final both = parse(const {
        'url': 'https://x/a',
        'name': 'Server\n1080p',
        'title': 'A\nB',
      }, addonName: 'Other');
      expect(both.subtitleLine, 'Server · A · B');
      final file = parse(const {
        'url': 'https://x/a',
        'behaviorHints': {'filename': 'a.mkv'},
      });
      expect(file.subtitleLine, 'a.mkv');
      expect(parse(const {'url': 'https://x/a'}).subtitleLine, 'Auto');
    });

    test(
      'subtitleLine leaves out a line of the name that only says the quality '
      'the row shows',
      () {
        String line(String name, {String title = 'A'}) => parse({
          'url': 'https://x/a',
          'name': name,
          'title': title,
        }, addonName: 'Lumentrio').subtitleLine;
        for (final name in [
          '1080p',
          ' 1080P ',
          '1080',
          '720p',
          '4K',
          '4k',
          'UHD',
          '2160p',
          '2K',
          '1440p',
          // The add-on's own name and the quality, as most add-ons write it.
          'Lumentrio\n1080p',
          'Lumentrio · 4K',
        ]) {
          expect(line(name), 'A', reason: name);
        }
        for (final (name, said) in [
          // It says more than the quality.
          ('[RD+] 1080p', '[RD+] 1080p · A'),
          ('1080p HDR', '1080p HDR · A'),
          // The row says "4K" and "2K" of these.
          ('4320p', '4320p · A'),
          ('1600p', '1600p · A'),
          // No badge says it.
          ('CAM', 'CAM · A'),
        ]) {
          expect(line(name), said, reason: name);
        }
        // The row's quality is another one, by the first the text names.
        expect(line('4K\n1080p'), '1080p · A');
        // Neither says more, so the label is all there is.
        expect(line('2160p', title: 'UHD'), '4K');
      },
    );
  });

  group('hdr earns no rank', () {
    // HDR earns no rank: every SkyStream path shows it washed out (P1 spec 6;
    // the HDR research of 2026-10-11). The label stays.
    StremioStream hdrParse(String title) =>
        parse({'name': 'Lumentrio 1080p', 'title': title, 'infoHash': 'aa'});

    test('an HDR stream scores what its SDR twin scores', () {
      final sdr = hdrParse('Film.2019.1080p.WEB-DL 👤 10');
      final hdr = hdrParse('Film.2019.1080p.HDR.WEB-DL 👤 10');
      expect(hdr.isHdr, isTrue);
      expect(hdr.score, sdr.score);
    });

    test('so more seeders come first, HDR or not', () {
      final ranked = rankStremioStreams([
        hdrParse('Film.2019.1080p.HDR.WEB-DL 👤 10'),
        hdrParse('Film.2019.1080p.WEB-DL 👤 30'),
      ]);
      expect(ranked.first.isHdr, isFalse);
    });
  });

  group('ranking by title', () {
    StremioStream stream(
      String name,
      String title, {
      String addon = 'qrsverse',
      String url = 'https://files.invalid/v',
    }) => StremioStream(
      addon: idOf(addon),
      addonName: addon,
      name: name,
      title: title,
      url: url,
    );

    final twilight4k = stream(
      'The Twilight Saga: Breaking Dawn - Part 2\nFourKHDPod - 2160p',
      'PodCloud [QSL Server] BLURAY DOLBYVISION HDR HEVC DDP5 ATMOS X265 '
          '[32.97 GB]',
    );
    final twilight1080 = stream(
      'The Twilight Saga: Breaking Dawn - Part 2\nFourKHDPod - 1080p',
      'PodCloud [Pixelbasin] BLURAY HEVC X265 DDP5 DDP7 [4.08 GB]',
    );
    final younger = stream(
      'The Younger Generation (1929) Dual Audio {Hindi-English} BluRay 720p '
          '[850MB] | 1080p [1.5GB] x264\nLyraMovies - 1080p',
      'Q-Cloud[QSL Server] The.Younger.Generation.(1929).BluRay.1080p.x264.'
          'Hindi.Eng.AAC.2.0.1LyraMovies.tw.mkv[1.5 GB]',
    );
    final vvaan1080 = stream(
      'The Vvaan (2026) V2 HQ-HDTC Hindi (LiNE) 1080p 720p & 480p [x264/HEVC] '
          '| Full Movie\nHDpod4u',
      'PodCloud [QSL Server] HEVC [1.2 GB] 1080p',
    );
    final vvaanCastle = stream(
      'Vvan - Force of the Forrest\nTurretTvProvider - 720p',
      'Turret TV (Use VLC) - Hindi',
    );

    const vvaan = 'The Vvaan: Force of the Forrest';

    List<String?> names(List<StremioStream> ranked) => [
      for (final s in ranked) s.name?.split('\n').first,
    ];

    group('links that name a different film', () {
      test('go after the links to the film asked for', () {
        final ranked = rankStremioStreams(
          [twilight4k, younger, vvaanCastle, twilight1080, vvaan1080],
          title: vvaan,
          year: 2026,
        );
        expect(ranked.take(2), [vvaan1080, vvaanCastle]);
        expect(ranked.skip(2).toSet(), {twilight4k, twilight1080, younger});
        // Among themselves they keep the score's order.
        expect(ranked[2], twilight4k);
      });

      test('are found under a catalog name full of release words', () {
        // A QRSVerse catalog entry's name: HEVC, Hindi, 1080p are in the
        // Twilight links too, and must not count as naming the film.
        final ranked = rankStremioStreams(
          [twilight4k, vvaan1080],
          title:
              'The Vvaan (2026) V2 HQ-HDTC Hindi (LiNE) 1080p 720p & 480p '
              '[x264/HEVC] | Full Movie',
        );
        expect(ranked.first, vvaan1080);
      });

      test('keep a release under a translated name that has the year', () {
        final dune = stream(
          'Lumentrio\n1080p',
          'Dune.Part.Two.2024.1080p.WEB-DL.mkv',
          addon: 'lumentrio',
        );
        final duna = stream(
          'Lumentrio\n4k',
          'Duna - Parte Dois 2024 2160p WEB-DL DUAL 5.1',
          addon: 'lumentrio',
        );
        final other = stream(
          'Lumentrio\n4k',
          'Druhá světová válka s Tomem Hanksem E05-06 [SATRip] [CZ] 2160p',
          addon: 'lumentrio',
        );
        final ranked = rankStremioStreams(
          [other, dune, duna],
          title: 'Dune: Part Two',
          year: 2024,
        );
        expect(ranked, [duna, dune, other]);
      });
    });

    group('the score alone decides', () {
      test('for an add-on that never names the film', () {
        final bare4k = stream('WebBrookr\n4K', 'VidBay', addon: 'webbrookr');
        final ranked = rankStremioStreams(
          [vvaan1080, bare4k, twilight4k],
          title: vvaan,
          year: 2026,
        );
        expect(ranked.first, bare4k);
        expect(ranked.last, twilight4k);
      });

      test('for a title with no word distinctive enough to look for', () {
        final ranked = rankStremioStreams([vvaan1080, twilight4k], title: 'F1');
        expect(names(ranked), names([twilight4k, vvaan1080]));
      });

      test('when no link names the film', () {
        final ranked = rankStremioStreams(
          [younger, twilight4k],
          title: vvaan,
          year: 2026,
        );
        expect(ranked, [twilight4k, younger]);
      });
    });

    test('a tie keeps its order, past where the sort is stable by itself', () {
      // Dart's sort is a stable insertion sort up to 33 elements, so only a
      // longer list can lose the order without the index key.
      final tied = [
        for (var i = 0; i < 100; i++)
          StremioStream(
            addon: addon,
            addonName: 'Addon',
            url: 'https://cdn.invalid/$i.mkv',
            title: '1080p',
          ),
      ];
      expect(tied.map((s) => s.score).toSet(), hasLength(1));
      final ranked = rankStremioStreams(tied);
      for (var i = 0; i < tied.length; i++) {
        expect(identical(ranked[i], tied[i]), isTrue, reason: 'at $i');
      }
    });

    test('a tie keeps its order inside the suspect class too', () {
      // Half the streams name the film (and are not suspect), half name
      // another film of the same add-on (and are, all tied).
      final streams = [
        for (var i = 0; i < 100; i++)
          StremioStream(
            addon: addon,
            addonName: 'Addon',
            url: 'https://cdn.invalid/$i.mkv',
            title: i.isEven ? '1080p Zanzibar' : '1080p Other',
          ),
      ];
      final ranked = rankStremioStreams(streams, title: 'Zanzibar');
      final expected = [
        for (var i = 0; i < 100; i += 2) streams[i],
        for (var i = 1; i < 100; i += 2) streams[i],
      ];
      for (var i = 0; i < expected.length; i++) {
        expect(identical(ranked[i], expected[i]), isTrue, reason: 'at $i');
      }
    });

    test('two installs of one manifest id are one add-on, as in v2', () {
      // One install names the film, the other's links name another film:
      // the other's links go last, although its link scores higher.
      final installA = idOf('install-a');
      final installB = idOf('install-b');
      final names = StremioStream(
        addon: installA,
        addonName: 'Addon',
        manifestId: 'com.example.addon',
        url: 'https://cdn.invalid/a.mkv',
        title: 'Zanzibar 720p',
      );
      final other = StremioStream(
        addon: installB,
        addonName: 'Addon',
        manifestId: 'com.example.addon',
        url: 'https://cdn.invalid/b.mkv',
        title: 'Other Story 2160p',
      );
      expect(other.score, greaterThan(names.score));
      expect(rankStremioStreams([other, names], title: 'Zanzibar'), [
        names,
        other,
      ]);
      // With no manifest id the scope is the host label (Ruling 2G-18: no
      // address, which can hold a key, is in it), so these two installs, on
      // two hosts, are two add-ons and the score decides. Two id-less
      // add-ons on one host would count as one, where v2's full address kept
      // them apart.
      final bareA = StremioStream(
        addon: installA,
        addonName: 'Addon',
        url: 'https://cdn.invalid/a.mkv',
        title: 'Zanzibar 720p',
      );
      final bareB = StremioStream(
        addon: installB,
        addonName: 'Addon',
        url: 'https://cdn.invalid/b.mkv',
        title: 'Other Story 2160p',
      );
      expect(rankStremioStreams([bareA, bareB], title: 'Zanzibar'), [
        bareB,
        bareA,
      ]);
    });

    test('a year counts only as a standalone number, as v2 read it', () {
      // Another add-on's link names the film, so a link that does not is
      // last; this one carries only the year.
      final namesFilm = stream('Lumentrio', 'Zanzibar 720p', addon: 't');
      StremioStream withYear(String title) =>
          stream('Lumentrio', title, addon: 't', url: 'https://cdn.invalid/v');
      final dotted = withYear('Movie.2019.1080p');
      final underscored = withYear('Movie_2019_1080p');
      final ranked = rankStremioStreams(
        [namesFilm, underscored, dotted],
        title: 'Zanzibar',
        year: 2019,
      );
      // Dotted: the year is its own run, so it names the film; the
      // underscored one has no boundary at `_`, so it does not, and goes last
      // although its score is the same.
      expect(dotted.numbers, contains('2019'));
      expect(underscored.numbers, isNot(contains('2019')));
      expect(ranked, [dotted, namesFilm, underscored]);
    });
  });

  group('v2\'s scoring and naming rules, one by one', () {
    StremioStream direct(
      String title, {
      String url = 'https://cdn.invalid/v',
    }) =>
        StremioStream(addon: addon, addonName: 'Addon', url: url, title: title);

    test('words and numbers cannot be changed, so a cached stream is safe', () {
      final stream = direct('Dune 2019');
      expect(() => stream.words.add('x'), throwsUnsupportedError);
      expect(() => stream.numbers.add('1'), throwsUnsupportedError);
    });

    test('a 1440p stream scores 110 over the direct 45', () {
      expect(direct('Film 1440p').score, 45 + 110);
    });

    test('seeders count up to 60, so 100 seeders add 30', () {
      expect(direct('Film 👤 100').score, 45 + 30);
    });

    test('size counts up to 20 GiB, so 32 GB adds 20', () {
      expect(direct('Film 💾 32 GB').score, 45 + 20);
    });

    test('a title\'s words stop at its year', () {
      final ranked = rankStremioStreams([
        direct('Dune 1080p'),
        direct('Remastered 1080p'),
      ], title: 'Dune 2021 Remastered');
      // Only `dune` is looked for, so `Remastered` names nothing.
      expect(ranked.map((s) => s.title), ['Dune 1080p', 'Remastered 1080p']);
      final alone = rankStremioStreams([
        direct('Remastered 1080p'),
        direct('Dune 1080p'),
      ], title: 'Dune 2021 Remastered');
      expect(alone.map((s) => s.title), ['Dune 1080p', 'Remastered 1080p']);
    });

    test('a title\'s leading bracket is not part of its words', () {
      final ranked = rankStremioStreams([
        direct('Other Story 2160p'),
        direct('Dune 720p'),
      ], title: '[4K] Dune');
      // `4k` is under three letters anyway; the point is `dune` alone is
      // looked for, which sorts the film first.
      expect(ranked.map((s) => s.title), ['Dune 720p', 'Other Story 2160p']);
    });

    test('a link names the film in its decoded path', () {
      final film = direct(
        '720p',
        url: 'https://cdn.invalid/Zanzibar%20Film.mkv',
      );
      final other = direct('2160p', url: 'https://cdn.invalid/Other.mkv');
      // The same add-on: the link that does not name the film goes last.
      expect(rankStremioStreams([other, film], title: 'Zanzibar'), [
        film,
        other,
      ]);
      expect(film.words, contains('zanzibar'));
      // An escaped letter is read, not left as hex digits.
      final escaped = direct('720p', url: 'https://cdn.invalid/Caf%C3%A9.mkv');
      expect(escaped.words, contains('café'));
    });

    test('a path with a bad escape does not throw', () {
      final stream = direct('720p', url: 'https://cdn.invalid/%FF.mkv');
      expect(stream.score, 45 + 45);
    });

    test('a name of 41 characters is no provider, 40 is', () {
      StremioStream named(int length) => StremioStream(
        addon: addon,
        addonName: 'Addon',
        url: 'https://cdn.invalid/v',
        name: 'A' * length,
      );
      // A bare token is at most 32 characters, so give it a separator.
      StremioStream chip(int length) => StremioStream(
        addon: addon,
        addonName: 'Addon',
        url: 'https://cdn.invalid/v',
        name: '${'A' * length}\n1080p',
      );
      expect(named(41).providerName, isNull);
      expect(chip(40).providerName, 'A' * 40);
      expect(chip(41).providerName, isNull);
    });
  });

  group('scores are fields', () {
    test('a stream the parser made has them filled, with v2\'s values', () {
      final parser = stremioStreamsParser(addon, 'Addon');
      final streams = parser(const {
        'streams': [
          {
            'url': 'https://cdn.invalid/Dune.2019.mkv',
            'name': '[RD+] 4K',
            'title': 'Dune 2019 2160p HDR',
          },
          {'infoHash': 'aabbcc', 'title': 'Other.Film.720p 👤 40'},
          {'url': 'https://cdn.invalid/cam.mkv', 'title': 'CAM'},
        ],
      })!;
      final cached = streams[0];
      final torrent = streams[1];
      final cam = streams[2];

      expect(cached.qualityScore, 2160);
      // 70 cached + 45 direct + 140 for 4K.
      expect(cached.score, 255);
      expect(
        cached.words,
        containsAll(['dune', '2019', '2160p', 'hdr', 'mkv']),
      );
      expect(cached.numbers, containsAll(['2019']));

      expect(torrent.qualityScore, 720);
      // 45 for 720p + 20 for 40 seeders (40 / 2).
      expect(torrent.score, 65);
      expect(torrent.words, containsAll(['other', '720p']));
      expect(torrent.numbers, contains('40'));

      expect(cam.qualityScore, 0);
      // 45 direct - 150 CAM.
      expect(cam.score, -105);
      expect(cam.words, contains('cam'));
    });

    test('a stream made by hand has them too', () {
      final stream = StremioStream(
        addon: addon,
        addonName: 'Addon',
        infoHash: 'aa',
        title: '1080p 👤 10',
      );
      expect(stream.qualityScore, 1080);
      // 85 for 1080p + 5 for 10 seeders.
      expect(stream.score, 90);
    });
  });

  // Phase 4's 4A-R4: one way to read a height and one score, which Stremio's
  // streams and Nuvio's links share.
  group('what both systems\' links are read and scored by', () {
    test('a height is read from whole words, else the text names none', () {
      final heights = <String, int?>{
        'Film 4K': 2160,
        'Film UHD BluRay': 2160,
        'Film.2160p.WEB': 2160,
        '2160': 2160,
        '2K': 1440,
        'Film 1440p': 1440,
        'Film.2019.1080p.x264': 1080,
        '1080i': 1080,
        '720 p': 720,
        'MoviesLedge 1080': 1080,
        'Film_1080p_WEB': 1080,
        '576p': 576,
        // A site's name is no height: v2 read this one as 4K for Nuvio.
        '4KHDPod': null,
        '\u200b4KHDPod': null,
        'UHDFlicks': null,
        // Nor is HDR (720p, to v2's guess), a year or a count of seeders.
        // "FHD" and "HD" are read for Nuvio alone: v2 gave Stremio's no points.
        'Film HDR': null,
        'Film FHD': null,
        'Film Full HD': null,
        'Film HD': null,
        'Film 2019': null,
        '1360 seeds': null,
        '000p': null,
        '': null,
      };
      for (final MapEntry(key: text, value: height) in heights.entries) {
        expect(sourceHeightOf(text), height, reason: '"$text"');
      }
    });

    test('each fact earns the points v2 gave it, and HDR none', () {
      int points({
        bool isDirect = false,
        int? height,
        int? bytes,
        int? seeders,
        bool isCached = false,
        bool isCam = false,
        bool isHdr = false,
      }) => sourceScore(
        LinkFacts(
          isDirect: isDirect,
          height: height,
          bytes: bytes,
          seeders: seeders,
          isCached: isCached,
          isCam: isCam,
          isHdr: isHdr,
        ),
      );
      const gib = 1024 * 1024 * 1024;

      expect(points(), 0);
      expect(
        [
          for (final height in [4320, 2160, 1440, 1080, 720, 719, 480])
            points(height: height),
        ],
        [140, 140, 110, 85, 45, 0, 0],
      );
      expect(points(isCached: true), 70);
      expect(points(isDirect: true), 45);
      expect(points(isCam: true), -150);
      expect(
        [
          for (final seeders in [0, 10, 60, 5000]) points(seeders: seeders),
        ],
        [0, 5, 30, 30],
      );
      expect(
        [
          for (final size in [1, 8, 20, 90]) points(bytes: size * gib),
        ],
        [1, 8, 20, 20],
      );
      expect(points(isHdr: true), 0);
      // And they add up.
      expect(
        points(
          isDirect: true,
          height: 2160,
          bytes: 8 * gib,
          seeders: 10,
          isCached: true,
          isCam: true,
          isHdr: true,
        ),
        45 + 140 + 8 + 5 + 70 - 150,
      );
    });

    test('with an order of its own a height earns by its place there, the '
        'rest is as it was, and one too high for the device comes last', () {
      const phone = HeightOrder(
        [
          StreamQualityTier.q1080,
          StreamQualityTier.q720,
          StreamQualityTier.q480,
          StreamQualityTier.q360,
          StreamQualityTier.q1440,
          StreamQualityTier.q4k,
        ],
        beyond: {StreamQualityTier.q1440, StreamQualityTier.q4k},
      );
      int points(int? height, {bool isDirect = false, bool isCached = false}) =>
          sourceScore(
            LinkFacts(
              isDirect: isDirect,
              isCached: isCached,
              height: height,
              seeders: 60,
              bytes: 20 * 1024 * 1024 * 1024,
            ),
            heights: phone,
          );
      const rest = 30 + 20;
      expect(
        [
          for (final height in [1080, 720, 480, 360, null, 0]) points(height),
        ],
        [
          for (final own in [140, 110, 85, 45, 0, 0]) own + rest,
        ],
      );
      expect(points(1080, isDirect: true, isCached: true), 140 + 115 + rest);
      // Whatever else speaks for it, it is behind the poorest of the others.
      final worst = sourceScore(
        const LinkFacts(isDirect: false, isCam: true),
        heights: phone,
      );
      expect(points(2160, isDirect: true, isCached: true), lessThan(worst));
      expect(points(1440, isDirect: true, isCached: true), lessThan(worst));
    });

    test('a stream is worth what its facts are, and what it was in v2', () {
      StremioStream direct(String title, {int? videoSize}) => StremioStream(
        addon: addon,
        addonName: 'Addon',
        url: 'https://cdn.invalid/v',
        title: title,
        videoSize: videoSize,
      );
      StremioStream torrent(String title) => StremioStream(
        addon: addon,
        addonName: 'Addon',
        infoHash: 'aa',
        title: title,
      );
      final scores = {
        direct('[RD+] Film 2160p HDR 💾 8.4 GB'): 70 + 45 + 140 + 8,
        direct('Film 1080p 💾 1.6 GB'): 45 + 85 + 2,
        direct('Film 720p 820 MB'): 45 + 45 + 1,
        direct('Film 576p'): 45,
        direct('Film'): 45,
        // The add-on's own size counts, not the text's.
        direct('Film 1080p 9 GB', videoSize: 3221225472): 45 + 85 + 3,
        direct('4KHDPod Film'): 45,
        torrent('Film 1080p 👤 96 💾 2.1 GB'): 85 + 30 + 2,
        torrent('Film 4K 👤 3'): 140 + 2,
        torrent('Film HDCAM 1080p 👤 500'): -150 + 85 + 30,
      };
      for (final MapEntry(key: stream, value: score) in scores.entries) {
        expect(stream.score, score, reason: stream.title);
        expect(sourceScore(stream.facts), score, reason: stream.title);
      }
    });

    test('a text is read once, and what a link says of itself apart from its '
        'text wins over it', () {
      const text = '[RD+] Film.1080p.HDR.HDCAM 👤 42 💾 2 GB';
      LinkFacts.debugReads = 0;
      final read = LinkFacts.read(text, isDirect: true);
      expect(read.height, 1080);
      expect(read.bytes, 2 * 1024 * 1024 * 1024);
      expect(read.seeders, 42);
      expect(read.isDirect, isTrue);
      expect(read.isCached, isTrue);
      expect(read.isCam, isTrue);
      expect(read.isHdr, isTrue);
      final given = LinkFacts.read(text, isDirect: false, bytes: 5, seeders: 7);
      expect((given.height, given.bytes, given.seeders), (1080, 5, 7));
      expect(given.isDirect, isFalse);
      expect(LinkFacts.debugReads, 2);
      // Fewer than none is no count, so the text's stands.
      expect(LinkFacts.read(text, isDirect: true, seeders: -1).seeders, 42);
      expect(LinkFacts.read(text, isDirect: true, seeders: 0).seeders, 0);
      expect(LinkFacts.read('', isDirect: true, seeders: -1).seeders, isNull);
      LinkFacts.debugReads = 2;

      // A stream reads its text when it is made, and never after.
      final stream = parse(const {'url': 'https://x/a', 'title': text});
      expect(LinkFacts.debugReads, 3);
      sourceScore(stream.facts);
      rankStremioStreams([stream, stream], title: 'Film', year: 2019);
      expect(LinkFacts.debugReads, 3);
      // A height read by itself is a text read too.
      expect(sourceHeightOf(text), 1080);
      expect(LinkFacts.debugReads, 4);
    });

    test('which streams look like another film is told by itself too, for a '
        'list that holds other links as well', () {
      StremioStream stream(String title, {String host = 'one'}) =>
          StremioStream(
            addon: idOf(host),
            addonName: 'Addon',
            url: 'https://cdn.invalid/v',
            title: title,
          );
      final streams = [
        stream('Other Story 2160p'),
        stream('Zanzibar 720p'),
        // Another add-on, which never names the film.
        stream('Server 1', host: 'two'),
      ];
      expect(namesAnotherFilm(streams, title: 'Zanzibar'), [
        true,
        false,
        false,
      ]);
      expect(namesAnotherFilm(streams), [false, false, false]);
      expect(namesAnotherFilm(const [], title: 'Zanzibar'), isEmpty);
    });
  });

  // The final review's Recommendation 2, ruled in 2G-33: what a label reads
  // is worked out when the stream is made, so a label read on the UI isolate
  // runs no pattern over add-on text.
  group('what labels read is worked out once, when the stream is made', () {
    // About 100,000 characters naming no HDR and no CAM, with the seeders and
    // the size at the very end: a pattern run at each read would scan it all.
    final title = '${'Movie.Name.2019.1080p.WEB ' * 3900}👤 42 💾 2.4 GB';
    StremioStream make() => StremioStream(
      addon: addon,
      addonName: 'QRSVerse',
      url: 'https://cdn.invalid/a.mkv',
      name: 'MovieUrn 1080p',
      title: title,
    );

    test('the values', () {
      final stream = make();
      expect(stream.isHdr, isFalse);
      expect(stream.isCam, isFalse);
      expect(stream.seeders, 42);
      expect(stream.sizeBytes, (2.4 * 1024 * 1024 * 1024).round());
      expect(stream.providerName, 'MovieUrn');
    });

    test('reading one again costs nothing: 1,000 reads of each take well '
        'under 50 ms, over a text of 100,000 characters', () {
      expect(title.length, greaterThan(100000));
      final stream = make();
      final reads = <String, Object? Function()>{
        'isHdr': () => stream.isHdr,
        'isCam': () => stream.isCam,
        'seeders': () => stream.seeders,
        'sizeBytes': () => stream.sizeBytes,
        'providerName': () => stream.providerName,
      };
      for (final MapEntry(key: what, value: read) in reads.entries) {
        final used = threadTime(() {
          for (var i = 0; i < 1000; i++) {
            read();
          }
        });
        expect(used.inMilliseconds, lessThan(50), reason: what);
      }
    });

    test('the provider a label reads is the one worked out, not one made '
        'again at each read', () {
      final stream = make();
      expect(identical(stream.providerName, stream.providerName), isTrue);
    });
  });

  // The final review's Recommendation 3: each ranking pattern that reads
  // add-on text, fed 100,000 characters of its worst input, in well under
  // 200 ms. A stream made by hand cuts nothing: its text reaches the patterns
  // that run when it is made whole, and its name reaches the chip's patterns
  // cut to 256 (I1). The quality-peeling pattern's cases are I1's, below.
  group('every ranking pattern stays fast on 100,000 characters of its '
      'worst input', () {
    void made({String? name, String? title}) {
      expect((name ?? title)!.length, greaterThanOrEqualTo(100000));
      late final StremioStream stream;
      final used = threadTime(
        () => stream = StremioStream(
          addon: addon,
          addonName: 'Addon',
          url: 'https://cdn.invalid/a.mkv',
          name: name,
          title: title,
        ),
      );
      expect(stream.score, isA<int>());
      expect(used.inMilliseconds, lessThan(200));
    }

    void ranked(String title) {
      expect(title.length, greaterThanOrEqualTo(100000));
      final streams = [
        parse(const {'url': 'https://cdn.invalid/a.mkv', 'title': 'A 1080p'}),
      ];
      late final List<StremioStream> order;
      final used = threadTime(
        () => order = rankStremioStreams(streams, title: title, year: 2019),
      );
      expect(order, hasLength(1));
      expect(used.inMilliseconds, lessThan(200));
    }

    test('resolution: digits before a run of spaces, with no p or i', () {
      made(title: '1080${' ' * 100000}x');
    });

    test('bare resolution: near misses, "x216" over and over', () {
      made(title: 'x216' * 25000);
    });

    test('4K: near misses, "uh " and "216 " over and over', () {
      made(title: 'uh 216 ' * 14286);
    });

    test('2K: near misses, "144 " over and over', () {
      made(title: '144 ' * 25000);
    });

    test('cached debrid: a tag never closed, "[rd" over and over', () {
      made(title: '[rd' * 33334);
    });

    test('standalone numbers: a run of digits that ends inside a word', () {
      made(title: '${'1' * 100000}a');
    });

    test('words: one word of 100,000 letters, then 50,000 short ones', () {
      made(title: 'a' * 100000);
      made(title: 'a ' * 50000);
    });

    test('the bracket chip: an open bracket never closed, as the name', () {
      made(name: '[${'a' * 100000}');
    });

    test('the chip separator and the short token: a name with neither', () {
      made(name: 'a' * 100000);
    });

    test('quality-only: a cached tag before a run of digits, as the name', () {
      made(name: '[rd+]${'1' * 100000}');
    });

    test("the title's leading brackets: an open bracket over and over", () {
      ranked('[' * 100000);
    });

    test("the title's year and brackets: near misses, \"19\" over and "
        'over', () {
      ranked('19' * 50000);
    });
  });

  // The final review's I1: providerName's quality-peeling pattern re-scanned
  // a run of separators from each start inside it, and a name has no cap of
  // its own when a stream is made by hand, so one long name froze every label
  // read on the UI isolate. Each case makes the stream, whatever it works out
  // then, and reads one label, in well under 200 ms.
  group('every label stays fast over a 100,000-character name', () {
    final hostile = <String, String>{
      'a run of separators': 'a${' -' * 50000}',
      // Inside the name: a carriage return at its end would be trimmed.
      'quality tokens before a carriage return': '${'a 1080p ' * 12500}\rx',
      '"seeders" and a run of spaces': 'seeders${' ' * 100000}',
    };
    final labels = <String, Object? Function(StremioStream stream)>{
      'providerName': (stream) => stream.providerName,
      'headline': (stream) => stream.headline,
      'subtitleLine': (stream) => stream.subtitleLine,
      'qualityLabel': (stream) => stream.qualityLabel,
      'describeStremioStream': describeStremioStream,
      'stremioStreamResults': (stream) => stremioStreamResults([stream]),
    };
    for (final MapEntry(key: what, value: name) in hostile.entries) {
      for (final MapEntry(key: label, value: read) in labels.entries) {
        test('$label, over $what', () {
          expect(name.length, greaterThanOrEqualTo(100000));
          final used = threadTime(
            () => read(
              StremioStream(
                addon: addon,
                addonName: 'Addon',
                url: 'https://cdn.invalid/a.mkv',
                name: name,
              ),
            ),
          );
          expect(used.inMilliseconds, lessThan(200));
        });
      }
    }
  });
}
