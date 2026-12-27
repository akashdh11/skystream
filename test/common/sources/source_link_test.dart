// A link of the sources list behind its row (phase 4, 4A-1a): what it keeps
// of the stream it is made from, the row it gives, and the one order Stremio's
// and Nuvio's links stand in (R3).
//
// The order's cases are v2's (`plugin_sources_order_test.dart`, and the
// ranking tests of `packages/sky_extensions`), told of a mixed list.

import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        StreamQualityTier,
        StreamResult,
        debugSizesRead;
import 'package:sky_extensions/sky_extensions.dart'
    show
        HeightOrder,
        LinkFacts,
        NuvioScraper,
        NuvioStream,
        NuvioStreamsAnswer,
        StremioStream,
        StremioSubtitle,
        parseNuvioRun;
import 'package:skystream/common/sources/source_labels.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderOf;
import 'package:skystream/features/settings/settings.dart'
    show QualityPreference;
import 'package:skystream/l10n/generated/app_localizations.dart';

const _mb = 1024 * 1024;
const _gb = 1024 * _mb;

ExtensionId _addon(String host) =>
    ExtensionId(ExtensionSystem.stremio, 'https://$host.invalid/manifest.json');

StremioStream _stremio(
  String title, {
  String addon = 'Lumentrio',
  String? name,
  String? url = 'https://cdn.invalid/v',
  String? infoHash,
  int? fileIdx,
  String? externalUrl,
  String? filename,
}) => StremioStream(
  addon: _addon(addon.toLowerCase()),
  addonName: addon,
  name: name,
  title: title,
  url: infoHash == null && externalUrl == null ? url : null,
  infoHash: infoHash,
  fileIdx: fileIdx,
  externalUrl: externalUrl,
  filename: filename,
);

/// A link as a scraper called [scraper] answers it, read and stamped as the
/// runtime does.
NuvioStream _nuvio(String scraper, [Map<String, Object?> json = const {}]) {
  final answer = parseNuvioRun({
    'streams': [
      {'url': 'https://cdn.invalid/v', ...json},
    ],
  }, scraper);
  return (answer! as NuvioStreamsAnswer).streams.single.foundBy(
    NuvioScraper(
      repositoryUrl: 'https://repo.invalid/manifest.json',
      scraperId: scraper.toLowerCase(),
      name: scraper,
      version: '1.0.0',
      filename: 'a.js',
    ),
  );
}

/// Links numbered from 1, one for each of [streams].
List<SourceLink> _links(List<Object> streams) => [
  for (final (i, stream) in streams.indexed)
    switch (stream) {
      final StremioStream stream => SourceLink.stremio(i + 1, stream),
      final NuvioStream stream => SourceLink.nuvio(i + 1, stream),
      _ => throw ArgumentError.value(stream),
    },
];

List<int> _ids(List<SourceLink> links) => [for (final link in links) link.id];

final _labels = SourceLabels(lookupAppLocalizations(const Locale('en')));

/// The ids of [streams]' links, best first.
List<int> _ranked(List<Object> streams, {String? title, int? year}) =>
    _ids(rankLinks(_links(streams), title: title, year: year));

void main() {
  group('a link made from a Stremio stream', () {
    test('keeps its facts and its points, and reads no text for them', () {
      final stream = _stremio(
        'Film.2024.2160p.HDR 👤 210 💾 8.4 GB',
        name: '[RD+] Lumentrio 4K',
      );
      LinkFacts.debugReads = 0;
      final link = SourceLink.stremio(7, stream);
      expect(link.id, 7);
      expect(link.stremio, same(stream));
      expect(link.nuvio, isNull);
      expect(link.system, ExtensionSystem.stremio);
      expect(link.finder, stream.addon);
      expect(link.finderName, 'Lumentrio');
      expect(link.address, 'https://cdn.invalid/v');
      expect(link.facts, same(stream.facts));
      expect(link.score, stream.score);
      expect(LinkFacts.debugReads, 0);
    });

    test('gives a row: who found it, its own text, its facts', () {
      final link = SourceLink.stremio(
        7,
        _stremio(
          'Film.2024.2160p.HDR\n👤 210 💾 8.4 GB',
          name: 'MovieUrn\n[RD+] 4K',
          addon: 'Bridge',
        ),
      );
      expect(
        link.row(),
        SourceRow(
          id: 7,
          title: 'Bridge · MovieUrn',
          provider: 'Bridge',
          detail:
              'MovieUrn · [RD+] 4K · Film.2024.2160p.HDR · 👤 210 💾 8.4 GB',
          height: 2160,
          bytes: (8.4 * _gb).round(),
          seeders: 210,
          tags: const {SourceTag.hdr, SourceTag.cached},
        ),
      );
    });

    test('gives no second line when the stream says nothing but a quality its '
        'badge shows', () {
      String? detail(StremioStream stream) =>
          SourceLink.stremio(1, stream).row().detail;
      expect(detail(_stremio('')), isNull);
      expect(detail(_stremio('1080p')), isNull);
      expect(detail(_stremio('', infoHash: 'aa')), isNull);
      expect(detail(_stremio('', filename: 'Film.mkv')), 'Film.mkv');
      // A camera copy has no badge, so its text stays.
      expect(detail(_stremio('CAM')), 'CAM');
    });

    test('leaves out of the second line a name that is the quality alone', () {
      String? detail(String name, String text) =>
          SourceLink.stremio(1, _stremio(text, name: name)).row().detail;
      expect(detail('1080p', 'Glass Harbor 1080p'), 'Glass Harbor 1080p');
      expect(detail('Lumentrio\n4K', 'Glass Harbor'), 'Glass Harbor');
      expect(detail('4K', ''), isNull);
    });

    test('is titled by its system when its add-on has no name and it names no '
        'provider', () {
      final row = SourceLink.stremio(1, _stremio('Film', addon: '')).row();
      expect((row.title, row.provider, row.detail), ('Stremio', null, 'Film'));
    });

    test('is a torrent by its hash and its file, whatever name it carries', () {
      SourceLink torrent(String title, {int? fileIdx = 3}) =>
          SourceLink.stremio(
            1,
            _stremio(title, infoHash: 'aabb', fileIdx: fileIdx),
          );
      final link = torrent('Film 1080p 👤 12');
      expect(link.isTorrent, isTrue);
      expect(link.opensApp, isFalse);
      expect(link.facts.isDirect, isFalse);
      expect(link.row().tags, {SourceTag.torrent});
      expect(torrent('Film 1080p 👤 90').address, link.address);
      expect(
        torrent('Film 1080p 👤 12', fileIdx: 4).address,
        isNot(link.address),
      );
      expect(torrent('Film', fileIdx: null).address, isNot(link.address));
    });

    test('that opens another app is known by the page it opens', () {
      final link = SourceLink.stremio(
        1,
        _stremio('Watch', externalUrl: 'https://service.invalid/film'),
      );
      expect(link.opensApp, isTrue);
      expect(link.isTorrent, isFalse);
      expect(link.address, 'https://service.invalid/film');
      expect(link.row().opensApp, isTrue);
    });
  });

  group('a link made from a Nuvio stream', () {
    test('keeps its facts, and reads no text for them or for its row', () {
      final stream = _nuvio('Kestrel', {
        'title': 'Film.2024.720p.HDR 👤 3 [1.1 GB]',
        'quality': '1080p',
        'size': '6.4 GB',
        'seeders': 12,
        'language': 'English',
      });
      LinkFacts.debugReads = debugSizesRead = 0;
      final link = SourceLink.nuvio(9, stream);
      expect(link.nuvio, same(stream));
      expect(link.facts, same(stream.facts));
      expect(link.stremio, isNull);
      expect(link.system, ExtensionSystem.nuvio);
      expect(link.finder, stream.scraper);
      expect(link.finderName, 'Kestrel');
      expect(link.address, 'https://cdn.invalid/v');
      // 45 direct + 85 for 1080p + 6 for each GB + 6 for 12 seeders.
      expect(link.score, 45 + 85 + 6 + 6);
      expect(
        link.row(),
        SourceRow(
          id: 9,
          title: 'Kestrel',
          provider: 'Kestrel',
          detail: 'Film.2024.720p.HDR 👤 3 [1.1 GB]',
          height: 1080,
          bytes: (6.4 * _gb).round(),
          seeders: 12,
          language: 'English',
          tags: const {SourceTag.hdr},
        ),
      );
      expect((LinkFacts.debugReads, debugSizesRead), (0, 0));
    });

    test('takes nothing from what its scraper is called', () {
      for (final scraper in ['4K Hub', 'TS Movies', 'HDR Hub']) {
        final link = SourceLink.nuvio(1, _nuvio(scraper));
        final row = link.row();
        expect(link.facts.height, isNull, reason: scraper);
        expect(link.score, 45, reason: 'a direct link, no more: $scraper');
        expect(_labels.badgesOf(row), isEmpty, reason: scraper);
        expect((row.title, row.detail), (scraper, null));
        expect(_labels.semanticsOf(row), scraper);
      }
      // So a link that says it is 1080p stands above them.
      expect(
        _ranked([
          _nuvio('4K Hub'),
          _nuvio('TS Movies'),
          _nuvio('Wren', {'title': 'Film 1080p'}),
        ]),
        [3, 1, 2],
      );
    });

    test('nor when its scraper writes that name into its texts, and shows them '
        'as they were sent', () {
      // And what the player shows: no name that reads as a height.
      const names = {
        'UHD Flicks': 'Film 1080p',
        '4K Hub': 'Film 1080p',
        'TS Movies': 'TS Movies · Film 1080p',
        'HDR.Cinema': 'HDR.Cinema · Film 1080p',
      };
      for (final MapEntry(key: scraper, value: label) in names.entries) {
        final link = SourceLink.nuvio(
          1,
          _nuvio(scraper, {'name': scraper, 'title': '$scraper · Film 1080p'}),
        );
        final row = link.row();
        expect(link.score, 45 + 85, reason: 'direct, and 1080p: $scraper');
        expect([for (final b in _labels.badgesOf(row)) b.text], ['1080p']);
        expect((row.title, row.detail), (scraper, '$scraper · Film 1080p'));
        final result = link.toStreamResult()!;
        expect((result.quality, result.source), (1080, label));
      }
      // Another scraper's word for its link is one about the link.
      final cam = SourceLink.nuvio(1, _nuvio('Wren', {'title': 'Film TS'}));
      expect(cam.score, 45 - 150);
    });

    test('is not 4K because a scraper or a site is called 4KHDPod', () {
      final links = [
        // Neither a title nor a name: v2 titled it by its scraper.
        _nuvio('4KHDPod'),
        _nuvio('4KHDPod', {'name': '4KHDPod | Dual-Audio', 'title': 'Film'}),
        _nuvio('4KHDPod', {'title': '4KHDPod 1080p', 'quality': 'Auto'}),
        _nuvio('4KHDPod', {'url': 'https://4khdpod.invalid/v'}),
      ];
      expect(
        [for (final link in _links(links)) link.facts.height],
        [null, null, 1080, null],
      );
    });

    test('shows its name and its title, each once, on one line', () {
      String? detail(String scraper, Map<String, Object?> json) =>
          SourceLink.nuvio(1, _nuvio(scraper, json)).row().detail;
      expect(
        detail('Kestrel', {'name': 'Server 1', 'title': 'Film.2024.WEB'}),
        'Server 1 · Film.2024.WEB',
      );
      expect(
        detail('Kestrel', {'title': 'Film\r\n  WEB\n\n5.1'}),
        'Film · WEB · 5.1',
      );
      expect(detail('Kestrel', {'name': 'Film WEB'}), 'Film WEB');
      expect(
        detail('Kestrel', {'name': '1080p', 'title': 'Film 1080p WEB'}),
        'Film 1080p WEB',
      );
      expect(
        detail('Kestrel', {'name': 'Film 1080P WEB', 'title': 'film 1080p'}),
        'Film 1080P WEB',
      );
      // The row's title names the scraper already.
      expect(detail('Kestrel', const {}), isNull);
      expect(detail('Kestrel', {'name': 'kestrel'}), isNull);
      // One text given for both is said once, however long it is; of two, one
      // is looked for in the other up to 256 characters.
      final long = 'x' * 257;
      expect(detail('Kestrel', {'name': long}), long);
      expect(detail('Kestrel', {'name': long, 'title': long}), long);
      expect(
        detail('Kestrel', {'name': 'x' * 256, 'title': 'Film $long'}),
        'Film $long',
      );
      expect(
        detail('Kestrel', {'name': long, 'title': 'Film $long'}),
        '$long · Film $long',
      );
    });

    test('says in its scraper\'s words what no badge does: that it is a camera '
        'copy, or what it is when nobody knows its height', () {
      String? detail(String? quality, {String? title = 'Film (2024)'}) =>
          SourceLink.nuvio(
            1,
            _nuvio('Kestrel', {'quality': ?quality, 'title': ?title}),
          ).row().detail;

      for (final words in ['CAM', 'HDTS', 'TS', 'HD-CAM', 'WEB-DL', 'HDRip']) {
        expect(detail(words), '$words · Film (2024)');
      }
      expect(detail('CAM', title: null), 'CAM');
      // Each word once: none the link's own text or its badge says already.
      expect(detail('cam', title: 'Film.2024.CAM.x264'), 'Film.2024.CAM.x264');
      expect(detail('WEB-DL', title: 'Film WEB DL'), 'Film WEB DL');
      expect(detail('CAM | WEB', title: 'Film WEB'), 'CAM · Film WEB');
      expect(detail('HDTS hdts'), 'HDTS · Film (2024)');
      expect(detail('1080p CAM'), 'CAM · Film (2024)');
      expect(detail('HDR CAM'), 'CAM · Film (2024)');
      // Whole words: "Knights" says no "TS".
      expect(detail('TS', title: 'The Knights'), 'TS · The Knights');
      // Nothing to say, or a badge says it all.
      for (final quality in [
        null,
        'Auto',
        'UNKNOWN',
        '1080p',
        '4K',
        'HD',
        'HDR',
        '1080p WEB-DL',
      ]) {
        expect(detail(quality), 'Film (2024)', reason: '"$quality"');
      }
      expect(detail('Auto', title: null), isNull);
      // The title says it is a camera copy; the field doesn't.
      expect(detail('1080p WEB-DL', title: 'Film HDCAM'), 'Film HDCAM');
    });

    test('from a scraper whose name is blank is titled by its own text, and '
        'with none by its system', () {
      for (final blank in ['', '  ', '\u200b \ufeff']) {
        final named = SourceLink.nuvio(1, _nuvio(blank, {'title': 'Film WEB'}));
        expect(named.finderName, '');
        final row = named.row();
        expect((row.title, row.provider, row.detail), ('Film WEB', null, null));
        final bare = SourceLink.nuvio(1, _nuvio(blank)).row();
        expect((bare.title, bare.provider, bare.detail), ('Nuvio', null, null));
        expect(_labels.semanticsOf(bare), 'Nuvio');
      }
    });

    test('shows its scraper\'s name without the padding, and once, and stands '
        'by it', () {
      final link = SourceLink.nuvio(
        1,
        _nuvio('\u200b4KHDPod\ufeff ', {'name': '4KHDPod'}),
      );
      expect(link.finderName, '4KHDPod');
      final row = link.row();
      expect(
        (row.title, row.provider, row.detail),
        ('4KHDPod', '4KHDPod', null),
      );
      expect(_ranked([_nuvio('Beta'), _nuvio('\u200bAlpha')]), [2, 1]);
    });

    test('takes a count of seeders below 0 for none', () {
      int? seeders(Map<String, Object?> json) =>
          SourceLink.nuvio(1, _nuvio('Kestrel', json)).facts.seeders;
      expect(seeders({'seeders': -1}), isNull);
      expect(seeders({'title': 'Film 👤 40', 'seeders': -1}), 40);
      expect(seeders({'title': 'Film 👤 40', 'seeders': 0}), 0);
    });

    test('is a torrent by a hash or a magnet, and else plays at once', () {
      SourceLink link(Map<String, Object?> json) =>
          SourceLink.nuvio(1, _nuvio('Kestrel', json));
      final direct = link(const {});
      expect(direct.isTorrent, isFalse);
      expect(direct.facts.isDirect, isTrue);
      for (final json in [
        {'url': 'magnet:?xt=urn:btih:aabb&dn=Film.1080p'},
        {'url': null, 'infoHash': 'aabb', 'fileIdx': 2},
      ]) {
        final torrent = link(json);
        expect(torrent.isTorrent, isTrue);
        expect(torrent.facts.isDirect, isFalse);
        expect(torrent.row().tags, {SourceTag.torrent});
        expect(torrent.opensApp, isFalse);
      }
    });

    test('from a magnet is known by its hash and its file, as a Stremio '
        'torrent is, and the player gets the magnet whole', () {
      SourceLink link(String magnet) =>
          SourceLink.nuvio(1, _nuvio('Kestrel', {'url': magnet}));
      const magnet =
          'magnet:?xt=urn:btih:AABBCCDD&dn=Film&tr=udp%3A%2F%2Fa.invalid&so=3';
      expect(link(magnet).address, 'aabbccdd/3');
      expect(
        SourceLink.stremio(
          1,
          _stremio('Film', infoHash: 'aabbccdd', fileIdx: 3),
        ).address,
        'aabbccdd/3',
      );
      expect(link(magnet).nuvio!.toStreamResult().url, magnet);
      // Another name and other trackers make it no other link; another file, or
      // none, does.
      expect(
        link('magnet:?also=4&so=3&tr=x&xt=urn:btih:aabbccdd').address,
        'aabbccdd/3',
      );
      expect(link('magnet:?xt=urn:btih:aabbccdd&so=4').address, 'aabbccdd/4');
      // Of several files, the player plays the first.
      expect(link('magnet:?xt=urn:btih:aabbccdd&so=3-5').address, 'aabbccdd/3');
      expect(
        link('magnet:?xt=urn:btih:aabbccdd').address,
        SourceLink.stremio(1, _stremio('Film', infoHash: 'aabbccdd')).address,
      );
      expect(
        SourceLink.nuvio(
          1,
          _nuvio('Kestrel', {'url': null, 'infoHash': 'aabb', 'fileIdx': 2}),
        ).address,
        'aabb/2',
      );
      // One with no such hash is known as it stands, and so is an address that
      // plays at once, whatever is in it.
      for (final other in [
        'magnet:?xt=urn:btmh:1220aabb&dn=Film',
        'https://cdn.invalid/v?xt=urn:btih:aabbccdd&so=3',
      ]) {
        expect(link(other).address, other);
      }
    });
  });

  test('a row says what the list knows beside: its system when both are in it, '
      'what a check found, and its download', () {
    final row = SourceLink.nuvio(1, _nuvio('Kestrel')).row(
      system: 'Nuvio',
      reach: SourceReach.unreachable,
      reason: 'Blocked (403)',
      download: const SourceDownload.off('No space'),
    );
    expect(row.system, 'Nuvio');
    expect(row.reach, SourceReach.unreachable);
    expect(row.reason, 'Blocked (403)');
    expect(row.download, const SourceDownload.off('No space'));
  });

  test('a test\'s answer replaces what the text said, and nothing else: the '
      'number stays, and no text is read', () {
    final stream = _nuvio('Kestrel', {
      'title': 'Film HDR 👤 10',
      'quality': '2160p',
      'size': '20 GB',
      'language': 'English',
    });
    final link = SourceLink.nuvio(4, stream);
    expect(link.score, 45 + 140 + 20 + 5);
    LinkFacts.debugReads = debugSizesRead = 0;

    final both = link.tested(height: 720, bytes: 800 * _mb);
    expect(both.score, 45 + 45 + 1 + 5);
    expect(
      (both.id, both.finder, both.address),
      (4, link.finder, link.address),
    );
    expect(both.nuvio, same(stream));
    expect(
      both.row(),
      const SourceRow(
        id: 4,
        title: 'Kestrel',
        provider: 'Kestrel',
        detail: 'Film HDR 👤 10',
        height: 720,
        bytes: 800 * _mb,
        seeders: 10,
        language: 'English',
        tags: {SourceTag.hdr},
      ),
    );

    // What it didn't find out stays as the text had it.
    expect(link.tested(height: 1080).facts.bytes, 20 * _gb);
    expect(link.tested(bytes: _gb).facts.height, 2160);
    expect((LinkFacts.debugReads, debugSizesRead), (0, 0));

    // Nor does it lift a camera copy, or take the points of a cached link.
    final copy = SourceLink.nuvio(
      6,
      _nuvio('Kestrel', {'title': '[RD+] Film 720p HDCAM'}),
    );
    expect(copy.score, 70 + 45 + 45 - 150);
    expect(copy.tested(height: 1080).score, 70 + 45 + 85 - 150);
    expect(copy.tested(height: 1080).row().tags, {SourceTag.cached});

    // A Stremio link keeps its stream too, and stays the torrent it is.
    final torrent = SourceLink.stremio(5, _stremio('Film', infoHash: 'aa'));
    expect(torrent.tested(height: 1080).stremio, same(torrent.stremio));
    expect(torrent.tested(height: 1080).isTorrent, isTrue);
  });

  test('a link under another number says the same, tested or not, and reads no '
      'text for it', () {
    final [stremio, nuvio] = _links([
      _stremio('Film.2024.2160p.HDR 👤 210 💾 8.4 GB', name: '[RD+] 4K'),
      _nuvio('LyraMovies', {'title': 'Film 1080p 2.1 GB', 'language': 'Hindi'}),
    ]);
    LinkFacts.debugReads = debugSizesRead = 0;
    for (final link in [stremio, nuvio, nuvio.tested(height: 720)]) {
      final after = link.numbered(41);
      expect(after.id, 41);
      expect(after.numbered(link.id).row(), link.row());
      expect(
        (after.finder, after.address, after.facts, after.score),
        (link.finder, link.address, link.facts, link.score),
      );
      expect(after.stremio, same(link.stremio));
      expect(after.nuvio, same(link.nuvio));
    }
    expect((LinkFacts.debugReads, debugSizesRead), (0, 0));
  });

  test('a test that found no height and no size, 0 or less, leaves what the '
      'text said', () {
    final link = SourceLink.nuvio(
      1,
      _nuvio('Kestrel', {'title': 'Film 1080p', 'size': '2 GB'}),
    );
    for (final nothing in [null, 0, -1]) {
      final after = link.tested(height: nothing, bytes: nothing);
      expect(
        (after.facts.height, after.facts.bytes, after.score),
        (1080, 2 * _gb, link.score),
        reason: '$nothing',
      );
    }
  });

  group('the player\'s link', () {
    test('is its stream\'s, with the height its row shows, which is a test\'s '
        'once one found it', () {
      for (final link in _links([
        _stremio('Film 1080p 💾 2 GB', name: 'MovieUrn\nHindi'),
        _nuvio('Kestrel', {
          'quality': 'HD',
          'size': '2 GB',
          'url': 'https://cdn.invalid/film.1080p.mkv',
          'provider': 'MovieUrn',
        }),
      ])) {
        final result = link.toStreamResult()!;
        expect(result.url, link.address);
        expect(result.finder, link.finder);
        expect(result.providerName, '${link.finderName} · MovieUrn');
        expect(bytesOfText(result.source), 2 * _gb, reason: 'read there');
        expect((result.quality, link.row().height), (1080, 1080));

        final after = link.tested(height: 720).toStreamResult()!;
        expect((after.quality, after.source), (720, result.source));
        expect(link.tested(height: 0).toStreamResult()!.quality, 1080);
      }
    });

    test('says no height when nobody knows it, not 0, and gets one from a '
        'test', () {
      for (final link in _links([
        _stremio('Film', addon: 'Cinema HD'),
        _nuvio('4K Hub'),
      ])) {
        final result = link.toStreamResult()!;
        expect((result.quality, result.source), (null, 'Auto'));
        expect(link.tested(height: 2160).toStreamResult()!.quality, 2160);
      }
    });

    test('keeps what debrid made it from, tested or not, so that the player '
        'can ask for it again', () {
      const made = (magnet: 'magnet:?xt=urn:btih:ab', filename: 'Film.mkv');
      final link = SourceLink.stremio(
        1,
        StremioStream(
          addon: _addon('a'),
          addonName: 'A',
          url: 'https://cdn.invalid/v',
          madeFrom: made,
        ),
      );
      expect(link.toStreamResult()!.madeFrom, made);
      final after = link.tested(height: 720).numbered(2).toStreamResult()!;
      expect((after.quality, after.madeFrom), (720, made));
      expect('$link', isNot(contains('btih')), reason: 'never logged');
    });

    test(
      'names a subtitle\'s language as it is told to, and is none for a link '
      'another app opens',
      () {
        final stream = StremioStream(
          addon: _addon('a'),
          addonName: 'A',
          url: 'https://cdn.invalid/v',
          subtitles: const [
            StremioSubtitle(id: '1', url: 'https://s.invalid/1', lang: 'fin'),
          ],
        );
        String? label(StreamResult? result) => result!.subtitles!.single.label;
        final link = SourceLink.stremio(1, stream);
        expect(label(link.toStreamResult()), 'Fin');
        expect(
          label(link.toStreamResult(languageName: (code) => 'In $code')),
          'In fin',
        );
        final away = _stremio(
          'Watch',
          externalUrl: 'https://service.invalid/a',
        );
        expect(SourceLink.stremio(1, away).toStreamResult(), isNull);
      },
    );
  });

  test('a link never shows its address, which can hold a person\'s key', () {
    final links = _links([
      _stremio('Film', url: 'https://cdn.invalid/private/v.mkv'),
      _nuvio('Kestrel', {
        'title': 'https://cdn.invalid/private/v.mkv',
        'url': 'https://cdn.invalid/private/v.mkv',
      }),
      _stremio('Film', infoHash: 'aabbccdd', fileIdx: 3),
      // One whose finder goes by an address.
      _nuvio('https://cdn.invalid/private/manifest.json'),
    ]);
    for (final link in links) {
      expect('$link', contains('${link.id}'));
      expect('$link', isNot(contains('private')));
      expect('$link', isNot(contains('aabbccdd')));
    }
  });

  group('the order', () {
    test('is by the points, whichever system a link is from', () {
      // In the order of their points, best first.
      final streams = [
        _stremio('[RD+] Film 2160p 💾 8 GB'),
        _nuvio('Kestrel', {'quality': '4K', 'size': '6.4 GB'}),
        _stremio('Film 4K 👤 3', infoHash: 'aa'),
        _nuvio('Wren', {'quality': '1080p', 'size': '2.1 GB'}),
        _stremio('Film 1080p'),
        _stremio('Film 1080p 👤 96 💾 2.1 GB', infoHash: 'bb'),
        _nuvio('Heron', {'title': 'Film 720p', 'size': '840 MB'}),
        // A direct 720p link starts at once: above this 1080p torrent.
        _stremio('Film 1080p 👤 4', infoHash: 'cc'),
        _nuvio('Kestrel'),
        _nuvio('Kestrel', {'title': 'Film 1080p HDCAM'}),
      ];
      expect(
        [for (final link in _links(streams)) link.score],
        [263, 191, 142, 132, 130, 117, 91, 87, 45, -20],
      );
      final best = [for (var i = 1; i <= streams.length; i++) i];
      expect(_ranked(streams), best);
      expect(
        _ids(rankLinks(_links(streams).reversed.toList())),
        best,
        reason: 'from the last to the first',
      );
    });

    test('goes by the height that suits the device, whichever system a link is '
        'from; one of another film stays last', () {
      final streams = [
        _stremio('Zanzibar 2160p'),
        _nuvio('Kestrel', {'quality': '1080p'}),
        _stremio('Zanzibar 720p'),
        _stremio('Another 1080p'),
        _nuvio('Kestrel'),
      ];
      List<int> under(HeightOrder? heights) =>
          _ids(rankLinks(_links(streams), title: 'Zanzibar', heights: heights));
      expect(under(null), [1, 2, 3, 5, 4]);
      expect(under(heightOrderOf(QualityPreference.automatic)), [
        2,
        1,
        3,
        5,
        4,
      ]);
      // 4K is worth no more there than a height that nobody knows.
      expect(under(heightOrderOf(QualityPreference.q720)), [3, 2, 5, 1, 4]);
      expect(
        under(
          heightOrderOf(
            QualityPreference.automatic,
            highest: StreamQualityTier.q1080,
          ),
        ),
        [2, 3, 5, 1, 4],
      );
    });

    test('v2\'s two cases for Nuvio still hold', () {
      // Equal links keep their scrapers' order, HDR or not.
      expect(
        _ranked([
          _nuvio('Beta', {'title': 'Film 1080p HDR WEB-DL'}),
          _nuvio('Alpha', {'title': 'Film 1080p WEB-DL'}),
        ]),
        [2, 1],
      );
      // The higher one of two alike comes first.
      expect(
        _ranked([
          _nuvio('Alpha', {'title': 'Film 720p WEB-DL'}),
          _nuvio('Beta', {'title': 'Film 1080p WEB-DL'}),
        ]),
        [2, 1],
      );
    });

    test('height no longer comes first: a direct 720p link stands above a '
        '1080p torrent with few seeders, and below one with many', () {
      Object torrent(int seeders) => _nuvio('Alpha', {
        'url': 'magnet:?xt=urn:btih:aa',
        'quality': '1080p',
        'seeders': seeders,
      });
      final direct = _nuvio('Beta', {'quality': '720p'});
      expect(_ranked([torrent(4), direct]), [2, 1]);
      expect(_ranked([torrent(40), direct]), [1, 2]);
    });

    test('puts a direct link that says FHD above one of 720p', () {
      expect(
        _ranked([
          _nuvio('Alpha', {'title': 'Film 720p'}),
          _nuvio('Beta', {'title': 'Film FHD'}),
        ]),
        [2, 1],
      );
    });

    test('gives HDR nothing, in either system', () {
      expect(
        _ranked([
          _stremio('Film 1080p HDR', addon: 'Beta'),
          _nuvio('Alpha', {'title': 'Film 1080p'}),
          _nuvio('Gamma', {'title': 'Film 1080p DV HDR10+'}),
        ]),
        [2, 1, 3],
      );
    });

    test('sinks a camera copy, in either system', () {
      expect(
        _ranked([
          _nuvio('Alpha', {'title': 'Film 2160p CAM'}),
          _stremio('Film 2160p HDTS', addon: 'Beta'),
          _nuvio('Gamma', {'title': 'Film 360p'}),
          // Its scraper alone says so.
          _nuvio('Delta', {'title': 'Film 2160p', 'quality': 'CAM'}),
        ]),
        [3, 1, 2, 4],
      );
    });

    test('puts equal links by the name of who found them, then in their own '
        'order, whoever answered first', () {
      final members = [
        [
          for (var i = 0; i < 20; i++)
            _stremio('Film 1080p', addon: 'Beta', url: 'https://b.invalid/$i'),
        ],
        [
          for (var i = 0; i < 20; i++)
            _nuvio('Alpha', {
              'title': 'Film 1080p',
              'url': 'https://a.invalid/$i',
            }),
        ],
        // Two finders of one name: told apart by what they are, not by who
        // came first.
        [
          for (var i = 0; i < 20; i++)
            _nuvio('Beta', {
              'title': 'Film 1080p',
              'url': 'https://c.invalid/$i',
            }),
        ],
      ];
      final expected = [
        for (var i = 0; i < 20; i++) 'https://a.invalid/$i',
        for (var i = 0; i < 20; i++) 'https://c.invalid/$i',
        for (var i = 0; i < 20; i++) 'https://b.invalid/$i',
      ];
      for (final arrival in const [
        [0, 1, 2],
        [1, 2, 0],
        [2, 0, 1],
        [2, 1, 0],
      ]) {
        final links = _links([for (final m in arrival) ...members[m]]);
        expect(links.map((link) => link.score).toSet(), hasLength(1));
        expect(
          [for (final link in rankLinks(links)) link.address],
          expected,
          reason: 'they answered in the order $arrival',
        );
      }
    });

    test('puts links that name another film last, inside one add-on\'s links, '
        'in a mixed list too', () {
      final streams = [
        // Its own links name the film, so this one names another.
        _stremio('Twilight 2160p', addon: 'Bridge'),
        _nuvio('Kestrel', {'title': 'Film 1080p HDCAM'}),
        _stremio('Zanzibar 480p', addon: 'Bridge'),
        // An add-on that never names the film, and a scraper: not judged.
        _stremio('Server 1 720p', addon: 'Other'),
        _nuvio('Wren', {'title': 'Twilight 1080p'}),
        // The film's year is enough.
        _stremio('Sansibar 2026 1080p', addon: 'Bridge'),
      ];
      expect(_ranked(streams, title: 'Zanzibar', year: 2026), [
        6,
        5,
        4,
        3,
        2,
        1,
      ]);
      // With no title to look for, the points decide alone.
      expect(_ranked(streams), [1, 6, 5, 4, 3, 2]);
    });

    test('of no links, or of one, is that', () {
      expect(rankLinks(const []), isEmpty);
      expect(_ranked([_nuvio('Kestrel')], title: 'Zanzibar'), [1]);
    });

    test('of 300 links is the same each time, and making them, ranking them, '
        'testing them, showing them and handing them on reads no text', () {
      const heights = ['', '480p', '720p', '1080p', '2160p'];
      final streams = [
        for (var i = 0; i < 300; i++)
          if (i.isEven)
            _stremio(
              '${i % 3 == 0 ? 'Zanzibar' : 'Other'} ${heights[i % 5]}',
              addon: 'Addon ${i % 7}',
              infoHash: i % 4 == 0 ? 'hash$i' : null,
              url: 'https://s.invalid/$i',
            )
          else
            _nuvio('Scraper ${i % 11}', {
              'title': 'Film ${heights[i % 5]}',
              'quality': i % 3 == 0 ? 'CAM' : null,
              'size': '$i MB',
              'url': 'https://n.invalid/$i',
            }),
      ];
      expect(LinkFacts.debugReads, greaterThanOrEqualTo(300));
      LinkFacts.debugReads = debugSizesRead = 0;
      final links = _links(streams);
      expect(links, hasLength(300));

      final once = rankLinks(links, title: 'Zanzibar', year: 2026);
      final twice = rankLinks(links, title: 'Zanzibar', year: 2026);
      expect(_ids(twice), _ids(once));
      expect(_ids(once).toSet(), hasLength(300));
      expect(_ids(once), isNot(_ids(links)));
      for (final link in once) {
        final after = link.tested(height: 720, bytes: _gb);
        expect(_labels.badgesOf(after.row()), isNotEmpty);
        expect(_labels.semanticsOf(link.row()), isNotEmpty);
        expect(after.toStreamResult(), isNotNull);
      }
      expect((LinkFacts.debugReads, debugSizesRead), (0, 0));
      // And the list it was given is as it was.
      expect(_ids(links), [for (var i = 1; i <= 300; i++) i]);
    });
  });
}
