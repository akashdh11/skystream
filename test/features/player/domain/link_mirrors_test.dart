import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, StreamResult;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioStream, describeStremioStream, stremioStreamResults;
import 'package:skystream/features/player/domain/link_mirrors.dart';

const _addon = ExtensionId(
  ExtensionSystem.stremio,
  'https://addon.test/manifest.json',
);
const _gb = 1024 * 1024 * 1024;

/// An add-on's link, as the player gets it. Its text is the app's own, so a new
/// word in it that changes from ask to ask shows here.
StreamResult _found(
  String label, {
  String? url,
  String? infoHash,
  int? size,
  String? group,
}) => stremioStreamResults([
  StremioStream(
    addon: _addon,
    addonName: 'Addon',
    url: url,
    infoHash: infoHash,
    name: label,
    videoSize: size,
    bingeGroup: group,
  ),
]).single;

/// A provider's own link.
StreamResult _link(
  String url, {
  String source = 'Server 1',
  int? quality,
  Map<String, String>? headers,
}) => StreamResult(
  url: url,
  source: source,
  providerName: 'P',
  quality: quality,
  headers: headers,
);

void main() {
  group('the key of a link', () {
    test('stays when an add-on has it cached no more, with other seeds', () {
      final before = StremioStream(
        addon: _addon,
        addonName: 'Addon',
        infoHash: 'ab' * 20,
        name: '[RD+] 1080p 👤 12',
        videoSize: 8 * _gb,
      );
      expect(
        describeStremioStream(before),
        allOf(contains('Cached'), contains('Torrent'), contains('12 seeds')),
        reason: 'the words this is about',
      );
      for (final label in const ['1080p 👤 40', '[RD download] 1080p 👤 40']) {
        final now = _found(label, url: 'https://x.test/a', size: 8 * _gb);
        expect(
          mirrorKeyOf(stremioStreamResults([before]).single),
          mirrorKeyOf(now),
        );
      }
    });

    test('tells two sizes of one release apart', () {
      StreamResult sized(int size) =>
          _found('1080p', url: 'https://x.test/a', size: size, group: 'g');
      expect(mirrorKeyOf(sized(8 * _gb)), isNot(mirrorKeyOf(sized(2 * _gb))));
      expect(mirrorKeyOf(sized(8 * _gb)), mirrorKeyOf(sized(8 * _gb)));
    });

    test('stays when only a test of the link had found its height', () {
      final found = _found('Film', url: 'https://x.test/a');
      expect(found.quality, isNull);
      expect(mirrorKeyOf(found.copyWith(quality: 1080)), mirrorKeyOf(found));
    });

    test("takes all of a provider's own text, and its height", () {
      expect(
        mirrorKeyOf(_link('u', source: 'HD · Cached')),
        isNot(mirrorKeyOf(_link('u', source: 'HD'))),
      );
      expect(
        mirrorKeyOf(_link('u', quality: 1080)),
        isNot(mirrorKeyOf(_link('u', quality: 720))),
      );
    });
  });

  group('the fresh link of a mirror', () {
    /// The new address of each of [old], the first of which plays.
    List<String?> now(List<String> old, List<String> fresh) {
      final renewed = renewedLinks(
        [for (final url in old) _link(url)],
        [for (final url in fresh) _link(url)],
        playing: 0,
      );
      return [for (final row in old.indexed) renewed[row.$1]?.url];
    }

    // The player has the link that was picked in front, the provider doesn't.
    test('is the one at its old path, wherever that stands', () {
      expect(
        now(
          ['https://x.test/c?t=1', 'https://x.test/a?t=1'],
          [
            'https://x.test/a?t=2',
            'https://x.test/b?t=2',
            'https://x.test/c?t=2',
          ],
        ),
        ['https://x.test/c?t=2', 'https://x.test/a?t=2'],
      );
    });

    test('is the one that is asked for the same, where one address serves '
        'every file', () {
      expect(
        now(
          ['https://x.test/get?id=2&t=1', 'https://x.test/get?id=1&t=1'],
          ['https://x.test/get?id=1&t=2', 'https://x.test/get?id=2&t=2'],
        ),
        ['https://x.test/get?id=2&t=2', 'https://x.test/get?id=1&t=2'],
      );
    });

    test('is the one with its file name on its server, else the one on its '
        'server, where the path holds the token', () {
      expect(
        now(
          [
            'https://x.test/t1/b.mp4',
            'https://y.test/t1/a.mp4',
            'https://x.test/t1/a.mp4',
          ],
          [
            'https://x.test/t2/a.mp4',
            'https://y.test/t2/z.mp4',
            'https://x.test/t2/b.mp4',
          ],
        ),
        [
          'https://x.test/t2/b.mp4',
          'https://y.test/t2/z.mp4',
          'https://x.test/t2/a.mp4',
        ],
      );
    });

    test('goes by its place where nothing else tells it apart, and there is '
        'none for the last when fewer came', () {
      final old = [for (var i = 0; i < 3; i++) 'https://x.test/t1-$i/film'];
      List<String> came(int count) => [
        for (var i = 0; i < count; i++) 'https://x.test/t2-$i/film',
      ];
      expect(now(old, came(3)), came(3));
      expect(now(old, came(2)), [...came(2), null]);
      expect(now(old, []), [null, null, null]);
    });

    test('is never a torrent', () {
      final torrent = _found('1080p', infoHash: 'ab' * 20);
      final link = _found('1080p', url: 'https://x.test/a');
      expect(mirrorKeyOf(torrent), mirrorKeyOf(link));
      expect(renewedLinks([link], [torrent], playing: 0), isEmpty);
    });
  });

  group('of the whole list', () {
    test('each link that came anew has its row, and what is known of its '
        'height stays', () {
      final links = [
        _found('Film', url: 'https://x.test/a?t=1').copyWith(quality: 1080),
        _link('https://x.test/same'),
        _link('https://x.test/b?t=1', source: 'Server 2'),
        _link('https://x.test/gone', source: 'Server 3'),
      ];
      final renewed = renewedLinks(links, [
        _link('https://x.test/b?t=2', source: 'Server 2'),
        _link('https://x.test/same', headers: const {}),
        _found('Film', url: 'https://x.test/a?t=2'),
      ], playing: 1);
      expect(renewed.map((row, link) => MapEntry(row, link.url)), {
        0: 'https://x.test/a?t=2',
        2: 'https://x.test/b?t=2',
      });
      expect(renewed[0]!.quality, 1080);
    });

    test('the same address with other headers is new', () {
      final renewed = renewedLinks(
        [
          _link('https://x.test/a', headers: const {'Cookie': 'a=1'}),
        ],
        [
          _link('https://x.test/a', headers: const {'Cookie': 'a=2'}),
        ],
        playing: 0,
      );
      expect(renewed[0]!.headers, {'Cookie': 'a=2'});
    });

    test('the same address and headers with another interceptor is new, and '
        'keeps the new one', () {
      StreamResult through(String? handle) => _link(
        'https://x.test/a',
        quality: 1080,
        headers: const {'Cookie': 'a=1'},
      ).copyWith(interceptorHandle: handle);
      Map<int, StreamResult> renewed(String? before, String? now) =>
          renewedLinks([through(before)], [through(now)], playing: 0);

      expect(renewed('cs3:7', 'cs3:9')[0]!.interceptorHandle, 'cs3:9');
      expect(renewed(null, 'cs3:9')[0]!.interceptorHandle, 'cs3:9');
      expect(renewed('cs3:7', null)[0]!.interceptorHandle, isNull);
      expect(renewed('cs3:7', 'cs3:7'), isEmpty);
    });

    test('a torrent stays one', () {
      final torrent = _found('1080p', infoHash: 'ab' * 20);
      expect(
        renewedLinks(
          [torrent, _link('https://x.test/a?t=1')],
          [_found('1080p', url: 'https://x.test/film')],
          playing: 1,
        ),
        isEmpty,
      );
    });

    test(
      'what debrid made is renewed by debrid alone, and nothing else is',
      () {
        final plain = _found('1080p', url: 'https://x.test/a?t=1');
        final made = plain.copyWith(
          url: 'https://debrid.test/1',
          madeFrom: (magnet: 'magnet:?xt=urn:btih:ab', filename: 'a.mkv'),
        );
        final links = [made, plain];
        expect(
          renewedLinks(links, [
            made.copyWith(url: 'https://debrid.test/2'),
          ], playing: 0).map((row, link) => MapEntry(row, link.url)),
          {0: 'https://debrid.test/2'},
        );
        expect(
          renewedLinks(links, [
            plain.copyWith(url: 'https://x.test/a?t=2'),
          ], playing: 1).map((row, link) => MapEntry(row, link.url)),
          {1: 'https://x.test/a?t=2'},
        );
      },
    );
  });

  group('the one that played, once all links were asked for again,', () {
    String? now(String was, List<StreamResult> fresh) =>
        sameLinkIn(fresh, _link(was))?.url;

    test('is the only one of its kind, wherever it is by then', () {
      expect(
        now('https://a.test/x?t=1', [
          _link('https://a.test/x?t=2', source: 'Server 2'),
          _link('https://z.test/y'),
        ]),
        'https://z.test/y',
      );
    });

    test('is of several the one with its address or its file', () {
      final others = [_link('https://b.test/x'), _link('https://a.test/y')];
      expect(
        now('https://a.test/x?t=1', [...others, _link('https://a.test/x?t=2')]),
        'https://a.test/x?t=2',
      );
      expect(
        now('https://a.test/1/film.mkv', [
          ...others,
          _link('https://a.test/2/film.mkv'),
        ]),
        'https://a.test/2/film.mkv',
      );
    });

    test('is none where it could be any', () {
      expect(
        now('https://a.test/x', [
          _link('https://b.test/x'),
          _link('https://c.test/x'),
        ]),
        isNull,
      );
      expect(now('https://a.test/x', const []), isNull);
    });
  });
}
