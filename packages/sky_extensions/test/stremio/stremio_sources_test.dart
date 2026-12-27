import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        StreamQualityTier,
        detectStreamQualityTier;
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  const addon = ExtensionId(
    ExtensionSystem.stremio,
    'https://addon.invalid/manifest.json',
  );

  StremioStream source({
    required String addonName,
    String? name,
    String? title,
    String? filename,
    String url = 'https://cdn.invalid/a.mp4',
  }) => StremioStream(
    addon: addon,
    addonName: addonName,
    manifestId: 'test',
    url: url,
    name: name,
    title: title,
    filename: filename,
  );

  group('stremioStreamResults', () {
    test('the provider is the add-on, then the server its stream names; the '
        'label names neither', () {
      final result = stremioStreamResults([
        source(
          addonName: 'QRSVerse Bridge',
          name: 'MovieUrn\n1080p',
          title: 'Waiting Hai',
        ),
      ]).single;
      expect(result.providerName, 'QRSVerse Bridge · MovieUrn');
      expect(result.source, '1080p');
    });

    test('says the height it was read with, and none when nobody knows it: '
        'never 0, which is an adaptive link', () {
      int? quality(String title) =>
          stremioStreamResults([source(addonName: 'A', title: title)])
              .single
              .quality;
      expect(quality('Film 4K'), 2160);
      expect(quality('Film 1080p'), 1080);
      expect(quality('Film 576p'), 576);
      expect(quality('Film WEB-DL'), isNull);
      expect(quality('Film 000p'), isNull);
    });

    test("the file's name is the add-on's own, or the first line of its text "
        'that reads as one', () {
      String? named({String? title, String? filename}) => stremioStreamResults([
        source(addonName: 'A', title: title, filename: filename),
      ]).single.fileName;
      expect(
        named(filename: ' Film.1080p.mkv ', title: 'Film 4K'),
        'Film.1080p.mkv',
      );
      expect(
        named(filename: 'Film\r\nPart 1\u202e.mkv'),
        'Film Part 1 .mkv',
        reason: 'a row has one line for it, in one direction',
      );
      expect(named(filename: 'magnet:?xt=urn:btih:abc'), isNull);
      expect(named(title: 'Film.Trailer.mp4\n💾 2.1 GB'), 'Film.Trailer.mp4');
      expect(named(title: '\nFilm (1973) 1080p BluRay'), endsWith('BluRay'));
      expect(named(title: 'The Film\nFilm.1080p.mkv'), isNull);
      expect(named(title: '1080p\n2.1 GB'), isNull, reason: 'the label has it');
      expect(named(title: '👤 12 💾 2.1 GB'), isNull);
      expect(named(), isNull);
    });

    test("an address in a file's name is cut to its host, and a copy keeps the "
        'name', () {
      final result = stremioStreamResults([
        source(addonName: 'A', filename: 'https://files.invalid/k3y/Film.mkv'),
      ]).single;
      expect(result.fileName, isNot(contains('k3y')));
      expect(result.copyWith(quality: 720).fileName, result.fileName);
      expect(result.toJson().values, isNot(contains(result.fileName)));
    });

    test('an add-on whose name reads as a height lends it to no link', () {
      final result = stremioStreamResults([
        source(addonName: 'Cinema HD', name: 'Server 1\nHindi'),
      ]).single;
      expect(result.quality, isNull);
      expect(result.source, 'Auto');
      expect(detectStreamQualityTier(result.source), StreamQualityTier.unknown);
      expect(result.providerName, 'Cinema HD · Server 1');
    });

    test('knows the add-on that found it, and a copy does too', () {
      final result = stremioStreamResults([source(addonName: 'A')]).single;
      expect(result.finder, addon);
      expect(result.copyWith(url: 'https://x/b.mp4').finder, addon);
    });

    test('knows the torrent a debrid copy was made from, and no other link '
        'does', () {
      const madeFrom = (magnet: 'magnet:?xt=urn:btih:ab', filename: 'a.mkv');
      final results = stremioStreamResults([
        StremioStream(
          addon: addon,
          addonName: 'Addon',
          url: 'https://x/a.mp4',
          madeFrom: madeFrom,
        ),
        StremioStream(addon: addon, addonName: 'Addon', url: 'https://x/b.mp4'),
      ]);
      expect(results.map((result) => result.madeFrom), [madeFrom, null]);
    });

    test('single-provider add-on keeps add-on as providerName', () {
      final stream = source(addonName: 'Lumentrio', name: '1080p BluRay');
      final results = stremioStreamResults([stream]);
      expect(results.single.providerName, 'Lumentrio');
      expect(results.single.source, contains('1080p'));
    });

    test('the selected row goes first and is not listed twice', () {
      final a = source(addonName: 'A', name: '720p', url: 'https://x/a.mp4');
      final b = source(addonName: 'B', name: '1080p', url: 'https://x/b.mp4');
      final c = source(addonName: 'C', name: '480p', url: 'https://x/c.mp4');
      final results = stremioStreamResults([a, b, c], selected: b);
      expect(results.map((r) => r.url), [
        'https://x/b.mp4',
        'https://x/a.mp4',
        'https://x/c.mp4',
      ]);
    });

    test('a torrent plays as its magnet; one with nothing to play is out', () {
      final torrent = StremioStream(
        addon: addon,
        addonName: 'T',
        infoHash: 'abc123',
        title: '1080p 👤 12 💾 2.0 GB',
      );
      final youtube = StremioStream(addon: addon, addonName: 'Y', ytId: 'x');
      final results = stremioStreamResults([torrent, youtube]);
      expect(results, hasLength(1));
      expect(results.single.url, startsWith('magnet:?xt=urn:btih:abc123'));
      expect(results.single.source, '1080p · Torrent · 2.0 GB · 12 seeds');
    });

    test("a stream's binge group carries over, so the next episode can go on "
        'with the same release', () {
      final results = stremioStreamResults([
        StremioStream(
          addon: addon,
          addonName: 'A',
          url: 'https://x/a.mkv',
          bingeGroup: 'a-1080p',
        ),
        source(addonName: 'B', url: 'https://x/b.mkv'),
      ]);
      expect(results.map((result) => result.bingeGroup), ['a-1080p', null]);
    });

    test('proxy headers and subtitles carry over, labelled', () {
      final stream = StremioStream(
        addon: addon,
        addonName: 'A',
        url: 'https://x/a.mkv',
        proxyHeaders: const {'Referer': 'https://site.invalid'},
        subtitles: const [
          StremioSubtitle(id: '1', url: 'https://x/a.srt', lang: 'pob'),
          StremioSubtitle(id: '2', url: 'https://x/b.srt', lang: 'fin'),
        ],
      );
      final result = stremioStreamResults([
        stream,
      ], languageName: _names).single;
      expect(result.headers, {'Referer': 'https://site.invalid'});
      expect(result.subtitles!.map((s) => s.label), [
        'Portuguese (Brazil)',
        'Finnish',
      ]);
      expect(result.subtitles!.map((s) => s.lang), ['pob', 'fin']);
    });
  });

  group('describeStremioStream', () {
    test('leads with quality and lists HDR, cached, size and seeds', () {
      final stream = StremioStream(
        addon: addon,
        addonName: 'Debrid',
        url: 'https://x/a.mkv',
        name: '[RD+] 4K',
        title: 'Film HDR 👤 8 💾 1.5 GB',
      );
      expect(
        describeStremioStream(stream),
        '4K · HDR · Cached · 1.5 GB · 8 seeds',
      );
    });

    test('a size reads as the add-on wrote it, in GB and in MB', () {
      String sized(String size) => describeStremioStream(
        StremioStream(
          addon: addon,
          addonName: 'Direct',
          url: 'https://x/a.mkv',
          title: 'Film 720p 💾 $size',
        ),
      );
      expect(sized('8.4 GB'), '720p · 8.4 GB');
      expect(sized('1023.0 MB'), '720p · 1023.0 MB');
      expect(sized('820.0 MB'), '720p · 820.0 MB');
    });
  });

  group('stremioSubtitleLabel', () {
    String label(String lang) =>
        stremioSubtitleLabel(lang, languageName: _names);

    // As the OpenSubtitles add-on codes them (2026-10-11: 53 codes over 816
    // subtitles of 13 titles), half of which showed as "Fin" or "Pob".
    test('names every language the table knows, as the table names it', () {
      expect(label('fin'), 'Finnish');
      expect(label('hrv'), 'Croatian');
      expect(label('slo'), 'Slovak');
      expect(label('tgl'), 'Filipino');
      expect(label('eng'), 'English');
      expect(label('urd'), 'Urdu');
    });

    test('and the variants the OpenSubtitles add-on files apart', () {
      expect(label('pob'), 'Portuguese (Brazil)');
      expect(label('spl'), 'Spanish (Latin America)');
      expect(label('spn'), 'Spanish (Spain)');
      expect(label('zht'), 'Chinese (Traditional)');
      expect(label('zhe'), 'Chinese (Bilingual)');
      // And as other add-ons tag them.
      expect(label('pt-BR'), 'Portuguese (Brazil)');
      expect(label('zh-TW'), 'Chinese (Traditional)');
    });

    test('variants win over the table', () {
      expect(
        stremioSubtitleLabel('pob', languageName: (_) => 'Portuguese'),
        'Portuguese (Brazil)',
      );
    });

    test('shows a code it does not know as the add-on gave it', () {
      expect(label('xyz'), 'Xyz');
      expect(stremioSubtitleLabel('xyz'), 'Xyz');
    });

    test('asks the table with the trimmed, lower-case code', () {
      final asked = <String>[];
      stremioSubtitleLabel(
        ' ENG ',
        languageName: (code) {
          asked.add(code);
          return null;
        },
      );
      expect(asked, ['eng']);
    });

    test('a blank code is Unknown', () {
      expect(stremioSubtitleLabel(''), 'Unknown');
      expect(stremioSubtitleLabel('   ', languageName: _names), 'Unknown');
    });
  });
}

/// The player's table, as far as the cases above need.
const Map<String, String> _table = {
  'fin': 'Finnish',
  'hrv': 'Croatian',
  'slo': 'Slovak',
  'tgl': 'Filipino',
  'eng': 'English',
  'urd': 'Urdu',
};

String? _names(String code) => _table[code];
