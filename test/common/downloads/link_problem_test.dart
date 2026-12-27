// Plan 4E (Task 4E-5) and plan 5B (5B-R11): what a link itself says against
// saving it, with no site asked. The page's list of links, the player and the
// downloads all go by this one rule.
//
// Every address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DrmKind, StreamResult;
import 'package:skystream/common/downloads/link_problem.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;

const _film = 'https://cdn.test/films/one.mkv';

DownloadProblem? _of(
  String url, {
  String? mediaType,
  String? licenseUrl,
  DrmKind? drmKind,
  String? drmKid,
  String? drmKey,
  String source = 'Server 1',
}) => problemOf(
  StreamResult(
    url: url,
    source: source,
    mediaType: mediaType,
    licenseUrl: licenseUrl,
    drmKind: drmKind,
    drmKid: drmKid,
    drmKey: drmKey,
  ),
);

void main() {
  test('a film that a debrid service makes when it is asked for', () {
    const hash = '0123456789ABCDEF0123456789abcdef01234567';
    bool isMade(String url) =>
        isMadeWhenAsked(StreamResult(url: url, source: 'Server 1'));
    for (final url in [
      'https://made.test/k/$hash/0/one.mkv',
      'https://made.test/play?of=$hash&n=1',
      'https://made.test/resolve/one.mkv',
      'https://made.test/a/playback/one',
      'https://made.test/Real-Debrid/one.mkv',
      'https://store.torbox.test/one',
      'https://made.test/get?of=a%2Fresolve%2Fone',
      'https://made.test/%72esolve/one.mkv',
      'https://made.test/%72esolve/caf%E9.mkv',
    ]) {
      expect(isMade(url), isTrue, reason: url);
    }
    for (final url in [
      _film,
      'https://cdn.test/${hash}89abcdef0123456789abcdef/one.mkv',
      'https://cdn.test/resolved/one.mkv?token=0123456789abcdef',
      'https://cdn.test/100%/one.mkv',
    ]) {
      expect(isMade(url), isFalse, reason: url);
    }
  });

  test(
    'with debrid a magnet can be saved, and nothing else that could not',
    () {
      const hash = '0123456789abcdef0123456789abcdef01234567';
      DownloadProblem? of(String url) =>
          problemOf(StreamResult(url: url, source: 'One'), hasDebrid: true);
      for (final url in [
        'magnet:?xt=urn:btih:$hash',
        ' MAGNET:?xt=urn:btih:$hash&dn=One',
      ]) {
        expect(of(url), isNull);
        expect(_of(url), DownloadProblem.unsupported);
      }
      for (final url in [
        'https://cdn.test/one.torrent',
        'http://127.0.0.1:8090/stream?link=$hash&index=1&play',
        'https://cdn.test/one.mpd',
        'stremio://detail/movie/tt1',
        '',
      ]) {
        expect(of(url), DownloadProblem.unsupported, reason: url);
      }
      expect(of(_film), isNull);
    },
  );

  group('nothing says no to', () {
    for (final (what, url) in [
      ('a film', _film),
      ('one without a secure address', 'http://cdn.test/one.mp4'),
      ('one whose scheme shouts', 'HTTPS://cdn.test/one.mp4'),
      ('one with spaces round it', '  $_film\n'),
      ('one with a space in its name', 'https://cdn.test/films/one two.mkv'),
      ('one with a loose percent', 'https://cdn.test/films/100%.mkv'),
      ('one without an ending', 'https://cdn.test/download/8731'),
      (
        'one whose query mentions a playlist',
        'https://cdn.test/one.mp4?from=list.m3u8',
      ),
      (
        'one whose query mentions a torrent',
        'https://cdn.test/one.mp4?name=one.torrent',
      ),
      ('one of a folder called so', 'https://cdn.test/a.mpd/one.mp4'),
      ('an HLS playlist', 'https://cdn.test/one/master.m3u8'),
      ('one that shouts', 'https://cdn.test/one/MASTER.M3U8'),
      ('one with a query', 'https://cdn.test/one/master.m3u8?key=1#t=2'),
      ("another server of this device's", 'http://127.0.0.1:8096/Items/7'),
      (
        "another site's /stream",
        'https://site.test/stream?link=abc&index=1&play',
      ),
      (
        'our proxy as it stood before the app started anew',
        'http://127.0.0.1:1/proxy?url=https%3A%2F%2Fcdn.test%2Fa.mkv&t=old',
      ),
    ]) {
      test(what, () => expect(_of(url), isNull));
    }

    test('a film that its source calls progressive', () {
      expect(_of(_film, mediaType: 'progressive'), isNull);
      expect(_of(_film, mediaType: ''), isNull);
    });

    test('one that its source calls HLS', () {
      expect(_of('https://cdn.test/play/8731', mediaType: 'hls'), isNull);
    });

    test('a film whose licence and keys are empty', () {
      expect(_of(_film, licenseUrl: '', drmKid: ' ', drmKey: ''), isNull);
    });

    test('a film whose source is only called a torrent', () {
      expect(_of(_film, source: 'Torrent mirror'), isNull);
    });
  });

  group("can't be saved:", () {
    for (final (what, url) in [
      ('no address', ''),
      ('nothing but spaces', '  '),
      ('no address at all', 'not an address'),
      ('an address without a host', 'https:///one.mkv'),
      ('an address with a broken port', 'https://cdn.test:port/one.mkv'),
      ('a magnet', 'magnet:?xt=urn:btih:0123456789abcdef'),
      ('a magnet that shouts', 'MAGNET:?xt=urn:btih:0123456789abcdef'),
      ('a torrent file', 'https://site.test/get/one.torrent'),
      ('one that shouts, with a query', 'https://site.test/One.TORRENT?key=1'),
      (
        "our torrent server's",
        'http://127.0.0.1:8090/stream?link=0123456789abcdef&index=1&play',
      ),
      (
        'one that our proxy opened in version 2',
        'http://127.0.0.1:9001/cenc?url=https%3A%2F%2Fcdn.test%2Fa&t=old',
      ),
      ('a file of this device', 'file:///films/one.mkv'),
      ('a path', '/films/one.mkv'),
      ('a Windows path', r'C:\films\one.mkv'),
      ('another kind of address', 'rtmp://live.test/one'),
      ('a DASH playlist', 'https://cdn.test/one/manifest.mpd?key=1'),
      ('one that shouts, too', 'https://cdn.test/one/MANIFEST.MPD'),
    ]) {
      test(what, () => expect(_of(url), DownloadProblem.unsupported));
    }

    test('a DASH playlist by what its source calls it', () {
      for (final said in ['dash', ' Dash ']) {
        expect(
          _of('https://cdn.test/play/8731', mediaType: said),
          DownloadProblem.unsupported,
          reason: said,
        );
      }
    });

    test('a protected link, by any of the three', () {
      expect(
        _of(_film, licenseUrl: 'https://keys.test/licence'),
        DownloadProblem.unsupported,
      );
      expect(_of(_film, drmKid: '0123'), DownloadProblem.unsupported);
      expect(_of(_film, drmKey: '4567'), DownloadProblem.unsupported);
    });
  });

  test('a link that only says that it is protected cannot be saved either', () {
    for (final kind in DrmKind.values) {
      expect(
        _of(_film, drmKind: kind),
        DownloadProblem.unsupported,
        reason: kind.name,
      );
    }
  });

  group('behind our own proxy', () {
    final proxy = LocalProxyService.instance;
    setUp(proxy.startServer);
    tearDown(proxy.shutdown);

    test('a film can be saved', () {
      expect(_of(proxy.getProxyUrl(_film)), isNull);
      expect(
        _of(proxy.getProxyUrl(_film, headers: {'Referer': 'https://a.test/'})),
        isNull,
      );
    });

    test('a film that is made when it is asked for is known behind it', () {
      for (final (url, isMade) in [
        ('https://made.test/resolve/one.mkv', true),
        ('https://made.test/%72esolve/one.mkv', true),
        (_film, false),
      ]) {
        final behind = proxy.getProxyUrl(
          url,
          headers: {'Referer': 'https://a.test/'},
        );
        expect(
          isMadeWhenAsked(StreamResult(url: behind, source: 'Server 1')),
          isMade,
          reason: url,
        );
      }
    });

    test('so can an HLS playlist, and one that the proxy holds', () {
      for (final url in [
        proxy.getProxyUrl('https://cdn.test/one/master.m3u8?key=1'),
        proxy.serveM3u8('#EXTM3U\n#EXT-X-VERSION:3\n'),
      ]) {
        expect(_of(url), isNull);
      }
    });

    test("a DASH playlist can't, nor can a torrent's file", () {
      for (final url in [
        'https://cdn.test/one/manifest.mpd?key=1',
        'https://site.test/get/one.torrent',
      ]) {
        expect(
          _of(proxy.getProxyUrl(url)),
          DownloadProblem.unsupported,
          reason: url,
        );
      }
    });
  });
}
