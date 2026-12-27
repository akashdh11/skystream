// What a Nuvio run answers (plan 2E-3): v2's stream results
// (`NuvioStreamResult.fromJson`), read tolerantly, and the run's parser,
// `parseNuvioRun`, which the pool's worker applies to the run's envelope.
//
// The results and stream-result cases are v2's
// (`test/core/nuvio/nuvio_test.dart`), their values kept and their hosts
// moved to `.invalid`. The tolerance, cap and envelope cases are new.

import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show StreamQualityTier, StreamResult, detectStreamQualityTier;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/src/nuvio/nuvio_facts.dart';
import 'package:sky_extensions/src/nuvio/nuvio_models.dart';
import 'package:sky_extensions/src/nuvio/nuvio_results.dart';
import 'package:sky_test/thread_time.dart';

const repo = 'https://repo.invalid/main/manifest.json';

/// A scraper named [name], which a run's streams are stamped with.
NuvioScraper scraperNamed(String name) => NuvioScraper(
  repositoryUrl: repo,
  scraperId: 's',
  name: name,
  version: '1.0.0',
  filename: 's.js',
);

/// [json] read as one stream of a run of a scraper named [scraperName], and
/// stamped with it, as the runtime has it done.
NuvioStream? streamOf(Map<String, Object?> json, {String scraperName = 'S'}) =>
    NuvioStream.fromJson(
      json,
      writtenBy: NuvioScraperName(scraperName),
    )?.foundBy(scraperNamed(scraperName));

/// The streams [value] parses to.
List<NuvioStream> streamsOf(Object? value) {
  final answer = parseNuvioRun(value);
  expect(answer, isA<NuvioStreamsAnswer>());
  return (answer! as NuvioStreamsAnswer).streams;
}

/// Times one warm run of [read], which feeds 100,000 characters of its worst
/// input to one pattern or read: under 200 ms (Ruling 2E-18, 2G's C1). The
/// first, untimed run compiles the path; a super-linear one fails either way.
void fast(void Function() read) {
  read();
  expect(threadTime(read).inMilliseconds, lessThan(200));
}

/// U+1F600: one character, two UTF-16 code units.
const emoji = '\u{1F600}';

/// A value with no JSON.
final class _Opaque {}

void main() {
  group('results', () {
    test('maps a real 4KHDPod-style result onto a playable stream', () {
      final result = streamOf(const {
        'name': '4KHDPod | 2160p | Dual-Audio',
        'title': 'Fight Club (1999)',
        'url': 'https://cdn.invalid/52231a5f',
        'quality': '2160p',
        'size': '66.39GB',
        'headers': {'Referer': 'https://origin.invalid/'},
        'subtitles': [
          {
            'url': 'https://x.invalid/sub.srt',
            'language': 'eng',
            'name': 'English',
          },
        ],
      }, scraperName: '4KHDPod');

      expect(result, isNotNull);
      expect(result!.isTorrent, isFalse);
      expect(result.label, contains('2160p'));
      final stream = result.toStreamResult();
      expect(stream.url, startsWith('https://'));
      expect(stream.headers, {'Referer': 'https://origin.invalid/'});
      expect(stream.subtitles, hasLength(1));
      expect(stream.providerName, '4KHDPod');
    });

    test('accepts url objects, infoHash-only results and string numbers', () {
      final objectUrl = streamOf(const {
        'title': 'x',
        'url': {'url': 'https://a.invalid/b.mkv'},
        'seeders': '42',
      });
      expect(objectUrl!.url, 'https://a.invalid/b.mkv');
      expect(objectUrl.seeders, 42);

      final torrent = streamOf(const {'title': 'y', 'infoHash': 'abc123'});
      expect(torrent!.isTorrent, isTrue);
      expect(torrent.url, startsWith('magnet:?xt=urn:btih:abc123'));
      final episode = streamOf(const {
        'title': 'y',
        'infoHash': 'abc123',
        'fileIdx': 4,
      });
      expect(episode!.url, endsWith('&so=4'));

      expect(streamOf(const {'title': 'no link'}), isNull);
    });
  });

  group('stream results from real providers', () {
    test('takes headers out of behaviorHints.proxyHeaders.request', () {
      // Shape returned by 4KHDPod: the CDN 403s without that Referer.
      final result = streamOf(const {
        'name': '4KHDPod | 2160p',
        'title': 'Spider-Man',
        'url': 'https://cdn.invalid/file.mkv',
        'behaviorHints': {
          'notWebReady': true,
          'proxyHeaders': {
            'request': {
              'Referer': 'https://origin.invalid/',
              'User-Agent': 'Mozilla/5.0',
            },
          },
        },
      }, scraperName: '4KHDPod');

      expect(result, isNotNull);
      expect(result!.headers?['Referer'], 'https://origin.invalid/');
      expect(result.headers?['User-Agent'], 'Mozilla/5.0');
      expect(result.toStreamResult().headers?['Referer'], isNotNull);
    });

    test('strips the zero-width sort padding providers add', () {
      final result = streamOf(const {
        'name': '\u200b\ufeff\u200bProvider | 1080p',
        'title': '\ufeffMovie title',
        'url': 'https://cdn.invalid/a.mkv',
      }, scraperName: 'P');

      expect(result!.title, 'Movie title');
      expect(result.name, 'Provider | 1080p');
    });

    test('its height is known when only the title carries it', () {
      final result = streamOf(const {
        'title': 'Movie 2160p HDR',
        'url': 'https://cdn.invalid/a.mkv',
      }, scraperName: 'P');
      // The scraper named no quality of its own.
      expect(result!.quality, isNull);
      expect((result.facts.height, result.label), (2160, 'Movie 2160p HDR'));
    });

    test('a missing quality is guessed as every link\'s height is read: from '
        'whole words', () {
      // v2 looked for bare pieces of text, first hit first, so a site's name
      // made its links 4K and HDR read as 720p (phase 4's 4A-R4).
      final guesses = <String, int?>{
        '4KHDPod | 1080p | Dual-Audio': 1080,
        '4KHDPod | Dual-Audio': null,
        'Movie HDR': null,
        'Movie 4K': 2160,
        'Movie 2K': 1440,
        'Movie 1080 HD': 1080,
        'Movie 720p': 720,
        'Movie 576p': 576,
        'Movie 480p': 480,
        'Movie 360p': 360,
        'Movie': null,
      };
      for (final MapEntry(key: name, value: height) in guesses.entries) {
        final result = streamOf({
          'name': name,
          'title': 'Fight Club (1999)',
          'url': 'https://cdn.invalid/a.mkv',
        }, scraperName: '4KHDPod');
        expect(result!.facts.height, height, reason: '"$name"');
        expect(
          result.label,
          height == null
              ? 'Fight Club (1999)'
              : '${height}p · Fight Club (1999)',
        );
      }
    });

    test('formats a byte count when the provider sends one', () {
      final result = streamOf(const {
        'title': 'Movie',
        'url': 'https://cdn.invalid/a.mkv',
        'sizeBytes': 2147483648,
      }, scraperName: 'P');
      expect(result!.size, '2.0 GB');
    });

    test('accepts alternative url fields and object urls', () {
      final asObject = streamOf(const {
        'title': 'A',
        'url': {'url': 'https://cdn.invalid/b.mkv'},
      }, scraperName: 'P');
      expect(asObject!.url, 'https://cdn.invalid/b.mkv');

      final asLink = streamOf(const {
        'title': 'A',
        'link': 'https://cdn.invalid/c.mkv',
      }, scraperName: 'P');
      expect(asLink!.url, 'https://cdn.invalid/c.mkv');
    });

    test('an infoHash-only result becomes a magnet', () {
      final result = streamOf(const {
        'title': 'T',
        'infoHash': 'abc123',
      }, scraperName: 'P');
      expect(result!.url, startsWith('magnet:?xt=urn:btih:abc123'));
      expect(result.isTorrent, isTrue);
    });

    test('an embedded stream object carries its own quality and headers', () {
      // The shape several All-in-One providers return: the row label lives
      // on the outside, the stream (with the CDN's Referer) is embedded.
      final result = streamOf(const {
        'name': 'Provider row',
        'seeders': 7,
        'stream': {
          'url': 'https://cdn.invalid/embedded.mkv',
          'quality': '1080p',
          'behaviorHints': {
            'proxyHeaders': {
              'request': {'Referer': 'https://origin.invalid/'},
            },
          },
        },
      }, scraperName: 'P');

      expect(result, isNotNull);
      expect(result!.url, 'https://cdn.invalid/embedded.mkv');
      expect(result.quality, '1080p');
      expect(result.headers?['Referer'], 'https://origin.invalid/');
      // The outer entry still contributes what the embedded one lacks.
      expect(result.seeders, 7);
      expect(result.name, 'Provider row');
    });

    test(
      'an embedded object without url fields loses nothing from the outer',
      () {
        final result = streamOf(const {
          'name': 'Row',
          'url': 'https://cdn.invalid/plain.mkv',
          'quality': '720p',
        }, scraperName: 'P');
        expect(result!.url, 'https://cdn.invalid/plain.mkv');
        expect(result.quality, '720p');
      },
    );
  });

  group('the scraper a stream is stamped with', () {
    test('before it is stamped, a stream names no scraper', () {
      final stream = NuvioStream.fromJson(const {
        'url': 'https://cdn.invalid/a.mkv',
      })!;
      expect(stream.scraper, isNull);
      expect(stream.scraperName, '');
      expect(stream.title, isNull);
    });

    test('stamping gives the scraper, and its name as the provider', () {
      final scraper = scraperNamed('Prov');
      final stream = NuvioStream.fromJson(const {
        'title': 'Movie',
        'url': 'https://cdn.invalid/a.mkv',
        'provider': ' Mirror 2 ',
      })!.foundBy(scraper);
      expect(stream.scraper, scraper.id);
      expect(stream.scraper, ExtensionIds.nuvio(repo, 's'));
      expect(stream.scraperName, 'Prov');
      expect(stream.title, 'Movie');
      expect(stream.provider, 'Mirror 2');
      expect(stream.toStreamResult().providerName, 'Prov · Mirror 2');
    });

    test('one without a name leaves the provider alone, with nothing before '
        'it', () {
      for (final blank in ['', ' ', '\u200b']) {
        String provider(Map<String, Object?> json) => streamOf({
          'url': 'https://cdn.invalid/a.mkv',
          ...json,
        }, scraperName: blank)!.toStreamResult().providerName;
        expect(provider({'provider': 'Server'}), 'Server');
        expect(provider(const {}), '');
      }
    });

    test('a stream with no title nor name has none, and the player is told no '
        'height by its scraper\'s name', () {
      // v2 read `title ?? name ?? scraperName`, and ranked by that title:
      // every bare link of a scraper called "4K Hub" as 4K.
      final stream = streamOf(const {
        'url': 'https://cdn.invalid/a.mkv',
      }, scraperName: '\u200b4K Hub 1080p');
      expect(stream!.title, isNull);
      expect(stream.name, isNull);
      expect(stream.quality, isNull);
      final link = stream.toStreamResult();
      expect(link.quality, isNull);
      expect(link.source, 'Auto');
      expect(detectStreamQualityTier(link.source), StreamQualityTier.unknown);
      expect(link.providerName, '4K Hub 1080p');

      // Nor when that name, or nothing, is all its entry says.
      for (final title in ['Cinema HD', 'cinema hd', ' ']) {
        final named = streamOf({
          'url': 'https://cdn.invalid/a.mkv',
          'title': title,
        }, scraperName: 'Cinema HD')!.toStreamResult();
        expect((named.source, named.quality), ('Auto', null), reason: title);
      }
      final titled = streamOf(const {
        'url': 'https://cdn.invalid/a.mkv',
        'title': 'Server 2 Hindi',
      }, scraperName: 'Cinema HD')!.toStreamResult();
      expect(titled.source, 'Server 2 Hindi');
    });

    test('nor by that name inside its title, whose other words stay', () {
      StreamResult link(String scraperName, String title) => streamOf({
        'url': 'https://cdn.invalid/a.mkv',
        'title': title,
      }, scraperName: scraperName)!.toStreamResult();
      const labels = {
        'UHD Flicks · Server 2': 'Server 2',
        'UHD Flicks: (Hindi) Server 2': '(Hindi) Server 2',
        'Film (2024) - UHD.Flicks': 'Film (2024)',
        '[UHD Flicks] Film\nUHD Flicks | Hindi': 'Film · Hindi',
        '[UHD Flicks]': 'Auto',
        'UHD Flicks [UHD Flicks]': 'Auto',
        // The sign goes with the mark that is a part of it.
        'UHD Flicks \u25b6\ufe0f Film': 'Film',
        // Without that name a title is as it was sent.
        'Film ·': 'Film ·',
        '★ ★ ★': '★ ★ ★',
      };
      for (final MapEntry(key: title, value: label) in labels.entries) {
        final heard = link('UHD Flicks', title);
        expect((heard.source, heard.quality), (label, null), reason: title);
        expect(detectStreamQualityTier(label), StreamQualityTier.unknown);
      }
      // As it is written there, whatever its manifest writes.
      expect(link('UHDFlicks', 'UHD Flicks · Server 2').source, 'Server 2');
      // A name that reads as no height stays: it can be the film's.
      expect(link('Cinema', 'Cinema Paradiso').source, 'Cinema Paradiso');
      expect(link('TS Movies', 'TS Movies · 2').source, 'TS Movies · 2');
    });

    test('those words stay whole in any script, with the vowel sign on their '
        'last letter, and so does a flag at either end', () {
      for (final words in [
        'फिल्म हिन्दी',
        'ಕನ್ನಡ ಸಿನಿಮಾ',
        'சர்வர் தமிழ்',
        'หนังใหม่',
        // The flag is all that tells these two apart.
        'Server 2 🇮🇳',
        'Server 2 🇬🇧',
        '🇮🇳 Server 2',
      ]) {
        for (final title in ['UHD Flicks · $words', '$words - UHD Flicks']) {
          final label = streamOf({
            'url': 'https://cdn.invalid/a.mkv',
            'title': title,
          }, scraperName: 'UHD Flicks')!.label;
          expect(label, words, reason: title);
        }
      }
    });

    test('the player is told the height its row shows, wherever the link says '
        'it, and never 0, which is an adaptive link', () {
      int? quality(Map<String, Object?> json) =>
          streamOf({'url': 'https://cdn.invalid/v', ...json})!
              .toStreamResult()
              .quality;
      expect(quality({'quality': '1080p'}), 1080);
      expect(quality({'url': 'https://cdn.invalid/Film.2160p.mkv'}), 2160);
      expect(quality({'quality': 'HD', 'title': 'Film 2160p'}), 2160);
      expect(quality({'quality': 'Auto', 'name': 'Server 1080p'}), 1080);
      expect(quality({'quality': 'HD'}), 720);
      expect(quality({'title': 'Film FHD'}), 1080);
      expect(quality({'quality': 'Auto', 'title': 'Film'}), isNull);
      expect(quality(const {}), isNull);
    });

    test('the player\'s link knows the scraper that found it, and a copy does '
        'too', () {
      final link = streamOf(const {'url': 'https://cdn.invalid/a.mkv'})!
          .toStreamResult();
      expect(link.finder, scraperNamed('S').id);
      expect(link.copyWith(url: 'x').finder, scraperNamed('S').id);
    });

    test('a count of seeders below 0 is none', () {
      final stream = streamOf(const {
        'title': 'T',
        'url': 'https://cdn.invalid/a.mkv',
        'quality': '1080p',
        'seeders': -1,
      });
      expect(stream!.seeders, isNull);
      expect(stream.label, '1080p');
      // The entry's own count stands in for an embedded stream's that is none.
      final embedded = streamOf(const {
        'title': 'T',
        'seeders': 7,
        'stream': {'url': 'https://cdn.invalid/a.mkv', 'seeders': '-1'},
      });
      expect(embedded!.seeders, 7);
      final unshared = streamOf(const {
        'title': 'T',
        'infoHash': 'abc123',
        'seeders': 0,
      });
      expect(unshared!.label, '0 seeds');
    });

    test('the label lists quality, size, language and seeds', () {
      final stream = streamOf(const {
        'title': 'T',
        'url': 'https://cdn.invalid/a.mkv',
        'quality': '1080p',
        'size': '2 GB',
        'language': 'en',
        'seeders': 12,
      })!;
      expect(stream.label, '1080p · 2 GB · en · 12 seeds');
      expect(stream.toStreamResult().source, stream.label);
      expect(stream.toStreamResult().subtitles, isNull);
    });

    test('it starts with the scraper\'s own quality, else with the height the '
        'link is known to have', () {
      String label(Map<String, Object?> json) =>
          streamOf({'url': 'https://cdn.invalid/v', ...json})!.label;
      expect(label({'title': 'Film FHD', 'size': '2 GB'}), '1080p · 2 GB');
      expect(
        label({'url': 'https://cdn.invalid/2160p.mkv', 'language': 'en'}),
        '2160p · en',
      );
      expect(label({'title': 'Film 720p', 'seeders': 3}), '720p · 3 seeds');
      expect(label({'quality': 'WEB-DL', 'title': 'Film 1080p'}), 'WEB-DL');
      expect(label({'title': 'Film', 'size': '2 GB'}), '2 GB');
    });

    test('with no quality, size, language or seeds it is its title, behind the '
        'height unless the title says one itself', () {
      String label(
        String? title, {
        String? name,
        String file = 'film.1080p.mkv',
        String scraper = 'UHD Flicks',
      }) => streamOf({
        'url': 'https://cdn.invalid/$file',
        'title': ?title,
        'name': ?name,
      }, scraperName: scraper)!.label;

      expect(label('Film', file: 'v'), 'Film');
      // Only its address says how high it is: two servers stay two.
      expect(label('Server 2 Hindi'), '1080p · Server 2 Hindi');
      expect(label('Server 3 Tamil'), '1080p · Server 3 Tamil');
      // The player plans its buffer by these words.
      const remux = 'Film 2024 BluRay REMUX 38 GB';
      expect(label(remux), '1080p · $remux');
      // No longer than another part of a label: the player's readers of it
      // take the square of a run of digits.
      const most = kNuvioMaxStreamFieldLength;
      expect(label('9' * most), '1080p · ${'9' * most}');
      expect(label('9' * 4096), '1080p · ${'9' * most}');
      // Or only its name does.
      expect(label('Film', name: 'Server 720p'), '720p · Film');
      // "HD" says too little to be a height.
      expect(label('Server 2 HD'), '1080p · Server 2 HD');

      expect(label('Film 1080p'), 'Film 1080p');
      expect(label('Server 2 FHD'), 'Server 2 FHD');
      // Also when it isn't the height that counts.
      expect(label('Server 2 FHD', file: '720p.mkv'), 'Server 2 FHD');
      expect(label('Film 4K', name: 'Server 1080p'), 'Film 4K');

      // Its scraper's name is no height of the title's.
      expect(label('UHD Flicks · Film'), '1080p · Film');
      expect(label('UHD Flicks · Film 1080p'), 'Film 1080p');
      // And a title that says no more than that name is none, also for a name
      // too long to be looked for in a text.
      final long = 'Kestrel ' * 10;
      for (final (scraper, title) in [
        ('UHD Flicks', null),
        ('UHD Flicks', 'UHD Flicks'),
        ('Kestrel Movies', 'kestrel movies'),
        ('Kestrel Movies', '[KestrelMovies]'),
        (long, long.toUpperCase()),
      ]) {
        expect(label(title, scraper: scraper), '1080p', reason: title);
        expect(label(title, scraper: scraper, file: 'v'), 'Auto');
      }
      // Such a name is read for a height, which then stands there without it.
      expect(label('$long 4K', scraper: '$long 4K'), '2160p');
    });
  });

  group('tolerance', () {
    test('a non-string infoHash drops only that field', () {
      // v2's strict cast threw a TypeError here, and the whole run failed.
      final withUrl = streamOf(const {
        'title': 'T',
        'url': 'https://cdn.invalid/a.mkv',
        'infoHash': 123,
      });
      expect(withUrl, isNotNull);
      expect(withUrl!.infoHash, isNull);
      expect(withUrl.isTorrent, isFalse);

      // With nothing else to play, the entry has nothing: it is dropped.
      expect(streamOf(const {'title': 'T', 'infoHash': 123}), isNull);
    });

    test('a non-string subtitle name drops only that field', () {
      // v2's strict cast threw a TypeError here, and the whole run failed.
      final stream = streamOf(const {
        'title': 'T',
        'url': 'https://cdn.invalid/a.mkv',
        'subtitles': [
          {'url': 'https://x.invalid/a.srt', 'name': 5, 'lang': 'eng'},
          {'url': 'https://x.invalid/b.srt', 'name': 'Second'},
          {'name': 'no address'},
          'not a map',
        ],
      })!;
      expect(stream.subtitles, hasLength(2));
      expect(stream.subtitles[0].url, 'https://x.invalid/a.srt');
      expect(stream.subtitles[0].label, 'eng');
      expect(stream.subtitles[0].lang, 'eng');
      expect(stream.subtitles[1].label, 'Second');
      expect(stream.subtitles[1].lang, 'und');
    });

    test('a field of the wrong type is absent, a number is its text', () {
      final stream = streamOf(const {
        'title': 1999,
        'name': ['x'],
        'url': 'https://cdn.invalid/a.mkv',
        'quality': {'p': 1080},
        'size': {'gb': 1},
        'sizeBytes': 'lots',
        'filesize': 1048576,
        'language': 7,
        'provider': <String>[],
        'type': 5,
        'seeders': true,
        'headers': {
          'Referer': 'https://origin.invalid/',
          'X-Bad': ['x'],
        },
        'behaviorHints': 'none',
        'subtitles': 'none',
      })!;
      expect(stream.title, '1999');
      expect(stream.name, isNull);
      expect(stream.quality, isNull);
      expect(stream.size, '1.0 MB');
      expect(stream.language, '7');
      expect(stream.provider, isNull);
      expect(stream.type, '5');
      expect(stream.seeders, isNull);
      expect(stream.headers, {'Referer': 'https://origin.invalid/'});
      expect(stream.subtitles, isEmpty);
    });

    test('an address must be text: a number is no address', () {
      expect(streamOf(const {'url': 12345}), isNull);
      final fromLink = streamOf(const {
        'url': 12345,
        'link': 'https://cdn.invalid/a.mkv',
      });
      expect(fromLink!.url, 'https://cdn.invalid/a.mkv');
      final fromHints = streamOf(const {
        'behaviorHints': {'directUrl': 7, 'url': 'https://cdn.invalid/b.mkv'},
      });
      expect(fromHints!.url, 'https://cdn.invalid/b.mkv');
    });

    test('a size past every unit, or no number at all, is no size', () {
      expect(
        streamOf(const {
          'url': 'https://cdn.invalid/a.mkv',
          'sizeBytes': 'NaN',
        })!.size,
        isNull,
      );
      expect(
        streamOf(const {
          'url': 'https://cdn.invalid/a.mkv',
          'sizeBytes': '1e400',
        })!.size,
        isNull,
      );
      expect(
        streamOf(const {'url': 'https://cdn.invalid/a.mkv', 'bytes': 0})!.size,
        isNull,
      );
    });
  });

  // The review's eight rules of v2's `fromJson` that no case pinned (I2):
  // each case gives two sources that disagree.
  group('which source wins', () {
    test("the embedded stream's fields win over the entry's", () {
      final stream = streamOf(const {
        'title': 'Outer',
        'quality': '720p',
        'seeders': 1,
        'language': 'fr',
        'headers': {'Referer': 'https://outer.invalid/'},
        'subtitles': [
          {'url': 'https://x.invalid/outer.srt'},
        ],
        'stream': {
          'url': 'https://cdn.invalid/inner.mkv',
          'title': 'Inner',
          'quality': '1080p',
          'seeders': 2,
          'language': 'en',
          'headers': {'Referer': 'https://inner.invalid/'},
          'subtitles': [
            {'url': 'https://x.invalid/inner.srt'},
          ],
        },
      })!;
      expect(stream.url, 'https://cdn.invalid/inner.mkv');
      expect(stream.title, 'Inner');
      expect(stream.quality, '1080p');
      expect(stream.seeders, 2);
      expect(stream.language, 'en');
      expect(stream.headers, {'Referer': 'https://inner.invalid/'});
      expect(stream.subtitles.single.url, 'https://x.invalid/inner.srt');
    });

    test("the embedded stream's behaviorHints win over the entry's", () {
      Map<String, Object?> hints(String host) => {
        'proxyHeaders': {
          'request': {'Referer': 'https://$host/'},
        },
      };
      final both = streamOf({
        'behaviorHints': hints('outer.invalid'),
        'stream': {
          'url': 'https://cdn.invalid/inner.mkv',
          'behaviorHints': hints('inner.invalid'),
        },
      })!;
      expect(both.headers, {'Referer': 'https://inner.invalid/'});

      // The entry's are read when the embedded stream has none.
      final outerOnly = streamOf({
        'behaviorHints': hints('outer.invalid'),
        'stream': {'url': 'https://cdn.invalid/inner.mkv'},
      })!;
      expect(outerOnly.headers, {'Referer': 'https://outer.invalid/'});
    });

    test('behaviorHints.directUrl wins over behaviorHints.url', () {
      final stream = streamOf(const {
        'behaviorHints': {
          'directUrl': 'https://cdn.invalid/direct.mkv',
          'url': 'https://cdn.invalid/hinted.mkv',
        },
      })!;
      expect(stream.url, 'https://cdn.invalid/direct.mkv');

      // An address of the entry's own wins over both.
      final own = streamOf(const {
        'file': 'https://cdn.invalid/file.mkv',
        'behaviorHints': {'directUrl': 'https://cdn.invalid/direct.mkv'},
      })!;
      expect(own.url, 'https://cdn.invalid/file.mkv');
    });

    test('the headers come from the first of the chain that has any', () {
      // `headers`, then `behaviorHints.proxyHeaders.request`, then
      // `behaviorHints.headers`, then `requestHeaders`.
      Map<String, String>? headersOf(Map<String, Object?> fields) =>
          streamOf({'url': 'https://cdn.invalid/a.mkv', ...fields})!.headers;
      const own = {'Referer': 'https://own.invalid/'};
      const proxy = {'Referer': 'https://proxy.invalid/'};
      const hinted = {'Referer': 'https://hinted.invalid/'};
      const request = {'Referer': 'https://request.invalid/'};

      expect(
        headersOf({
          'headers': own,
          'behaviorHints': {
            'proxyHeaders': {'request': proxy},
            'headers': hinted,
          },
          'requestHeaders': request,
        }),
        own,
      );
      expect(
        headersOf({
          'behaviorHints': {
            'proxyHeaders': {'request': proxy},
            'headers': hinted,
          },
          'requestHeaders': request,
        }),
        proxy,
      );
      expect(
        headersOf({
          'behaviorHints': {'headers': hinted},
          'requestHeaders': request,
        }),
        hinted,
      );
      expect(headersOf({'requestHeaders': request}), request);
    });

    test("a subtitle's language wins over its lang", () {
      final stream = streamOf(const {
        'url': 'https://cdn.invalid/a.mkv',
        'subtitles': [
          {'url': 'https://x.invalid/a.srt', 'language': 'eng', 'lang': 'en'},
          {'url': 'https://x.invalid/b.srt', 'lang': 'en'},
        ],
      })!;
      expect(stream.subtitles[0].lang, 'eng');
      expect(stream.subtitles[0].label, 'eng');
      expect(stream.subtitles[1].lang, 'en');
    });

    test('a quality the entry gives wins over the guess', () {
      final stream = streamOf(const {
        'title': 'Movie 2160p',
        'url': 'https://cdn.invalid/a.mkv',
        'quality': '720p',
      })!;
      expect((stream.quality, stream.facts.height), ('720p', 720));

      // A quality that cleans to nothing is none: the guess fills in.
      final blank = streamOf(const {
        'title': 'Movie 2160p',
        'url': 'https://cdn.invalid/a.mkv',
        'quality': '\u200b ',
      })!;
      expect((blank.quality, blank.facts.height), (null, 2160));
    });

    test("the size's text wins over byte counts, in v2's order", () {
      String? sizeOf(Map<String, Object?> fields) =>
          streamOf({'url': 'https://cdn.invalid/a.mkv', ...fields})!.size;

      expect(
        sizeOf({
          'size': '1.5 GB',
          'sizeBytes': 1024,
          'filesize': 2048,
          'bytes': 4096,
        }),
        '1.5 GB',
      );
      expect(
        sizeOf({'sizeBytes': 1024, 'filesize': 2048, 'bytes': 4096}),
        '1.0 KB',
      );
      expect(sizeOf({'filesize': 2048, 'bytes': 4096}), '2.0 KB');
      expect(sizeOf({'bytes': 4096}), '4.0 KB');
    });

    test(
      'the address is the first of url, link, stream, file and externalUrl',
      () {
        const keys = ['url', 'link', 'stream', 'file', 'externalUrl'];
        for (var i = 0; i < keys.length; i++) {
          final entry = <String, Object?>{
            for (final key in keys.skip(i)) key: 'https://cdn.invalid/$key.mkv',
          };
          expect(
            streamOf(entry)!.url,
            'https://cdn.invalid/${keys[i]}.mkv',
            reason: keys[i],
          );
        }
      },
    );
  });

  group('booleans v2 read as text (Ruling 2E-19)', () {
    test('a boolean where v2 read text is its text, as v2 had it', () {
      final stream = streamOf(const {
        'url': 'https://cdn.invalid/a.mkv',
        'title': true,
        'name': false,
        'quality': true,
        'size': false,
        'language': true,
        'provider': false,
        'type': true,
        'headers': {'X-On': true, 'X-Off': false},
        'subtitles': [
          {'url': 'https://x.invalid/a.srt', 'language': false},
          {'url': 'https://x.invalid/b.srt', 'lang': true},
        ],
      })!;
      expect(stream.title, 'true');
      expect(stream.name, 'false');
      expect(stream.quality, 'true');
      expect(stream.size, 'false');
      expect(stream.language, 'true');
      expect(stream.provider, 'false');
      expect(stream.type, 'true');
      expect(stream.headers, {'X-On': 'true', 'X-Off': 'false'});
      expect(stream.subtitles[0].lang, 'false');
      expect(stream.subtitles[0].label, 'false');
      expect(stream.subtitles[1].lang, 'true');
    });

    test('what v2 read only as text, or as a number, stays so', () {
      // v2 cast `infoHash`, the addresses and a subtitle's `name`, and read
      // `seeders` and `fileIdx` as numbers: a boolean there is absent.
      final stream = streamOf(const {
        'url': 'https://cdn.invalid/a.mkv',
        'infoHash': true,
        'seeders': true,
        'subtitles': [
          {'url': 'https://x.invalid/a.srt', 'name': true, 'lang': 'en'},
          {'url': true},
        ],
      })!;
      expect(stream.infoHash, isNull);
      expect(stream.seeders, isNull);
      expect(stream.subtitles.single.label, 'en');
      expect(streamOf(const {'url': true, 'link': false}), isNull);
      expect(
        streamOf(const {'infoHash': 'abc', 'fileIdx': true})!.url,
        'magnet:?xt=urn:btih:abc',
      );
    });
  });

  group('caps (Ruling 2E-18)', () {
    test("a stream's name, title and provider are cut at 4,096", () {
      final long = 'a' * 5000;
      final stream = streamOf({
        'url': 'https://cdn.invalid/a.mkv',
        'title': long,
        'name': long,
        'provider': long,
      })!;
      expect(kNuvioMaxStreamTextLength, 4096);
      expect(stream.title, 'a' * 4096);
      expect(stream.name, 'a' * 4096);
      expect(stream.provider, 'a' * 4096);
    });

    test('its quality, language, size and type are cut at 256', () {
      final long = 'q' * 1000;
      final stream = streamOf({
        'url': 'https://cdn.invalid/a.mkv',
        'quality': long,
        'language': long,
        'size': long,
        'type': long,
      })!;
      expect(kNuvioMaxStreamFieldLength, 256);
      expect([
        stream.quality,
        stream.language,
        stream.size,
        stream.type,
      ], everyElement('q' * 256));
    });

    test("a subtitle's label and language are cut at 256, addresses never", () {
      final subtitle = 'https://x.invalid/${'s' * 1000}.srt';
      final address = 'https://cdn.invalid/${'a' * 10000}.mkv';
      final stream = streamOf({
        'url': address,
        'subtitles': [
          {'url': subtitle, 'name': 'n' * 1000, 'language': 'l' * 1000},
          {'url': subtitle, 'lang': 'g' * 1000},
        ],
      })!;
      expect(kNuvioMaxSubtitleFieldLength, 256);
      expect(stream.url, address);
      expect(stream.subtitles[0].url, subtitle);
      expect(stream.subtitles[0].label, 'n' * 256);
      expect(stream.subtitles[0].lang, 'l' * 256);
      expect(stream.subtitles[1].lang, 'g' * 256);
      expect(stream.subtitles[1].label, 'g' * 256);
    });

    test('a cut never splits a surrogate pair', () {
      final stream = streamOf({
        'url': 'https://cdn.invalid/a.mkv',
        // Each pair straddles its field's cap.
        'title': '${'a' * 4095}$emoji tail',
        'quality': '${'q' * 255}$emoji',
        'subtitles': [
          {'url': 'https://x.invalid/a.srt', 'name': '${'n' * 255}$emoji'},
        ],
      })!;
      expect(stream.title, 'a' * 4095);
      expect(stream.quality, 'q' * 255);
      expect(stream.subtitles.single.label, 'n' * 255);

      // A pair that fits is kept whole.
      final fits = streamOf({
        'url': 'https://cdn.invalid/a.mkv',
        'title': '${'a' * 4094}$emoji tail',
      })!;
      expect(fits.title, '${'a' * 4094}$emoji');
    });

    test('an answer keeps 500 subtitles, across its streams in order', () {
      List<Map<String, Object?>> subtitles(String tag, int count) => [
        for (var i = 0; i < count; i++) {'url': 'https://x.invalid/$tag$i.srt'},
      ];
      final streams = streamsOf({
        'streams': [
          {
            'url': 'https://cdn.invalid/a.mkv',
            // One with no address uses none of the budget.
            'subtitles': [
              {'lang': 'en'},
              ...subtitles('a', 200),
            ],
          },
          {
            'url': 'https://cdn.invalid/b.mkv',
            'subtitles': subtitles('b', 200),
          },
          {
            'url': 'https://cdn.invalid/c.mkv',
            'subtitles': subtitles('c', 200),
          },
          {'url': 'https://cdn.invalid/d.mkv', 'subtitles': subtitles('d', 10)},
        ],
      });
      expect(kNuvioMaxSubtitles, 500);
      expect([for (final s in streams) s.subtitles.length], [200, 200, 100, 0]);
      expect(streams[2].subtitles.last.url, 'https://x.invalid/c99.srt');

      // An entry read alone keeps the whole budget at most.
      final alone = NuvioStream.fromJson({
        'url': 'https://cdn.invalid/e.mkv',
        'subtitles': subtitles('e', 600),
      })!;
      expect(alone.subtitles, hasLength(500));
    });
  });

  // Ruling 2E-18 (2G's C1): every pattern or read over scraper text, fed
  // 100,000 characters of its worst input, in under 200 ms. A run's own
  // fields are cut at parse before any pattern reads them. A scraper's name
  // comes from its manifest and is not cut, so in a bare stream's label the
  // zero-width strip reads all 100,000 characters.
  group('every pattern over scraper text stays fast on 100,000 characters '
      'of its worst input', () {
    final plain = NuvioStream.fromJson(const {
      'url': 'https://cdn.invalid/a.mkv',
    })!;

    test('the zero-width strip: a scraper name that is all padding', () {
      final scraper = scraperNamed('\u200b' * 100000);
      fast(() => expect(plain.foundBy(scraper).scraperName, ''));
    });

    test('the zero-width strip: every text field of an entry all padding', () {
      final padding = '\u200b' * 100000;
      final entry = <String, Object?>{
        'url': 'https://cdn.invalid/a.mkv',
        for (final key in const [
          'title',
          'name',
          'quality',
          'size',
          'language',
          'provider',
          'type',
        ])
          key: padding,
      };
      fast(() => expect(NuvioStream.fromJson(entry)!.title, ''));
    });

    test('the quality guess: near misses of every height', () {
      // Every height a digit short, since a bare "1080" is one now; "uh" with
      // no "d"; "4" and "2" with no "k"; and digits before a run of spaces
      // with no "p" after it.
      final misses = '216 144 108 72 57 48 36 24 uh 4 2 999   x ' * 2400;
      expect(misses.length, greaterThanOrEqualTo(100000));
      fast(
        () => expect(
          NuvioStream.fromJson({
            'url': 'https://cdn.invalid/a.mkv',
            'title': misses,
            'name': misses,
          })!.facts.height,
          isNull,
        ),
      );
    });

    test('the size read: 100,000 digits', () {
      final digits = '9' * 100000;
      fast(() {
        expect(
          NuvioStream.fromJson({
            'url': 'https://cdn.invalid/a.mkv',
            'sizeBytes': digits,
          })!.size,
          isNull,
        );
        expect(
          NuvioStream.fromJson({
            'url': 'https://cdn.invalid/a.mkv',
            'filesize': '0.${'0' * 100000}1',
          })!.size,
          isNull,
        );
        expect(
          NuvioStream.fromJson({
            'url': 'https://cdn.invalid/a.mkv',
            'size': digits,
          })!.size,
          hasLength(kNuvioMaxStreamFieldLength),
        );
      });
    });

    test('the seeders read: 100,000 digits', () {
      final digits = '9' * 100000;
      fast(() {
        expect(
          NuvioStream.fromJson({
            'url': 'https://cdn.invalid/a.mkv',
            'seeders': digits,
          })!.seeders,
          isNull,
        );
        expect(
          NuvioStream.fromJson({'infoHash': 'abc', 'fileIdx': digits})!.url,
          'magnet:?xt=urn:btih:abc',
        );
      });
    });
  });

  group('parseNuvioRun', () {
    test('{streams} reads each entry, dropping those with nothing to play', () {
      final streams = streamsOf({
        'streams': [
          {'title': 'A', 'url': 'https://cdn.invalid/a.mkv'},
          {'title': 'no link'},
          {'title': 'B', 'infoHash': 'abc'},
        ],
      });
      expect([for (final s in streams) s.title], ['A', 'B']);
      expect(streams.every((s) => s.scraper == null), isTrue);
    });

    test('600 streams keep 500', () {
      expect(kNuvioMaxStreams, 500);
      final streams = streamsOf({
        'streams': [
          for (var i = 0; i < 600; i++)
            {'title': '$i', 'url': 'https://cdn.invalid/$i.mkv'},
        ],
      });
      expect(streams, hasLength(500));
      expect(streams.first.title, '0');
      expect(streams.last.title, '499');
    });

    test('the cap counts the streams kept, not the entries read', () {
      final streams = streamsOf({
        'streams': [
          for (var i = 0; i < 100; i++) {'title': 'junk $i'},
          for (var i = 0; i < 600; i++)
            {'title': '$i', 'url': 'https://cdn.invalid/$i.mkv'},
        ],
      });
      expect(streams, hasLength(500));
      expect(streams.first.title, '0');
    });

    test('an entry that fails is skipped alone', () {
      final streams = streamsOf({
        'streams': [
          {'title': 'A', 'url': 'https://cdn.invalid/a.mkv'},
          {'title': 'bad hash', 'infoHash': 5},
          'not a map',
          null,
          42,
          <Object?>['a list'],
          {1: 'a key that is no text', 'url': 'https://cdn.invalid/k.mkv'},
          {
            'title': 'bad subtitle',
            'url': 'https://cdn.invalid/s.mkv',
            'subtitles': [
              {'url': 'https://x.invalid/a.srt', 'name': 5},
            ],
          },
          {'title': 'B', 'url': 'https://cdn.invalid/b.mkv'},
        ],
      });
      expect(
        [for (final s in streams) s.title ?? s.url],
        ['A', 'https://cdn.invalid/k.mkv', 'bad subtitle', 'B'],
      );
    });

    test("{error} is the scraper's error, before anything else", () {
      final answer = parseNuvioRun({
        'error': 'getStreams not found',
        'streams': [
          {'url': 'https://cdn.invalid/a.mkv'},
        ],
      });
      expect(answer, isA<NuvioErrorAnswer>());
      expect((answer! as NuvioErrorAnswer).message, 'getStreams not found');

      // A number is its text; an empty error is still one.
      expect(
        (parseNuvioRun(const {'error': 404})! as NuvioErrorAnswer).message,
        '404',
      );
      expect(
        (parseNuvioRun(const {'error': ''})! as NuvioErrorAnswer).message,
        '',
      );
    });

    test('any error that is not null fails the run, whatever its type', () {
      // v2 failed the run on any error that was not null (its `toString()`).
      String messageOf(Object? error) =>
          (parseNuvioRun({'error': error})! as NuvioErrorAnswer).message;
      expect(messageOf(true), 'true');
      expect(messageOf(false), 'false');
      expect(messageOf(const {'code': 403}), '{"code":403}');
      expect(messageOf(const <Object?>[]), '[]');
      expect(messageOf(const ['a', 1]), '["a",1]');
      expect(messageOf(1.5), '1.5');

      // One that is an object wins over the streams beside it, as text does.
      expect(
        parseNuvioRun(const {
          'error': {'message': 'x'},
          'streams': [
            {'url': 'https://cdn.invalid/a.mkv'},
          ],
        }),
        isA<NuvioErrorAnswer>(),
      );
      // Only null is no error.
      expect(
        streamsOf(const {
          'error': null,
          'streams': [
            {'url': 'https://cdn.invalid/a.mkv'},
          ],
        }),
        hasLength(1),
      );
    });

    test('an error that is no text is rendered in at most 500 characters', () {
      String messageOf(Object? error) =>
          (parseNuvioRun({'error': error})! as NuvioErrorAnswer).message;
      expect(kNuvioMaxErrorRenderLength, 500);

      final long = messageOf({'detail': 'd' * 2000});
      expect(long, hasLength(500));
      expect(long, startsWith('{"detail":"ddd'));

      // The cut splits no surrogate pair: here one straddles it.
      final paired = messageOf({'ee': emoji * 300});
      expect(paired, hasLength(499));
      expect(paired, endsWith(emoji));

      // A value with no JSON is named by its type.
      expect(messageOf(_Opaque()), '_Opaque');

      // Text is the scraper's own words, kept as they are.
      final words = 'w' * 2000;
      expect(messageOf(words), words);
    });

    test('an error answer never shows its message in toString', () {
      const answer = NuvioErrorAnswer('key=s3cr3t');
      expect('$answer', isNot(contains('s3cr3t')));
    });

    test('{layout} is the settings form', () {
      final answer = parseNuvioRun({
        'layout': [
          {'type': 'header', 'label': 'Account'},
          {'type': 'toggle', 'key': 'dubbed', 'defaultValue': true},
          {'type': 'nonsense'},
        ],
      });
      expect(answer, isA<NuvioLayoutAnswer>());
      final layout = (answer! as NuvioLayoutAnswer).layout;
      expect([for (final f in layout) f.type], ['header', 'toggle']);
      expect(NuvioSettingsField.defaults(layout), {'dubbed': true});
    });

    test('a layout that is no list is an empty form, as v2 read it', () {
      for (final layout in const <Object?>[
        null,
        'nope',
        7,
        {'a': 1},
      ]) {
        final answer = parseNuvioRun({'layout': layout});
        expect(answer, isA<NuvioLayoutAnswer>(), reason: '$layout');
        expect((answer! as NuvioLayoutAnswer).layout, isEmpty);
      }
    });

    test('anything else is no streams, as v2 read a non-list', () {
      for (final value in const <Object?>[
        null,
        'text',
        '{"streams": []}',
        42,
        true,
        <Object?>[],
        <String, Object?>{},
        {'streams': 'not a list'},
        {'streams': null},
        {'other': 1},
      ]) {
        expect(streamsOf(value), isEmpty, reason: '$value');
      }
    });

    test('nothing throws out of the parse', () {
      final values = <Object?>[
        {1: 2, 3: 4},
        {
          'streams': [
            for (final odd in <Object?>[
              <Object?, Object?>{null: null},
              {'url': <Object?, Object?>{}},
              {'stream': <Object?>[]},
              {'url': '   ', 'link': '\t'},
              {
                'url': 'https://cdn.invalid/a.mkv',
                'headers': {null: 'x', 'k': null},
                'behaviorHints': {
                  'proxyHeaders': {'request': 'x'},
                  'headers': <Object?>[],
                },
                'subtitles': [
                  {'url': 5},
                  {'url': ''},
                ],
              },
            ])
              odd,
          ],
        },
        {
          'layout': [
            <Object?, Object?>{},
            {'type': 5},
            {'options': 1},
          ],
        },
      ];
      for (final value in values) {
        expect(() => parseNuvioRun(value), returnsNormally);
      }
      expect(streamsOf(values[1]), hasLength(1));
    });

    test('the answer crosses back from a worker isolate', () async {
      final answer = await Isolate.run(
        () => parseNuvioRun({
          'streams': [
            {
              'title': 'A',
              'url': 'https://cdn.invalid/a.mkv',
              'headers': {'Referer': 'https://origin.invalid/'},
              'subtitles': [
                {'url': 'https://x.invalid/a.srt', 'lang': 'en'},
              ],
            },
          ],
        }),
      );
      final streams = (answer! as NuvioStreamsAnswer).streams;
      expect(streams.single.url, 'https://cdn.invalid/a.mkv');
      expect(streams.single.subtitles.single.lang, 'en');

      final layout = await Isolate.run(
        () => parseNuvioRun({
          'layout': [
            {
              'type': 'select',
              'key': 'q',
              'options': ['a'],
            },
          ],
        }),
      );
      expect((layout! as NuvioLayoutAnswer).layout.single.options.single, (
        label: 'a',
        value: 'a',
      ));
    });
  });

  group("caps no cut may meet (the final review's M2): dropped whole, each "
      'alone', () {
    /// The streams a run answering [entries] keeps, by name.
    List<String?> namesOf(List<Object?> entries) => [
      for (final stream
          in (parseNuvioRun({'streams': entries})! as NuvioStreamsAnswer)
              .streams)
        stream.name,
    ];

    test('the limits', () {
      expect(kNuvioMaxStreamUrlLength, 64 * 1024);
      expect(kNuvioMaxStreamHeaders, 64);
      expect(kNuvioMaxStreamHeaderLength, 8 * 1024);
      expect(kNuvioMaxSubtitleUrlLength, 64 * 1024);
    });

    test('a stream whose address passes 64 KiB is dropped, the others '
        'kept; 64 KiB exactly is kept whole', () {
      const prefix = 'https://cdn.invalid/';
      final atCap = prefix + 'a' * (kNuvioMaxStreamUrlLength - prefix.length);
      expect(atCap.length, kNuvioMaxStreamUrlLength);
      final names = namesOf([
        {'url': 'https://cdn.invalid/short', 'name': 'short'},
        {'url': '${atCap}b', 'name': 'over'},
        {'url': atCap, 'name': 'at cap'},
        {'link': '${atCap}b', 'name': 'over by link'},
        {
          'url': {'url': '${atCap}b'},
          'name': 'over embedded',
        },
        {
          'behaviorHints': {'directUrl': '${atCap}b'},
          'name': 'over by hint',
        },
        {'infoHash': 'f' * kNuvioMaxStreamUrlLength, 'name': 'over magnet'},
        {'infoHash': 'f' * 40, 'name': 'magnet'},
      ]);
      expect(names, ['short', 'at cap', 'magnet']);
      final kept = NuvioStream.fromJson({'url': atCap})!;
      expect(kept.url, atCap, reason: 'never cut');
    });

    test('a stream with more than 64 headers, or a header name or value '
        'over 8 KiB, is dropped; at the caps it is kept', () {
      Map<String, String> headers(int count) => {
        for (var i = 0; i < count; i++) 'h$i': 'v',
      };
      final long = 'v' * kNuvioMaxStreamHeaderLength;
      final names = namesOf([
        {'url': 'https://a.invalid/1', 'name': '64', 'headers': headers(64)},
        {'url': 'https://a.invalid/2', 'name': '65', 'headers': headers(65)},
        {
          'url': 'https://a.invalid/3',
          'name': 'value at cap',
          'headers': {'Referer': long},
        },
        {
          'url': 'https://a.invalid/4',
          'name': 'value over',
          'headers': {'Referer': '${long}v'},
        },
        {
          'url': 'https://a.invalid/5',
          'name': 'name over',
          'headers': {'${long}h': 'v'},
        },
        {
          'url': 'https://a.invalid/6',
          'name': 'over by hint',
          'behaviorHints': {
            'proxyHeaders': {'request': headers(65)},
          },
        },
        {
          'url': 'https://a.invalid/7',
          'name': 'others are not text',
          'headers': {
            ...headers(64),
            'x': null,
            'y': {'a': 1},
            'z': [1],
          },
        },
      ]);
      expect(names, ['64', 'value at cap', 'others are not text']);
    });

    test('a subtitle whose address passes 64 KiB is dropped alone, and takes '
        "nothing of the answer's 500", () {
      const prefix = 'https://subs.invalid/';
      final over =
          prefix + 'a' * (kNuvioMaxSubtitleUrlLength - prefix.length + 1);
      final answer =
          parseNuvioRun({
                'streams': [
                  {
                    'url': 'https://cdn.invalid/a',
                    'name': 'a',
                    'subtitles': [
                      {'url': over, 'lang': 'en'},
                      for (var i = 0; i < kNuvioMaxSubtitles; i++)
                        {'url': 'https://subs.invalid/$i.vtt', 'lang': 'en'},
                    ],
                  },
                ],
              })!
              as NuvioStreamsAnswer;
      final stream = answer.streams.single;
      expect(stream.subtitles, hasLength(kNuvioMaxSubtitles));
      expect(stream.subtitles.first.url, 'https://subs.invalid/0.vtt');
      expect(
        stream.subtitles.every(
          (subtitle) => subtitle.url.length <= kNuvioMaxSubtitleUrlLength,
        ),
        isTrue,
      );
    });
  });
}
