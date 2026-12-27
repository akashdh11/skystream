import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DrmKind, StreamResult, SubtitleFile;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/domain/playback_source_mapping.dart';

const _ua = {'User-Agent': 'UA'};

StreamResult _stream(
  String url, {
  Map<String, String> headers = _ua,
  String? mediaType,
  String? licence,
  DrmKind? kind,
  String? handle,
  List<SubtitleFile>? subtitles,
}) => StreamResult(
  url: url,
  source: 'S',
  headers: headers,
  mediaType: mediaType,
  licenseUrl: licence,
  drmKind: kind,
  interceptorHandle: handle,
  subtitles: subtitles,
);

RemoteSource _remote(
  StreamResult stream, {
  Map<String, String> headers = _ua,
  Map<String, String> clearKeys = const {},
  bool? live,
}) =>
    toPlaybackSource(
          stream,
          headers: headers,
          playableUrl: stream.url,
          clearKeys: clearKeys,
          isLive: live,
        )!
        as RemoteSource;

void main() {
  group('addressOf', () {
    for (final windows in [false, true]) {
      final platform = windows ? 'on Windows' : 'elsewhere';
      String? of(String raw) =>
          addressOf(raw, windowsPaths: windows)?.toString();

      test('links and files keep their address, $platform', () {
        for (final (raw, address) in [
          (' https://a.example/x.vtt?t=1 ', 'https://a.example/x.vtt?t=1'),
          ('magnet:?xt=urn:btih:abc', 'magnet:?xt=urn:btih:abc'),
          ('rtmp://a.example/live', 'rtmp://a.example/live'),
          ('content://media/1', 'content://media/1'),
          ('file:///sdcard/a.mkv', 'file:///sdcard/a.mkv'),
          ('/sdcard/Film #1.mkv', 'file:///sdcard/Film%20%231.mkv'),
          if (windows) ...[
            (r'C:\v\a.mkv', 'file:///C:/v/a.mkv'),
            ('C:/v/a.mkv', 'file:///C:/v/a.mkv'),
            // How Windows writes a long path.
            (r'\\?\C:\v\a.mkv', 'file:///C:/v/a.mkv'),
          ],
        ]) {
          expect(of(raw), address, reason: raw);
        }
      });

      test('a link keeps its escapes as its site wrote them, $platform', () {
        for (final raw in [
          'https://a.example/%7eme/f%2fx.m3u8?acl=%2fv%2f*~hmac=0a',
          '//a.example/x.m3u8?acl=%2f*',
        ]) {
          expect(of(raw), raw.startsWith('//') ? 'https:$raw' : raw);
        }
      });

      test('a link that lost its scheme is https, $platform', () {
        expect(of('//a.example/x.vtt'), 'https://a.example/x.vtt');
        expect(of(' //a.example:8443/x?t=1 '), 'https://a.example:8443/x?t=1');
        for (final raw in [
          '//',
          '///x',
          '///sdcard/a.mkv',
          r'//\a.example/x',
        ]) {
          expect(of(raw), isNull, reason: raw);
        }
      });

      // Windows signs in to the machine such a file is on.
      test('a file on another machine is no address, $platform', () {
        for (final raw in [
          'file://host/share/x.vtt',
          'FILE://HOST/share/x.vtt',
          'file:////host/share/x.vtt',
          'file://///host/share/x.vtt',
          'file:///.//host/share/x.vtt',
          r'file:\\host\share\x.vtt',
          r'file:///\\host\share\x.vtt',
          // An engine may decode a path before it opens it.
          'file:///%5C%5Chost/share/x.vtt',
          'file:///%5c%2fhost/share/x.vtt',
          'file:///%2Fhost/share/x.vtt',
          r'\\host\share\x.vtt',
          r'\\?\UNC\host\share\x.vtt',
          r'/\host\share\x.vtt',
        ]) {
          expect(of(raw), isNull, reason: raw);
        }
      });
    }

    // Windows signs in to that machine as well. Elsewhere it is an address like
    // any other, and so is one the person typed.
    test('nor, on Windows, is what an engine may open as a file on another '
        'machine', () {
      for (final raw in [
        'smb://host/share/x.mkv',
        'SMB://HOST/share/x.mkv',
        ' smb://host/share/x.mkv ',
        r'smb:\\host\share\x.mkv',
        'smb:/host/share/x.mkv',
        'smb:host/share/x.mkv',
        'smb:////host/share/x.mkv',
        'smb://me@host:445/share/x.mkv',
        // Its other names for a path.
        for (final name in [
          'any',
          'avio',
          'stream',
          'dir',
          'directory',
          'dvd',
          'dvdnav',
          'dvdread',
          'dvdsimple',
          'bluray',
          'dcp',
          'vcd',
          'svcd',
          'cdda',
          'cddasimple',
          'vdr',
        ])
          '$name://host/share/x.mkv',
      ]) {
        final address = Uri.parse(raw.trim());
        expect(addressOf(raw, windowsPaths: true), isNull, reason: raw);
        expect(addressOf(raw, windowsPaths: false), address, reason: raw);
        expect(
          addressOf(raw, windowsPaths: true, typed: true),
          address,
          reason: raw,
        );
      }
      // Typed or not, this one stays none.
      expect(
        addressOf('file://host/share/x', windowsPaths: true, typed: true),
        isNull,
      );
    });

    // The person chose the folder for their downloads themself.
    test("but the app's own file is one there, on Windows", () {
      for (final (raw, address) in [
        (r'\\nas\films\Film #1.mkv', 'file://nas/films/Film%20%231.mkv'),
        (r'\\10.0.0.2\films\a.mkv', 'file://10.0.0.2/films/a.mkv'),
        (r'\\?\UNC\nas\films\a.mkv', 'file://nas/films/a.mkv'),
        // On this one, as without the word.
        (r'\\?\C:\films\a.mkv', 'file:///C:/films/a.mkv'),
        (r'C:\films\a.mkv', 'file:///C:/films/a.mkv'),
      ]) {
        final uri = addressOf(raw, windowsPaths: true, own: true);
        expect(uri, Uri.parse(address), reason: raw);
      }
      // As the engine opens it.
      expect(
        addressOf(
          r'\\nas\films\Film #1.mkv',
          windowsPaths: true,
          own: true,
        )!.toFilePath(windows: true),
        r'\\nas\films\Film #1.mkv',
      );
    });

    test('and only a path that starts with a machine is on another one', () {
      for (final (raw, shared) in [
        (r'\\nas\films\a.mkv', true),
        (r'\\?\UNC\nas\films\a.mkv', true),
        (r'\\?\C:\films\a.mkv', false),
        (r'C:\films\a.mkv', false),
        ('C:/films/a.mkv', false),
        ('/films/a.mkv', false),
        ('https://a.example/a.mkv', false),
      ]) {
        expect(isShared(raw), shared, reason: raw);
      }
    });

    test('and only as the app writes one down', () {
      for (final raw in [
        'file://nas/films/a.mkv',
        'smb://nas/films/a.mkv',
        r'/\nas\films\a.mkv',
        r'\\nas\films\a:b.mkv',
        r'\\?\Volume{1}\a.mkv',
      ]) {
        final uri = addressOf(raw, windowsPaths: true, own: true);
        expect(uri, isNull, reason: raw);
      }
      expect(
        addressOf(r'\\nas\films\a.mkv', windowsPaths: false, own: true),
        isNull,
      );
    });

    test('nor is a path that Windows cannot have', () {
      for (final raw in ['/subs/en.vtt?x=1', r'C:\a|b.vtt', r'/\host:8443/x']) {
        expect(addressOf(raw, windowsPaths: true), isNull, reason: raw);
      }
      expect(
        addressOf('/subs/en.vtt?x=1', windowsPaths: false),
        Uri.parse('file:///subs/en.vtt%3Fx=1'),
      );
    });

    test('nor is a word, or nothing', () {
      for (final raw in [
        '',
        '  ',
        'no scheme here',
        'subs/en.vtt',
        'smb/ts://host/share/x.ts',
      ]) {
        expect(addressOf(raw, windowsPaths: true), isNull, reason: raw);
      }
    });
  });

  group('mediaTypeOf', () {
    MediaType of(
      String url, {
      String? declared,
      String? contentType,
      bool clearKey = false,
    }) => mediaTypeOf(
      declared: declared,
      uri: Uri.parse(url),
      contentType: contentType,
      clearKey: clearKey,
    );

    test('an extension that says HLS or DASH wins over the address', () {
      expect(of('https://a/x.m3u8', declared: 'dash'), MediaType.dash);
      expect(of('https://a/x.mpd', declared: 'hls'), MediaType.hls);
      expect(of('https://a/x', declared: 'hls', clearKey: true), MediaType.hls);
    });

    // CloudStream says it of every link whose extension named no type. VIDEO is
    // its own word for it.
    test(
      'one that says progressive overrules neither a key nor the address',
      () {
        for (final word in ['progressive', 'VIDEO']) {
          MediaType said(String url, {bool clearKey = false}) =>
              of(url, declared: word, clearKey: clearKey);
          expect(said('https://a/play?file=x.m3u8'), MediaType.hls);
          expect(said('https://a/x.mpd'), MediaType.dash);
          expect(said('https://a/x.m3u8?d=y.mpd'), MediaType.hls);
          expect(said('https://a/x', clearKey: true), MediaType.dash);
          expect(said('https://a/x'), MediaType.progressive);
        }
      },
    );

    test('a word that is none of the three says nothing', () {
      expect(of('https://a/x.m3u8', declared: 'nonsense'), MediaType.hls);
    });

    test(
      "the path's ending wins over what the query holds, and over a key",
      () {
        // A proxy that turns a DASH stream into HLS names both.
        expect(
          of('https://proxy.example/manifest.m3u8?d=https%3A%2F%2Fa%2Fx.mpd'),
          MediaType.hls,
        );
        expect(of('https://a/x.mpd?next=y.m3u8'), MediaType.dash);
        expect(of('https://a/x.m3u8', clearKey: true), MediaType.hls);
      },
    );

    test('with no such ending: a key means DASH, then the query decides, then '
        'the content type', () {
      expect(of('https://a/x', clearKey: true), MediaType.dash);
      expect(of('https://a/x?file=y.m3u8', clearKey: true), MediaType.dash);
      expect(
        of('http://127.0.0.1:9/proxy?url=https%3A%2F%2Fa%2Fx.mpd'),
        MediaType.dash,
      );
      expect(of('https://a/play?file=x.m3u8'), MediaType.hls);
      expect(of('https://a/play?a=x.m3u8&b=x.mpd'), MediaType.dash);
      expect(
        of('https://a/play', contentType: 'application/dash+xml'),
        MediaType.dash,
      );
      expect(of('https://a/film.mkv'), MediaType.progressive);
    });
  });

  test(
    'a link keeps its address, its headers, cookie included, and its type',
    () {
      const headers = {
        'User-Agent': 'UA',
        'Referer': 'https://a.example/',
        'Cookie': 'sid=1; t=2',
      };
      final source = _remote(
        _stream('https://a.example/live.m3u8'),
        headers: headers,
        live: true,
      );
      expect(source.uri, Uri.parse('https://a.example/live.m3u8'));
      expect(source.headers, headers);
      expect(source.mediaType, MediaType.hls);
      expect(source.isLiveHint, isTrue);
      expect(source.drm, DrmScheme.none);
    },
  );

  test('a DASH link with no .mpd in its address is DASH when the extension '
      'says so', () {
    const url = 'https://a.example/manifest';
    expect(_remote(_stream(url, mediaType: 'dash')).mediaType, MediaType.dash);
    expect(_remote(_stream(url)).mediaType, MediaType.progressive);
  });

  test('ClearKey keys go along, and make the source ClearKey and DASH', () {
    final keys = {'1a' * 16: 'a1' * 16, '2b' * 16: 'b2' * 16};
    final source = _remote(_stream('https://a.example/x'), clearKeys: keys);
    expect(source.drm, DrmScheme.clearKey);
    expect(source.clearKeys, keys);
    expect(source.mediaType, MediaType.dash);
    expect(source.licenseUri, isNull);
  });

  test('a Widevine licence address goes along, with the headers for it', () {
    final link = _stream(
      'https://a.example/m.mpd',
      licence: ' https://lic.example/Widevine/get ',
    );
    final source = _remote(link);
    expect(source.drm, DrmScheme.widevine);
    expect(source.licenseUri, Uri.parse('https://lic.example/Widevine/get'));
    expect(source.licenseHeaders, _ua);

    // With its keys in hand nobody has to ask for a licence.
    final keyed = _remote(link, clearKeys: {'1a' * 16: 'a1' * 16});
    expect(keyed.drm, DrmScheme.clearKey);
    expect(keyed.licenseUri, isNull);
    expect(keyed.licenseHeaders, isEmpty);
  });

  test('a link that says Widevine is Widevine, whatever its address says, and '
      'without a licence server too', () {
    const film = 'https://a.example/m.mpd';
    const plain = 'https://lic.example/get';
    final named = _remote(
      _stream(film, licence: plain, kind: DrmKind.widevine),
    );
    expect(named.drm, DrmScheme.widevine);
    expect(named.licenseUri, Uri.parse(plain));
    expect(named.licenseHeaders, _ua);

    // Its manifest may name the server.
    final alone = _remote(_stream(film, kind: DrmKind.widevine));
    expect(alone.drm, DrmScheme.widevine);
    expect(alone.licenseUri, isNull);
    expect(alone.licenseHeaders, isEmpty);

    for (final kind in [null, DrmKind.playready, DrmKind.clearKey]) {
      final other = _remote(_stream(film, licence: plain, kind: kind));
      expect(other.drm, DrmScheme.none, reason: '$kind');
      expect(other.licenseUri, isNull, reason: '$kind');
    }
  });

  // A bare scheme name says Widevine too, and names no server.
  test('a licence address is a web address, or there is none', () {
    for (final (licence, address) in [
      ('http://lic.example/widevine', 'http://lic.example/widevine'),
      ('//lic.example/widevine', 'https://lic.example/widevine'),
      ('com.widevine.alpha', null),
      ('ftp://lic.example/widevine', null),
      ('file:///sdcard/widevine', null),
      ('/widevine', null),
      ('https:///widevine', null),
    ]) {
      final source = _remote(
        _stream('https://a.example/m.mpd', licence: licence),
      );
      expect(source.drm, DrmScheme.widevine, reason: licence);
      expect(source.licenseUri?.toString(), address, reason: licence);
      expect(
        source.licenseHeaders,
        address == null ? isEmpty : _ua,
        reason: licence,
      );
    }
  });

  test("what signs in to the video's site goes to a licence server, but to no "
      'subtitles on another site', () {
    const headers = {
      'User-Agent': 'UA',
      'Referer': 'https://a.example/',
      'Cookie': 'sid=1',
      'Authorization': 'Basic x',
    };
    final source = _remote(
      _stream(
        'https://a.example/m.mpd',
        headers: headers,
        licence: 'https://lic.example/widevine',
        subtitles: [
          SubtitleFile(url: 'https://a.example/en.vtt', label: 'Here'),
          SubtitleFile(url: 'https://b.example/en.vtt', label: 'Elsewhere'),
        ],
      ),
      headers: headers,
    );
    expect(source.headers, headers);
    expect(source.licenseHeaders, headers);
    final [here, elsewhere] = source.subtitles;
    expect(here.headers, headers);
    expect(elsewhere.headers, {
      'User-Agent': 'UA',
      'Referer': 'https://a.example/',
    });
  });

  test("an extension's interceptor goes along", () {
    final link = _stream('https://a.example/x.mp4', handle: 'cs3:42');
    expect(_remote(link).interceptorHandle, 'cs3:42');
  });

  test('subtitle files go along with every kind of source, and the headers '
      'with those that are fetched', () {
    final files = [
      SubtitleFile(
        url: 'https://a.example/en.srt',
        label: 'English',
        lang: 'en',
      ),
      SubtitleFile(url: '/storage/sub.srt', label: 'Local'),
      SubtitleFile(url: 'not a url', label: 'Broken'),
    ];
    for (final (url, torrent) in [
      ('https://a.example/x.mp4', false),
      ('http://127.0.0.1:8090/stream?link=abc&index=1&play', true),
      ('/sdcard/a.mkv', false),
    ]) {
      final source = toPlaybackSource(
        _stream(url, subtitles: files),
        headers: _ua,
        playableUrl: url,
        torrent: torrent,
      )!;
      final [english, local] = source.subtitles;
      expect(english.uri, Uri.parse('https://a.example/en.srt'));
      expect(english.language, 'en');
      expect(english.label, 'English');
      expect(english.headers, _ua);
      expect(local.uri, Uri.parse('file:///storage/sub.srt'));
      expect(local.language, isNull);
      expect(local.headers, isEmpty);
    }
  });

  test('a torrent is the address TorrServer serves', () {
    const served = 'http://127.0.0.1:8090/stream?link=abc&index=1&play';
    expect(
      toPlaybackSource(
        _stream('magnet:?xt=urn:btih:abc'),
        headers: _ua,
        playableUrl: served,
        torrent: true,
      ),
      TorrentSource(Uri.parse(served)),
    );
  });

  test('a file on the device is a local source', () {
    PlaybackSource? local(String url, {bool windowsPaths = false}) =>
        toPlaybackSource(
          _stream(url),
          headers: _ua,
          playableUrl: url,
          windowsPaths: windowsPaths,
        );
    expect(
      local('/sdcard/Film #1.mkv'),
      LocalSource(Uri.parse('file:///sdcard/Film%20%231.mkv')),
    );
    expect(local('file:///a.mkv'), LocalSource(Uri.parse('file:///a.mkv')));
    expect(
      local('content://media/1'),
      LocalSource(Uri.parse('content://media/1')),
    );
    expect(
      local(r'C:\v\a.mkv', windowsPaths: true),
      LocalSource(Uri.parse('file:///C:/v/a.mkv')),
    );
  });

  test('a share on the network plays on Windows for who typed it', () {
    const url = 'smb://nas/films/a.mkv';
    PlaybackSource? source({required bool typed}) => toPlaybackSource(
      _stream(url),
      headers: _ua,
      playableUrl: url,
      windowsPaths: true,
      typed: typed,
    );
    expect(source(typed: false), isNull);
    expect((source(typed: true)! as RemoteSource).uri, Uri.parse(url));
  });

  test("the app's own copy plays from another machine on Windows, with the "
      'subtitles saved beside it, and no other file there does', () {
    const film = r'\\nas\films\a.mkv';
    const lines = r'\\nas\films\a.en.srt';
    PlaybackSource? source(Set<String> own) => toPlaybackSource(
      _stream(
        film,
        subtitles: [
          SubtitleFile(url: lines, label: 'English'),
          SubtitleFile(url: r'\\other\share\b.srt', label: 'Other'),
        ],
      ),
      headers: _ua,
      playableUrl: film,
      windowsPaths: true,
      ownFiles: own,
    );
    final played = source({film, lines})! as LocalSource;
    expect(played.uri, Uri.parse('file://nas/films/a.mkv'));
    expect(played.subtitles.map((file) => file.uri), [
      Uri.parse('file://nas/films/a.en.srt'),
    ]);
    expect(source({film})!.subtitles, isEmpty);
    expect(source({lines}), isNull);
    expect(source({r'\\nas\films'}), isNull);
  });

  // The server a licence is asked of is an extension's word, whatever plays.
  test("the licence's address is never the app's own", () {
    const film = 'https://a.example/a.mpd';
    const server = r'\\nas\films\a.mkv';
    final source = toPlaybackSource(
      _stream(film, licence: server, kind: DrmKind.widevine),
      headers: _ua,
      playableUrl: film,
      windowsPaths: true,
      ownFiles: {server},
    );
    expect((source! as RemoteSource).licenseUri, isNull);
  });

  test('a path Windows cannot have costs that file, not the video', () {
    const url = r'https://nas.example/play?file=D:\v\a.mkv';
    final source = toPlaybackSource(
      _stream(
        url,
        subtitles: [
          // A link its extension left without a host.
          SubtitleFile(url: '/subs/en.vtt?x=1', label: 'English'),
          SubtitleFile(url: r'C:\subs\a.srt', label: 'Local'),
        ],
      ),
      headers: _ua,
      playableUrl: url,
      windowsPaths: true,
    );
    expect(
      (source! as RemoteSource).uri,
      Uri.parse('https://nas.example/play?file=D:%5Cv%5Ca.mkv'),
    );
    expect(source.subtitles.single.uri, Uri.parse('file:///C:/subs/a.srt'));
  });

  test("one of the app's own loopback addresses stays as it is", () {
    const facade = 'http://127.0.0.1:41000/proxy?url=https%3A%2F%2Fa.example';
    final source = _remote(
      _stream(facade),
      headers: const {'User-Agent': 'UA', 'Cookie': 'a=1'},
    );
    expect(source.uri, Uri.parse(facade));
    // No proxy goes in front of it, not even for an engine that sends no
    // header at all.
    expect(
      deliveryFor(source, const EngineCapabilities(name: 'bare', hls: true)),
      const Direct(),
    );
  });

  test('an address nothing can open gives no source', () {
    for (final url in ['', '  ', 'no scheme here']) {
      for (final torrent in [false, true]) {
        expect(
          toPlaybackSource(
            _stream(url),
            headers: _ua,
            playableUrl: url,
            torrent: torrent,
          ),
          isNull,
        );
      }
    }
  });
}
