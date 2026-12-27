// What a Nuvio link says of itself (phase 4, 4A-1a): read out of its scraper's
// texts once, when its stream is made, which the pool's worker does for the
// streams of a run.

import 'dart:math' show min;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show StreamQualityTier, debugSizesRead, detectStreamQualityTier;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/thread_time.dart';

const _gb = 1024 * 1024 * 1024;

/// A link as a run's parser reads it.
NuvioStream _parse([Map<String, Object?> json = const {}]) =>
    NuvioStream.fromJson({'url': 'https://cdn.invalid/v', ...json})!;

/// The one link in the answer of a scraper called [scraper], read as its run's
/// is: with that name.
NuvioStream _from(String scraper, Map<String, Object?> json) =>
    (parseNuvioRun({
              'streams': [
                {'url': 'https://cdn.invalid/v', ...json},
              ],
            }, scraper)!
            as NuvioStreamsAnswer)
        .streams
        .single;

NuvioScraper _scraper(String name) => NuvioScraper(
  repositoryUrl: 'https://repo.invalid/manifest.json',
  scraperId: 's',
  name: name,
  version: '1.0.0',
  filename: 's.js',
);

/// How long [one] and [other] take at best, in microseconds of their thread
/// ([threadTime]), timed in turn: what a busy machine adds isn't counted. Five
/// times, and for up to ten seconds while [one] seems to take [times] as long: a
/// slow one does each time.
(int, int) _best(
  void Function() one,
  void Function() other, {
  required int times,
}) {
  int time(void Function() read) => threadTime(read).inMicroseconds;

  final all = Stopwatch()..start();
  var (best, usual) = (time(one), time(other));
  for (
    var round = 1;
    round < 5 || best >= times * usual && all.elapsed.inSeconds < 10;
    round++
  ) {
    best = min(best, time(one));
    usual = min(usual, time(other));
  }
  return (best, usual);
}

void main() {
  test(
    'a run\'s parser reads each text of a link once, and nothing reads one '
    'after it: not its stamping, whoever found it, nor the player\'s link',
    () {
      const title = 'Film 1080p HDR 👤 3';
      for (final (json, texts) in [
        // Its quality, sent or not, and its title.
        ({'quality': '1080p', 'title': title}, 2),
        ({'title': title}, 2),
        // And its name, unless that is its title too.
        ({'name': 'Server 1', 'title': title}, 3),
        ({'name': title}, 2),
      ]) {
        LinkFacts.debugReads = debugSizesRead = 0;
        final stream = _from('4K TS Movies', {...json, 'size': '6.4 GB'});
        expect((LinkFacts.debugReads, debugSizesRead), (texts, 1));

        final found = stream.foundBy(_scraper('4K TS Movies'));
        expect(found.facts, same(stream.facts));
        expect((found.facts.height, found.facts.isCam), (1080, false));
        expect(found.ownText, endsWith(title));
        final link = found.toStreamResult();
        expect((link.quality, link.source), (1080, '1080p · 6.4 GB'));
        expect((LinkFacts.debugReads, debugSizesRead), (texts, 1));
      }
    },
  );

  group('a scraper\'s name in its links\' own texts', () {
    // What each says in a link of a scraper with another name: its height, that
    // it is a camera copy, and that it is HDR.
    const names = {
      'UHD Flicks': (2160, false, false),
      '4K Hub': (2160, false, false),
      'TS Movies': (720, true, false),
      'HDR.Cinema': (720, false, true),
    };
    (int?, bool, bool) says(NuvioStream link) =>
        (link.facts.height, link.facts.isCam, link.facts.isHdr);

    for (final MapEntry(key: name, value: words) in names.entries) {
      test('says nothing of them, wherever it stands, and stays there: '
          '"$name"', () {
        for (final text in [
          '$name · Film 720p',
          'Film | $name | 720p',
          'Film 720p [$name]',
          '$name 720p $name $name',
        ]) {
          for (final json in [
            {'name': text},
            {'title': text},
            {'name': text, 'title': text},
            {'name': name, 'title': text},
            {'name': text, 'title': '$name Film'},
          ]) {
            final link = _from(name, json);
            expect(says(link), (720, false, false), reason: '$json');
            expect(
              (link.name, link.title),
              (json['name'], json['title'] ?? json['name']),
            );
            // Whoever reads the player's label finds the link's height there.
            expect(
              detectStreamQualityTier(link.label),
              StreamQualityTier.q720,
              reason: link.label,
            );

            final other = _from('Wren', json);
            expect(says(other), words, reason: '$json');
            expect(link.ownText, other.ownText);
          }
        }
        // And a link that says nothing else is known by nothing.
        expect(says(_from(name, {'title': '$name · Film'})), (
          null,
          false,
          false,
        ));
      });
    }

    int? height(String scraper, String title) =>
        _from(scraper, {'title': title}).facts.height;

    test('is found whole, in any case, with a space, a dot, a dash, an '
        'underscore or nothing between its words, or as it is written '
        'itself', () {
      for (final written in [
        'uhd flicks',
        'UHDFlicks',
        'UHD.Flicks',
        'Uhd-FLICKS',
        'UHD - Flicks',
        'UHD   Flicks',
        // A space that breaks no line, and the longer dashes.
        'UHD\u00a0Flicks',
        'UHD\u2013Flicks',
        'UHD \u2014 Flicks',
      ]) {
        expect(height('UHD Flicks', '$written 1080p'), 1080, reason: written);
        expect(height(written, 'UHD Flicks 1080p'), 1080, reason: written);
      }
      expect(height('Cinema 720', 'Cinema_720 · Film'), isNull);
      expect(height('Full HD', 'Full_HD · Film'), isNull);
      expect(height('Full HD', 'FullHD · Film'), isNull);
      // A manifest may pad it, which is no part of it.
      const bracketed = '\u200bVidbay\u200b (4K)\ufeff';
      expect(height(bracketed, 'Vidbay (4K) · Film 1080p'), 1080);
      // Brackets that it doesn't have itself may hold the link's quality.
      expect(height(bracketed, 'Vidbay [4K] · Film 1080p'), 2160);
      expect(height('Vidbay 4K', 'Vidbay (4K) · Film 1080p'), 2160);

      for (final other in [
        'UHD Flickstar',
        'UHD FlicksPod',
        'UHD',
        'Flicks UHD',
        'UHD Film Flicks',
        'UHD, Flicks',
        'UHD\nFlicks',
      ]) {
        expect(height('UHD Flicks', '$other 1080p'), 2160, reason: other);
      }
      expect(height('Movies 4K', 'MyMovies 4K 1080p'), 2160);
      // One that starts inside what looked like it.
      expect(height('Go Go 4K', 'Go Go Go 4K 1080p'), 1080);
      expect(height('Go Go 4K', 'Go Go Stop Go 4K 1080p'), 2160);
      // Two of them share no word.
      expect(height('4K 4K', '4K 4K 4K 1080p'), 2160);
    });

    test('is none without a letter or a digit, with more than 64 of them, or '
        'when nobody gave it', () {
      for (final name in ['', '  ', '-', ' · ', '\u200b']) {
        expect(height(name, 'UHD - Flicks · Film 1080p'), 2160, reason: name);
      }
      final most = 'UHD ${'x' * 61}';
      expect(height(most, '$most 1080p'), 1080);
      expect(height('$most x', '$most x 1080p'), 2160);
      expect(_parse({'title': 'UHD Flicks 1080p'}).facts.height, 2160);
    });

    test('is about the link in its quality, which is read as it is', () {
      expect(_from('4K Hub', {'quality': '4K Hub 720p'}).facts.height, 2160);
      expect(_from('TS Movies', {'quality': 'TS'}).facts.isCam, isTrue);
      // Its row says it is a camera copy, for its scraper's name doesn't.
      final cam = _from('CAM Movies', {
        'quality': 'CAM',
        'title': 'CAM Movies · Film',
      });
      expect((cam.facts.isCam, cam.qualityWords), (true, 'CAM'));
      expect(cam.ownText, 'CAM Movies · Film');
    });

    test('can be in its film\'s, which stays whole, and what stands beside it '
        'is read', () {
      final link = _from('Cinema', {'title': 'Cinema Paradiso 1080p 2 GB'});
      expect((link.facts.height, link.facts.bytes), (1080, 2 * _gb));
      expect(link.title, 'Cinema Paradiso 1080p 2 GB');
      expect(link.ownText, link.title);
      expect(
        _from('Cinema', {'title': 'Cinema Paradiso'}).label,
        'Cinema Paradiso',
      );
      // What stands on its two sides is not read as one.
      expect(
        _from('Cinema', {'title': 'Film seeders Cinema 12'}).facts.seeders,
        isNull,
      );
    });
  });

  test('its scraper\'s own fields come before its text, which says what they '
      'leave out', () {
    final facts = _parse({
      'name': '[RD+] Server 1',
      'title': 'Film 1080p HDCAM 👤 40 💾 1.5 GB',
    }).facts;
    expect(facts.height, 1080);
    expect(facts.bytes, (1.5 * _gb).round());
    expect(facts.seeders, 40);
    expect((facts.isCam, facts.isCached, facts.isHdr), (true, true, false));

    // A quality can say more than its height.
    final field = _parse({
      'quality': '[RD+] 720p HDR 2 GB',
      'title': 'Film 1080p 1 GB 👤 40',
      'seeders': 12,
    }).facts;
    expect((field.height, field.bytes, field.seeders), (720, 2 * _gb, 12));
    expect((field.isCam, field.isCached, field.isHdr), (false, true, true));
    expect(_parse({'quality': '2 GB', 'size': '3 GB'}).facts.bytes, 3 * _gb);

    // Of its two texts its name comes first.
    final named = _parse({
      'name': 'TS HDR 2 GB 👤 5',
      'title': '[RD+] Film 1 GB 👤 9',
    }).facts;
    expect((named.bytes, named.seeders), (2 * _gb, 5));
    expect((named.isCam, named.isCached, named.isHdr), (true, true, true));
  });

  test(
    'it plays at once, unless it is a torrent, by a magnet or by a hash',
    () {
      bool isDirect(Map<String, Object?> json) => _parse(json).facts.isDirect;
      expect(isDirect(const {}), isTrue);
      expect(isDirect({'infoHash': ''}), isTrue);
      expect(isDirect({'infoHash': 'aabb'}), isFalse);
      expect(isDirect({'url': 'magnet:?xt=urn:btih:aabb'}), isFalse);
    },
  );

  test('its height is the one its scraper names, else its text, else its '
      'address, else the word its scraper has for it', () {
    int? height(
      Object? quality, {
      String title = 'Film',
      String? name,
      String url = 'https://cdn.invalid/v',
    }) =>
        _parse({'quality': ?quality, 'title': title, 'name': ?name, 'url': url})
            .facts
            .height;

    expect(height('720p', title: 'Film 4K remaster'), 720);
    expect(height('Auto', title: 'Film 1080p'), 1080);
    expect(height('Auto', name: 'Server 720p'), 720);
    // Its name's comes before its title's, as on its row.
    for (final quality in ['Auto', null]) {
      expect(height(quality, title: 'Film 1080p', name: 'Server 720p'), 720);
    }
    expect(height(null, url: 'https://cdn.invalid/Film%201080p.mkv'), 1080);
    expect(
      height('Auto', title: 'Film 720p', url: 'https://a.invalid/1080p.mkv'),
      720,
    );
    expect(height(null, url: 'https://cdn.invalid/Film.2160p.mkv'), 2160);
    // A bare number in an address is as likely part of an id (v2's rule).
    expect(height(null, url: 'https://cdn.invalid/v?exp=360&id=1080'), isNull);
    // A number beats a word, wherever it stands.
    expect(height('HD', title: 'Film 1080p'), 1080);
    expect(height('HD', url: 'https://cdn.invalid/film.1080p.mkv'), 1080);
    expect(height('FHD'), 1080);
    expect(height('Full HD'), 1080);
    expect(height('Full.HD'), 1080);
    expect(height('HD'), 720);
    expect(height('SD'), 480);
    // Those words are read in that field alone: in a name they say little.
    expect(height(null, title: 'Film HD'), isNull);
    expect(height('HDR'), isNull);
    expect(height('Unknown'), isNull);
    expect(height(null), isNull);
    // "FHD" says as much as a number, so it is read there too, after them all
    // and after the scraper's own word.
    expect(height('Auto', title: 'Film FHD'), 1080);
    expect(height(null, title: 'Film Full HD'), 1080);
    expect(height(null, title: 'Film.2024.Full.HD.x264'), 1080);
    expect(height(null, name: 'Server full-hd'), 1080);
    expect(height(null, title: 'Film FHD 720p'), 720);
    expect(
      height(null, title: 'Film FHD', url: 'https://a.invalid/720p.mkv'),
      720,
    );
    expect(height('SD', title: 'Film FHD'), 480);
    expect(height(null, title: 'FHDMovies'), isNull);
    // A word for a quality stands at the start of the field.
    expect(height('HD ${'x' * 60}'), 720);
    expect(height('${'x' * 29} HD'), 720);
    expect(height('${'x' * 30} HD'), isNull);
  });

  test('of two heights its name\'s counts, whichever way each is written', () {
    int? height(String name, String title) =>
        _parse({'name': 'Server $name', 'title': 'Film $title'}).facts.height;
    const written = {
      '4K': 2160,
      'UHD': 2160,
      '2160p': 2160,
      '2160': 2160,
      '2K': 1440,
      '1440p': 1440,
      '1440': 1440,
      '1080p': 1080,
      '1080i': 1080,
      '1080': 1080,
      '720p': 720,
      '720': 720,
      '576p': 576,
      '540': 540,
      '480p': 480,
      '360': 360,
      '240p': 240,
    };
    for (final MapEntry(key: name, value: lines) in written.entries) {
      for (final title in written.keys) {
        expect(height(name, title), lines, reason: '$name, then $title');
      }
      // But "FHD" is read after every number, and the number is in the title.
      expect(height('FHD', name), lines, reason: 'FHD, then $name');
    }
    expect(height('FHD', '2024'), 1080);
  });

  test(
    'its own text is its name and its title on one line, and beside it stand '
    'the words of its quality that no badge says',
    () {
      (String, String) says(Map<String, Object?> json) {
        final stream = _parse(json);
        return (stream.qualityWords, stream.ownText);
      }

      expect(says(const {}), ('', ''));
      expect(says({'name': 'Server 1', 'title': 'Film\n WEB'}), (
        '',
        'Server 1 · Film · WEB',
      ));
      // One that says the other too stands alone.
      expect(says({'name': 'Film', 'title': 'Film 720p'}), ('', 'Film 720p'));
      expect(says({'name': 'Film 720p', 'title': 'Film'}), ('', 'Film 720p'));
      expect(says({'quality': 'CAM', 'title': 'Film'}), ('CAM', 'Film'));
      expect(says({'quality': '1080p CAM', 'title': 'Film'}), ('CAM', 'Film'));
      expect(says({'quality': 'WEB-DL', 'title': 'Film'}), ('WEB-DL', 'Film'));
      expect(says({'quality': '1080p WEB-DL', 'title': 'Film'}), ('', 'Film'));
      expect(says({'quality': 'Auto', 'title': 'Film'}), ('', 'Film'));
      // Its title says it already, or its name.
      expect(says({'quality': 'WEB', 'title': 'Film WEB'}), ('', 'Film WEB'));
      expect(says({'quality': 'WEB', 'name': 'Web 1', 'title': 'Film'}), (
        '',
        'Web 1 · Film',
      ));
      // The title holds the letters of the name, so it stands there alone, and
      // no word of it is the name's.
      expect(says({'quality': 'CAM', 'name': 'CAM', 'title': 'Camelot'}), (
        'CAM',
        'Camelot',
      ));
    },
  );

  test('text written to be slow is read as fast as ordinary text: 500 links of '
      'each', () {
    final ordinary = {
      'name': 'Server 1 ' * 227,
      'title': 'Film 2024 ' * 409,
      'quality': '720p',
    };
    final slow = {
      // A reader that starts again at every digit takes their square.
      'a quality of 256 digits': {'title': 'Film', 'quality': '9' * 256},
      // Each place in the title fits the name but for its last letter.
      'a name that is almost in its title': {
        'name': '${'a' * 2047}b',
        'title': 'a' * 4096,
        'quality': '720p',
      },
    };

    void read(Map<String, Object?> json) {
      for (var i = 0; i < 100; i++) {
        _parse(json);
      }
    }

    for (final MapEntry(key: what, value: json) in slow.entries) {
      final (best, usual) = _best(
        () => read(json),
        () => read(ordinary),
        times: 2,
      );
      expect(best, lessThan(2 * usual), reason: what);
    }
  });

  test('a scraper\'s name, however long, takes its links little more time '
      'than a short one', () {
    List<NuvioStream> run(String scraper, int links, String title) =>
        (parseNuvioRun({
                  'streams': [
                    for (var i = 0; i < links; i++)
                      {'url': 'https://cdn.invalid/$i', 'title': title},
                  ],
                }, scraper)!
                as NuvioStreamsAnswer)
            .streams;

    // What is left without the name is trimmed at its ends, and at each of
    // these spaces its last word could end.
    final gap = ' ' * 4000;
    final parted = 'UHD Flicks · a${gap}b';
    expect(run('UHD Flicks', 1, parted).single.playerTitle, 'a${gap}b');

    for (final (what, name, links, title) in [
      ('4,000 spaces between two words', 'UHD Flicks', 10, parted),
      // It is taken apart once for a run, whatever number of links that has.
      ('10,000 characters', 'UHD Flicks ' * 909, 500, 'Film 1080p'),
      // From each word on, the title says all of the name but its last letter.
      ('10,000 letters', '${'a' * 9999}b', 50, 'a ' * 2048),
      (
        '64 letters, the most that are looked for',
        '${'a' * 63}b',
        50,
        'a ' * 2048,
      ),
      // The player's reader of heights takes the square of a run of digits.
      (
        'one number, parted otherwise each time',
        '9' * 64,
        50,
        [for (var i = 1; i < 64; i++) '${'9' * i} ${'9' * (64 - i)}'].join(' '),
      ),
    ]) {
      final (slow, usual) = _best(
        () => run(name, links, title),
        () => run('W', links, title),
        times: 6,
      );
      expect(slow, lessThan(6 * usual), reason: what);
    }
  });
}
