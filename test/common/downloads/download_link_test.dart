// Plan 5B (Task 5B-8; 5B-R5): what a row keeps of a download's link. Every
// address, token and cookie is made up.
import 'dart:convert' show jsonEncode;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult, closestFirst;
import 'package:sky_data/sky_data.dart' show DownloadLink;
import 'package:sky_downloads/sky_downloads.dart' show SiteRules, StreamWish;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/made_up_list.dart';
import 'package:skystream/common/downloads/side_files.dart' show WantedSubtitle;
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService, ProxyOptions;

const _secret = 'made-up-4711';
const _subtitle = WantedSubtitle(
  url: 'https://cdn.site.test/a.srt?k=$_secret',
  label: 'English',
  lang: 'en',
);

SavedLink? _of(
  StreamResult link, {
  Set<String> checkCookies = const {},
  int? bytes,
  bool isJustChosen = false,
}) => SavedLink.of(
  link,
  siteOf: (address) => address.host.split('.').skip(1).join('.'),
  checkCookies: checkCookies,
  bytes: bytes,
  subtitles: const [_subtitle],
  isJustChosen: isJustChosen,
);

final SavedLink _whole = _of(
  const StreamResult(
    url: ' https://cdn.site.test/film.mkv?token=$_secret ',
    source: 'Mirror 2',
    providerName: 'Made up',
    quality: 1080,
    bingeGroup: 'mirror-1080',
    headers: {'Referer': 'https://site.test/', 'Cookie': 'login=$_secret'},
  ),
  bytes: 700,
  isJustChosen: true,
)!;

void main() {
  test('it holds the address, the headers and where the link came from, and '
      'comes back from the row as it was', () {
    expect(_whole.address.host, 'cdn.site.test');
    expect(_whole.site, 'site.test');
    expect(_whole.headers.keys, ['Referer', 'Cookie']);
    expect(
      (_whole.provider, _whole.source, _whole.height, _whole.bytes),
      ('Made up', 'Mirror 2', 1080, 700),
    );
    expect(_whole.group, 'mirror-1080');
    expect(_whole.isJustChosen, isTrue);
    expect(_whole.subtitles, const [_subtitle]);

    final back = SavedLink.read(_whole.toLink());
    expect(back == _whole, isTrue);
    expect(back!.isJustChosen, isTrue);
    expect(back.copyWith(isJustChosen: false).isJustChosen, isFalse);
    expect(back.copyWith(subtitles: const []).subtitles, isEmpty);
    expect(_whole.toLink().holdsV2Task, isFalse);
  });

  test("the cookies of a bot check stay out, the site's own stay in", () {
    SavedLink withCookies(String cookies) => _of(
      StreamResult(
        url: 'https://cdn.site.test/a.mp4',
        source: '',
        headers: {'cookie': cookies, 'Accept': '*/*'},
      ),
      checkCookies: const {'cf_clearance', 'bm'},
    )!;
    expect(withCookies('login=1; cf_clearance=old==; bm=2').headers, {
      'cookie': 'login=1',
      'Accept': '*/*',
    });
    expect(withCookies('cf_clearance=old').headers, {'Accept': '*/*'});
  });

  group('behind our own proxy', () {
    final proxy = LocalProxyService.instance;
    setUp(proxy.startServer);
    tearDown(proxy.shutdown);

    SavedLink behind({
      Map<String, String> headers = const {},
      ProxyOptions? options,
      Map<String, String>? besides,
    }) => _of(
      StreamResult(
        url: proxy.getProxyUrl(
          'https://cdn.site.test/a.mp4',
          headers: headers,
          options: options,
        ),
        source: '',
        headers: besides,
      ),
    )!;

    test('it is the real address, and names the page that the proxy would', () {
      final plain = behind(headers: {'X-Key': _secret});
      expect(plain.address.host, 'cdn.site.test');
      expect(plain.headers, {
        'X-Key': _secret,
        'Referer': 'https://cdn.site.test/',
      });
      final told = ProxyOptions(referer: 'https://player.test/7');
      expect(behind(options: told).headers, {
        'Referer': 'https://player.test/7',
      });
      // What the extension says itself counts more.
      expect(
        behind(
          headers: {'referer': 'https://own.test/'},
          options: told,
        ).headers,
        {'referer': 'https://own.test/'},
      );
      expect(behind(besides: {'Referer': 'http://127.0.0.1:7/'}).headers, {
        'Referer': 'https://cdn.site.test/',
      });
    });

    test('it asks for HD where the proxy would', () {
      final hd = ProxyOptions(keepCookies: const ['hd', 'user']);
      expect(behind(options: hd).headers['Cookie'], 'hd=on');
      expect(
        behind(options: hd, headers: {'cookie': 'user=1'}).headers['Cookie'],
        'user=1; hd=on',
      );
      expect(
        behind(options: hd, headers: {'cookie': 'hd=on; user=1'}).headers,
        containsPair('cookie', 'hd=on; user=1'),
      );
    });
  });

  group('a stream', () {
    final proxy = LocalProxyService.instance;
    setUp(proxy.startServer);
    tearDown(proxy.shutdown);

    SavedLink of(
      StreamResult link, {
      bool isStream = true,
      StreamWish choice = const StreamWish(),
      Set<String> checkCookies = const {},
    }) => SavedLink.of(
      link,
      siteOf: (address) => address.host,
      isStream: isStream,
      choice: choice,
      checkCookies: checkCookies,
    )!;
    StreamResult behind({
      ProxyOptions? options,
      Map<String, String> headers = const {},
    }) => StreamResult(
      url: proxy.getProxyUrl(
        'https://cdn.site.test/main.m3u8',
        headers: headers,
        options: options,
      ),
      source: 'Server 720p',
    );

    test('says that it is one, and what to save of it, also after a '
        'restart', () {
      const plain = StreamResult(
        url: 'https://cdn.site.test/main.m3u8',
        source: 'Server 720p',
      );
      final link = of(
        plain,
        choice: const StreamWish(
          named: 1,
          atMost: 1080,
          room: 9000,
          languages: ['hi'],
          showsAtMost: {'av01': 0, 'hvc1': 720},
        ),
      );
      final back = SavedLink.read(link.toLink())!;
      expect(back == link, isTrue);
      expect(back.isStream, isTrue);
      expect(back.rules, isNull);
      expect(
        back.wish,
        const StreamWish(
          named: 720,
          atMost: 1080,
          room: 9000,
          languages: ['hi'],
          showsAtMost: {'av01': 0, 'hvc1': 720},
        ),
        reason: 'the height is that of this link',
      );
      expect(back.copyWith(isJustChosen: true).wish, link.wish);

      final film = of(plain, isStream: false);
      expect(film.isStream, isFalse);
      expect(film.copyWith(isStream: true).isStream, isTrue);
    });

    test('says what to choose of the next one: the same picture with a part '
        'there, else what there is room for now', () {
      const plain = StreamResult(
        url: 'https://cdn.site.test/main.m3u8',
        source: 'Server',
      );
      const wish = StreamWish(atMost: 2160, room: 9000, languages: ['hi']);
      final link = of(plain, choice: wish);
      expect(link.wishFor(hasPart: true, room: 5), wish);
      expect(link.wishFor(hasPart: true, room: 5, size: 5), wish);
      expect(link.wishFor(hasPart: false, room: 5), wish.within(5));
      // All of it has no room any more, and it would only fill the drive.
      expect(link.wishFor(hasPart: true, room: 5, size: 6), wish.within(5));
      // A film's part is worth nothing to a stream.
      final film = of(plain, choice: wish, isStream: false);
      expect(film.wishFor(hasPart: true, room: 5, size: 5), wish.within(5));
      // A stream's on Auto, where nothing of the device is known.
      final bare = of(plain);
      expect(bare.wishFor(hasPart: true, room: 5), const StreamWish());
      // One of v2's has never chosen.
      expect(of(plain, isStream: false).wishFor(hasPart: true), isNull);
    });

    test('keeps all of itself while its own subtitles are missing, or nobody '
        'knows them', () {
      const plain = StreamResult(
        url: 'https://cdn.site.test/main.m3u8?token=$_secret',
        source: 'Server',
      );
      const list = WantedSubtitle(
        url: 'https://cdn.site.test/en.m3u8',
        label: 'English',
        isList: true,
      );
      const file = WantedSubtitle(
        url: 'https://cdn.site.test/en.srt',
        label: 'English',
      );
      final link = of(plain);
      expect((link.knowsTracks, link.left == link), (false, true));
      final known = link.copyWith(knowsTracks: true);
      expect(SavedLink.read(known.toLink())!.knowsTracks, isTrue);
      expect(known.left, isNull);
      final waits = known.copyWith(subtitles: [list]);
      expect(waits.left == waits, isTrue);
      final other = known.copyWith(subtitles: [file]).left!;
      expect('${other.address}', 'https://cdn.site.test');
      expect(of(plain, isStream: false).left, isNull);
    });

    test('what an extension has said of its addresses comes along', () {
      final link = of(
        behind(
          options: ProxyOptions(
            keepCookies: ['hd', 'user', 'cf_clearance'],
            mirrorHosts: ['nm-cdn'],
          ),
        ),
        checkCookies: const {'cf_clearance'},
      );
      const rules = SiteRules(
        mirrors: ['nm-cdn'],
        cookies: {'hd', 'user'},
        hasOwnReferer: true,
      );
      expect(link.rules, rules);
      expect(link.copyWith(isStream: true).rules, rules);
      expect(SavedLink.read(link.toLink())!.rules, rules);
    });

    test('a page that the extension has named is that of every address', () {
      for (final link in [
        behind(options: ProxyOptions(referer: 'https://page.test/')),
        behind(headers: const {'referer': 'https://page.test/'}),
      ]) {
        expect(of(link).rules!.hasOwnReferer, isFalse);
        expect(of(link).headers.values, contains('https://page.test/'));
      }
    });

    test('one that an extension has written stands for its first address, and '
        'is nothing before it is read', () async {
      final link = StreamResult(
        url: proxy.serveM3u8(
          '#EXTM3U\n#EXTINF:4,\nhttps://cdn.site.test/1.ts?k=$_secret\n'
          '#EXT-X-ENDLIST\n',
        ),
        source: '',
        headers: const {'Referer': 'https://page.test/'},
      );
      String siteOf(Uri address) => address.host;
      expect(SavedLink.of(link, siteOf: siteOf), isNull);
      final kept = SavedLink.of(
        link,
        siteOf: siteOf,
        madeUp: await readMadeUp(link),
      )!;
      expect((kept.address.path, kept.site), ('/1.ts', 'cdn.site.test'));
      expect((kept.isStream, kept.rules), (true, null));
      expect(kept.headers, {'Referer': 'https://page.test/'});
    });

    test('damaged rules are none, and the rest stays', () {
      final data = of(behind()).toLink().data;
      final link = SavedLink.read(
        DownloadLink({...data, 'rules': 'x', 'wish': 3}),
      )!;
      expect((link.isStream, link.rules), (true, null));
      expect(link.wish, const StreamWish());
    });
  });

  test("a link that isn't a web address has nothing to keep", () {
    for (final url in ['magnet:?xt=1', 'file:///a.mp4', '', 'https:///a.mp4']) {
      expect(
        _of(StreamResult(url: url, source: '')),
        isNull,
        reason: url,
      );
    }
  });

  test("a damaged one is none, nor is a task of v2's", () {
    expect(SavedLink.read(null), isNull);
    for (final data in <Map<String, Object?>>[
      {},
      {
        'v2': {'task': 'x'},
        'address': 'https://a.test/1',
        'site': 'a.test',
      },
      {'address': 'https://a.test/1'},
      {'address': 7, 'site': 'a.test'},
      {'address': 'ftp://a.test/1', 'site': 'a.test'},
      {'address': 'https://a.test/1', 'site': 'a.test', 'headers': 'none'},
      {
        'address': 'https://a.test/1',
        'site': 'a.test',
        'headers': {'Referer': 1},
      },
    ]) {
      expect(SavedLink.read(DownloadLink(data)), isNull, reason: '$data');
    }
    // What is only good to have can be missing.
    final link = SavedLink.read(
      DownloadLink(const {
        'address': 'https://a.test/1',
        'site': 'a.test',
        'height': 'tall',
        'subtitles': [
          1,
          {'url': 'https://a.test/s.srt', 'label': 'Hindi'},
        ],
      }),
    )!;
    expect(link.height, isNull);
    expect(link.subtitles.single.label, 'Hindi');
  });

  test(
    'when the film is there, only what the missing subtitles need stays',
    () {
      final left = _whole.left!;
      expect('${left.address}', 'https://cdn.site.test');
      expect(left.headers, _whole.headers);
      expect(left.subtitles, const [_subtitle]);
      expect((left.source, left.group, left.bytes), (null, null, null));
      expect(SavedLink.read(left.toLink()) == left, isTrue);
      expect(_whole.copyWith(subtitles: const []).left, isNull);
    },
  );

  group('a pattern', () {
    const picked = StreamResult(
      url: 'https://cdn.site.test/film.mkv?token=$_secret',
      source: 'Server 1080p',
      providerName: 'Alpha',
      quality: 1080,
      headers: {'Cookie': _secret},
      bingeGroup: 'release-1',
    );
    final pattern = LinkPattern.of(picked);

    test('says what a link is like, and holds nothing of where it '
        'leads', () {
      expect(
        (pattern.provider, pattern.source, pattern.height, pattern.group),
        ('Alpha', 'Server 1080p', 1080, 'release-1'),
      );
      final kept = pattern.toLink();
      expect(jsonEncode(kept.data), isNot(contains(_secret)));
      expect(jsonEncode(kept.data), isNot(contains('site.test')));
      expect(LinkPattern.read(kept), pattern);
      expect(SavedLink.read(kept), isNull);
      expect('$pattern', 'LinkPattern(hidden)');
    });

    test('is read from a link too, and sorts others as that would', () {
      final saved = SavedLink.of(picked, siteOf: (it) => it.host)!;
      expect(LinkPattern.ofSaved(saved), pattern);
      final others = [
        for (final (name, height) in [('Beta', 1080), ('Alpha', 1080)])
          StreamResult(
            url: 'https://$name.test/a.mkv',
            source: 'x',
            providerName: name,
            quality: height,
          ),
      ];
      expect(
        closestFirst(others, playing: pattern.toStream()).first.providerName,
        'Alpha',
      );
    });

    test('of what is damaged is as good as empty, and a link, a task of '
        "v2's and nothing have none", () {
      expect(
        LinkPattern.read(
          DownloadLink(const {
            'like': {'provider': 7, 'height': 'tall', 'source': 'x'},
          }),
        ),
        const LinkPattern(source: 'x'),
      );
      for (final link in [
        null,
        _whole.toLink(),
        DownloadLink(const {'like': 'x'}),
        DownloadLink(const {
          'v2': {'task': 'x'},
          'like': <String, Object?>{},
        }),
      ]) {
        expect(LinkPattern.read(link), isNull);
      }
    });
  });

  group('made by debrid', () {
    const made = (magnet: 'magnet:?dn=$_secret', filename: 'a $_secret.mkv');
    const link = StreamResult(
      url: 'https://cdn.site.test/film.mkv',
      source: 'Series S01E01 Hindi',
      quality: 1080,
      madeFrom: made,
    );

    test('says from what, for as long as the link is needed', () {
      final saved = _of(link)!;
      expect(saved.madeFrom, made);
      final read = SavedLink.read(saved.toLink())!;
      expect(read.madeFrom, made);
      expect(read.copyWith(isStream: true).madeFrom, made);
      // The film is there, and a subtitle is not.
      expect(saved.left!.madeFrom, isNull);
      expect(jsonEncode(saved.left!.toLink().data), isNot(contains('magnet')));
      expect(_whole.toLink().data, isNot(contains('made')));
      expect('$saved $read', isNot(contains(_secret)));
      final bare = _of(
        link.copyWith(madeFrom: (magnet: made.magnet, filename: null)),
      )!;
      expect(SavedLink.read(bare.toLink())!.madeFrom, (
        magnet: made.magnet,
        filename: null,
      ));
    });

    test('and holds the torrent and the file, and nothing else of debrid', () {
      final data = _of(link)!.toLink().data;
      expect(data['made'], {'magnet': made.magnet, 'filename': made.filename});
      // `copyWith` can't take it away.
      final plain = _of(
        const StreamResult(
          url: 'https://cdn.site.test/film.mkv',
          source: 'Series S01E01 Hindi',
          quality: 1080,
        ),
      )!.toLink().data;
      expect(data.keys.toSet().difference(plain.keys.toSet()), {'made'});
      // What somebody else has put there isn't carried on.
      final read = SavedLink.read(
        DownloadLink({
          ...data,
          'made': {...data['made']! as Map, 'key': 'x', 'user': 'x'},
        }),
      )!;
      expect(read.toLink().data['made'], data['made']);
    });

    test('and damaged: it counts as any other link', () {
      final data = _of(link)!.toLink().data;
      for (final damaged in [
        'x',
        const {'magnet': 3},
        const {'magnet': '  '},
        const <String, Object?>{},
        const ['magnet'],
      ]) {
        final read = SavedLink.read(DownloadLink({...data, 'made': damaged}));
        expect(read!.madeFrom, isNull, reason: '$damaged');
        expect(read.address.path, '/film.mkv');
      }
    });

    test('a pattern says that, and which languages its release names', () {
      final like = LinkPattern.of(link);
      expect(like.isDebrid, isTrue);
      expect(like.languages, {'hindi'});
      expect(LinkPattern.read(like.toLink()), like);
      expect(jsonEncode(like.toLink().data), isNot(contains(_secret)));
      expect(LinkPattern.ofSaved(_of(link)!).isDebrid, isTrue);
      final plain = LinkPattern.of(link.copyWith(source: 'Hindi'));
      expect(plain, isNot(LinkPattern.ofSaved(_whole)));
      expect(LinkPattern.ofSaved(_whole).isDebrid, isFalse);
      expect(LinkPattern.ofSaved(_whole).toLink().data['like'], {
        'provider': 'Made up',
        'source': 'Mirror 2',
        'height': 1080,
        'group': 'mirror-1080',
      });
    });

    test('while it is fetched the row says since when and which torrent, and '
        'its link stays', () {
      const torrent = StreamResult(
        url: 'magnet:?dn=$_secret',
        source: 'Series S01E02 Hindi',
        providerName: 'Made up',
        quality: 1080,
        bingeGroup: 'group',
      );
      for (final row in [LinkPattern.of(link).toLink(), _of(link)!.toLink()]) {
        expect(DebridFetch.read(row), isNull);
        for (final it in [null, torrent]) {
          final waits = DebridFetch.on(
            row,
            DebridFetch(sinceMs: 7, torrent: it),
          );
          final read = DebridFetch.read(waits)!;
          expect(read.sinceMs, 7);
          expect(read.torrent?.url, it?.url);
          expect(read.torrent?.bingeGroup, it?.bingeGroup);
          expect('$read $waits', isNot(contains(_secret)));
          expect(
            SavedLink.read(waits)?.madeFrom,
            SavedLink.read(row)?.madeFrom,
          );
          expect(LinkPattern.read(waits), LinkPattern.read(row));
          expect(DebridFetch.on(waits, null), row);
        }
      }
      // Only one that the person has picked outlives a new day.
      const found = DebridFetch(sinceMs: 7, torrent: torrent);
      expect(found.begunAnew(sinceMs: 9), isNull);
      final picked = DebridFetch.read(
        DebridFetch.on(
          LinkPattern.of(torrent).toLink(),
          const DebridFetch(sinceMs: 7, torrent: torrent, isChosen: true),
        ),
      )!;
      final next = picked.begunAnew(sinceMs: 9)!;
      expect((picked.isChosen, next.isChosen, next.sinceMs), (true, true, 9));
      expect(next.torrent!.url, torrent.url);
      expect(LinkPattern.of(torrent).isDebrid, isTrue);
      expect(DebridFetch.read(null), isNull);
      expect(DebridFetch.read(DownloadLink(const {'fetched': 'x'})), isNull);
      expect(
        DebridFetch.read(
          DownloadLink(const {
            'fetched': {'since': 'x'},
          }),
        ),
        isNull,
      );
    });
  });

  test('no text of it shows the link', () {
    expect(jsonEncode(_whole.toLink().data).contains(_secret), isTrue);
    for (final text in ['$_whole', '${_whole.toLink()}', '${_whole.left}']) {
      expect(text.contains(_secret), isFalse);
      expect(text.contains('site.test'), isFalse);
    }
  });
}
