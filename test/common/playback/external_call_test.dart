// Plan 4E (Task 4E-11a; 4E-R12): what another maker's player is given to start
// with, letter by letter, for each player on each system it exists for. What
// v2's two suites said of it, which went with its service, is said again here.
import 'dart:io' show File;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_players.dart';

const _android = TargetPlatform.android;
const _iOS = TargetPlatform.iOS;
const _macOS = TargetPlatform.macOS;
const _windows = TargetPlatform.windows;
const _linux = TargetPlatform.linux;

const _link = 'https://cdn.test/a/film.m3u8?t=1&n=2';
const _title = 'Glass Harbor · S1 E4';
const _at = Duration(minutes: 90);
const _headers = {
  'User-Agent': 'Mozilla/5.0',
  'Referer': 'https://origin.test/',
  'Cookie': 'a=1; b=2',
};

ExternalStart _start(TargetPlatform platform, String id) =>
    externalPlayerById(id)!.starts[platform]!;

/// Every player with each of its starts.
final _everyStart = [
  for (final player in kExternalPlayers)
    for (final MapEntry(key: platform, value: start) in player.starts.entries)
      (name: '${player.id} on ${platform.name}', start: start),
];

/// A call with all it holds, since its own text names the player alone.
Object? _spelled(ExternalCall? call) => switch (call) {
  null => null,
  AndroidIntentCall(:final package, :final address, :final extras) => {
    'package': package,
    'address': address,
    ...extras,
  },
  IosAddressCall(:final address) => address,
  IosOpenInCall(:final path, :final scheme) => 'open in $scheme: $path',
  MacOpenCall(:final app, :final address) => ['open', '-a', app, address],
  CommandCall(:final command, :final arguments) => [command, ...arguments],
};

/// What the player [id] of [platform] is given.
Object? _given(
  TargetPlatform platform,
  String id, {
  String address = _link,
  String? title,
  Duration? at,
  Map<String, String> headers = const {},
}) => _spelled(
  externalCallOf(
    _start(platform, id),
    ExternalVideo(address: address, title: title, at: at, headers: headers),
  ),
);

/// What every player of [platform] is given, by its id.
Map<String, Object?> _all(
  TargetPlatform platform, {
  String address = _link,
  String? title,
  Duration? at,
  Map<String, String> headers = const {},
}) => {
  for (final player in externalPlayersOn(platform))
    player.id: _given(
      platform,
      player.id,
      address: address,
      title: title,
      at: at,
      headers: headers,
    ),
};

Map<String, Object?> _everything(TargetPlatform platform) =>
    _all(platform, title: _title, at: _at, headers: _headers);

void main() {
  group('the exact call', () {
    const packages = {
      'vlc': 'org.videolan.vlc',
      'mx_player': 'com.mxtech.videoplayer.ad',
      'mx_player_pro': 'com.mxtech.videoplayer.pro',
      'just_player': 'com.brouken.player',
      'mpv_android': 'is.xyz.mpv',
      'mpvex': 'app.marlboroadvance.mpvex',
      'web_video_cast': 'com.instantbits.cast.webvideo',
      'web_video_cast_premium': 'com.instantbits.cast.webvideo.premium',
      'movento': 'com.apexsolutionslab.movento',
    };

    test('on Android: the title twice, the headers in all three forms, and the '
        'place for the six that read it', () {
      const goOn = {
        'vlc',
        'mx_player',
        'mx_player_pro',
        'just_player',
        'mpv_android',
        'movento',
      };
      expect(_everything(_android), {
        for (final MapEntry(key: id, value: package) in packages.entries)
          id: {
            'package': package,
            'address': _link,
            'title': 'Glass Harbor · S1 E4',
            'android.intent.extra.TITLE': 'Glass Harbor · S1 E4',
            if (goOn.contains(id)) 'position': 5400000,
            // MX Player's own form: a name, its value, a name, its value.
            'headers': [
              'User-Agent',
              'Mozilla/5.0',
              'Referer',
              'https://origin.test/',
              'Cookie',
              'a=1; b=2',
            ],
            'android.media.intent.extra.HTTP_HEADERS': {
              'User-Agent': 'Mozilla/5.0',
              'Referer': 'https://origin.test/',
              'Cookie': 'a=1; b=2',
            },
            'android.media.intent.extra.HTTP_HEADERS_ARRAY': [
              'User-Agent: Mozilla/5.0',
              'Referer: https://origin.test/',
              'Cookie: a=1; b=2',
            ],
          },
      });
    });

    test('on an iPhone: the address inside the player\'s own, with the place '
        'and the title for Infuse and Movento', () {
      expect(_everything(_iOS), {
        'vlc':
            'vlc-x-callback://x-callback-url/stream'
            '?url=https%3A%2F%2Fcdn.test%2Fa%2Ffilm.m3u8%3Ft%3D1%26n%3D2',
        'infuse':
            'infuse://x-callback-url/play'
            '?url=https%3A%2F%2Fcdn.test%2Fa%2Ffilm.m3u8%3Ft%3D1%26n%3D2'
            '&position=5400'
            '&filename=Glass%20Harbor%20%C2%B7%20S1%20E4',
        'movento':
            'movento://x-callback-url/play'
            '?url=https%3A%2F%2Fcdn.test%2Fa%2Ffilm.m3u8%3Ft%3D1%26n%3D2'
            '&position=5400'
            '&title=Glass%20Harbor%20%C2%B7%20S1%20E4',
        'nplayer': 'nplayer-https://cdn.test/a/film.m3u8?t=1&n=2',
      });
    });

    test('on a Mac: the address alone for an app, everything for mpv', () {
      expect(_everything(_macOS), {
        'vlc': ['open', '-a', 'VLC', _link],
        'mpv': [
          'mpv',
          '--start=5400',
          '--force-media-title=Glass Harbor · S1 E4',
          '--user-agent=Mozilla/5.0',
          '--referrer=https://origin.test/',
          '--http-header-fields-append=Cookie: a=1; b=2',
          '--',
          _link,
        ],
        'iina': ['open', '-a', 'IINA', _link],
      });
    });

    test('on Windows and Linux: options for VLC and mpv, the address alone for '
        'the others', () {
      const vlc = [
        'vlc',
        '--start-time=5400',
        '--meta-title=Glass Harbor · S1 E4',
        '--http-user-agent=Mozilla/5.0',
        '--http-referrer=https://origin.test/',
        _link,
      ];
      const mpv = [
        'mpv',
        '--start=5400',
        '--force-media-title=Glass Harbor · S1 E4',
        '--user-agent=Mozilla/5.0',
        '--referrer=https://origin.test/',
        '--http-header-fields-append=Cookie: a=1; b=2',
        '--',
        _link,
      ];
      expect(_everything(_windows), {
        'vlc': vlc,
        'mpv': mpv,
        'potplayer': ['PotPlayerMini64', _link],
        'mpc_hc': ['mpc-hc64', _link],
        'mpc_be': ['mpc-be64', _link],
      });
      expect(_everything(_linux), {
        'vlc': vlc,
        'mpv': mpv,
        'celluloid': ['celluloid', _link],
      });
    });

    test('for an address alone', () {
      expect(_all(_android), {
        for (final MapEntry(key: id, value: package) in packages.entries)
          id: {'package': package, 'address': _link},
      });
      expect(_all(_iOS), {
        'vlc':
            'vlc-x-callback://x-callback-url/stream'
            '?url=https%3A%2F%2Fcdn.test%2Fa%2Ffilm.m3u8%3Ft%3D1%26n%3D2',
        'infuse':
            'infuse://x-callback-url/play'
            '?url=https%3A%2F%2Fcdn.test%2Fa%2Ffilm.m3u8%3Ft%3D1%26n%3D2',
        'movento':
            'movento://x-callback-url/play'
            '?url=https%3A%2F%2Fcdn.test%2Fa%2Ffilm.m3u8%3Ft%3D1%26n%3D2',
        'nplayer': 'nplayer-https://cdn.test/a/film.m3u8?t=1&n=2',
      });
      expect(_all(_macOS), {
        'vlc': ['open', '-a', 'VLC', _link],
        'mpv': ['mpv', '--', _link],
        'iina': ['open', '-a', 'IINA', _link],
      });
      expect(_all(_windows), {
        'vlc': ['vlc', _link],
        'mpv': ['mpv', '--', _link],
        'potplayer': ['PotPlayerMini64', _link],
        'mpc_hc': ['mpc-hc64', _link],
        'mpc_be': ['mpc-be64', _link],
      });
      expect(_all(_linux), {
        'vlc': ['vlc', _link],
        'mpv': ['mpv', '--', _link],
        'celluloid': ['celluloid', _link],
      });
    });

    test('says where a command is when the PATH does not know it', () {
      List<String> paths(TargetPlatform platform, String id) =>
          (externalCallOf(
                    _start(platform, id),
                    const ExternalVideo(address: _link),
                  )!
                  as CommandCall)
              .paths;
      expect(paths(_macOS, 'mpv'), [
        '/opt/homebrew/bin/mpv',
        '/usr/local/bin/mpv',
        '/Applications/mpv.app/Contents/MacOS/mpv',
      ]);
      expect(paths(_windows, 'mpc_be'), [
        r'C:\Program Files\MPC-BE x64\mpc-be64.exe',
      ]);
      expect(paths(_linux, 'mpv'), isEmpty);
    });
  });

  group('an address', () {
    // Each arrives whole. What an iPhone opens is an address itself, so there
    // the link is encoded, and the player gets it back as it was.
    const addresses = {
      'a quote': 'https://cdn.test/a"b\'c.mp4',
      'an ampersand': 'https://cdn.test/a.mp4?a=1&b=2&url=x',
      'a percent sign': 'https://cdn.test/100%.mp4',
      'an encoded slash': 'https://cdn.test/a%2Fb.mp4?sig=x%2Fy%3D',
      'an encoded letter': 'https://cdn.test/%41.mp4',
      'a fragment': 'https://cdn.test/a.mp4#t=10',
      'a space': 'https://cdn.test/a b.mp4',
      'a line break': 'https://cdn.test/a\nb.mp4',
      'a comma': 'https://cdn.test/a,b.mp4',
      'Hindi letters': 'https://cdn.test/चलचित्र.mp4',
      'what a shell would run': r'https://cdn.test/$(id)`id`|id;id&&id%PATH%',
    };
    for (final MapEntry(key: what, value: address) in addresses.entries) {
      test('with $what arrives whole', () {
        for (final id in ['vlc', 'web_video_cast']) {
          expect(_given(_android, id, address: address), {
            'package': (_start(_android, id) as AndroidStart).package,
            'address': address,
          });
        }
        for (final id in ['vlc', 'infuse', 'movento']) {
          final given = Uri.parse(
            _given(_iOS, id, address: address)! as String,
          );
          expect(given.queryParameters, {'url': address}, reason: id);
          expect(given.hasFragment, isFalse, reason: id);
        }
        expect(_given(_iOS, 'nplayer', address: address), 'nplayer-$address');
        expect(_given(_macOS, 'iina', address: address), [
          'open',
          '-a',
          'IINA',
          address,
        ]);
        expect(_given(_windows, 'vlc', address: address), ['vlc', address]);
        expect(_given(_linux, 'mpv', address: address), ['mpv', '--', address]);
      });
    }

    test('is trimmed, and its scheme is written small, as Android compares '
        'it', () {
      expect(_given(_linux, 'vlc', address: ' \n$_link\t '), ['vlc', _link]);
      expect(_given(_android, 'vlc', address: 'HTTPS://CDN.test/A.mp4'), {
        'package': 'org.videolan.vlc',
        'address': 'https://CDN.test/A.mp4',
      });
      expect(
        _given(_iOS, 'nplayer', address: 'HTTP://cdn.test/a.mp4'),
        'nplayer-http://cdn.test/a.mp4',
      );
    });

    test('may have any scheme that plays, but nPlayer has no address of its '
        'own for one that is not http(s)', () {
      for (final scheme in [
        'http',
        'https',
        'rtmp',
        'rtmps',
        'rtsp',
        'rtp',
        'mms',
        'ftp',
      ]) {
        final address = '$scheme://cdn.test/live';
        for (final (:name, :start) in _everyStart) {
          final call = externalCallOf(start, ExternalVideo(address: address));
          final refused =
              name == 'nplayer on iOS' && !scheme.startsWith('http');
          expect(call, refused ? isNull : isNotNull, reason: '$name $scheme');
        }
      }
    });

    test('of a content provider goes to an Android player alone', () {
      const address = 'content://media/external/video/media/42';
      for (final (:name, :start) in _everyStart) {
        final call = externalCallOf(
          start,
          const ExternalVideo(address: address),
        );
        expect(call, start is AndroidStart ? isNotNull : isNull, reason: name);
      }
      expect(_given(_android, 'mpvex', address: address), {
        'package': 'app.marlboroadvance.mpvex',
        'address': address,
      });
    });

    test('that is none is handed to nobody', () {
      for (final address in [
        '',
        '  \n',
        '-',
        '-a',
        '--input-ipc-server=/tmp/x',
        '--sout=#file{dst=/tmp/x}',
        ':sout=#file{dst=/tmp/x}',
        'javascript:alert(1)',
        'intent:#Intent;package=com.test;end',
        'intent://cdn.test/#Intent;scheme=https;end',
        'file:///etc/passwd',
        'file://nas/films/a.mkv',
        'FILE:///etc/passwd',
        'data:video/mp4;base64,AAAA',
        'smb://nas/films/a.mkv',
        'edl://a.mp4',
        'magnet:?xt=urn:btih:0123456789',
        'httpsx://cdn.test/a.mp4',
        'xhttps://cdn.test/a.mp4',
        // No scheme: on Windows the second would be a computer's name.
        'cdn.test/a.mp4',
        '//cdn.test/a.mp4',
        'films/a.mkv',
        r'C:a.mkv',
        r'\films\a.mkv',
        'https:',
        'https://',
        'https:///a.mp4',
        'https:cdn.test/a.mp4',
        'x https://cdn.test/a.mp4',
        '-\nhttps://cdn.test/a.mp4',
        // A program's argument ends at it.
        'https://cdn.test/a.mp4\u0000b',
        '/films/a.mkv\u0000b',
      ]) {
        for (final (:name, :start) in _everyStart) {
          expect(
            externalCallOf(start, ExternalVideo(address: address)),
            isNull,
            reason: '$name: $address',
          );
        }
      }
    });
  });

  group("a file's path", () {
    test('goes to an Android player as it is, from a card too', () {
      for (final path in [
        '/storage/emulated/0/Download/Skystream/Glass Harbor/Glass Harbor.mkv',
        '/storage/1A2B-3C4D/Skystream/Film #1 100% (a&b)/चलचित्र.mkv',
      ]) {
        expect(_given(_android, 'vlc', address: path, at: _at), {
          'package': 'org.videolan.vlc',
          'address': path,
          'position': 5400000,
        });
      }
    });

    test("on a card or a USB drive is one the app's file provider can give an "
        'address for', () {
      final paths = File('android/app/src/main/res/xml/file_paths.xml')
          .readAsStringSync();
      expect(paths, contains('<root-path name="removable" path="storage/"/>'));
    });

    test("goes through the system's \"Open in\" on an iPhone, since no app "
        'there takes a path', () {
      const path = '/var/mobile/Containers/Documents/Glass Harbor/S1-E4.mkv';
      final named = File('ios/Runner/Info.plist').readAsStringSync();
      for (final (id, scheme) in [
        ('vlc', 'vlc-x-callback'),
        ('infuse', 'infuse'),
        ('movento', 'movento'),
        ('nplayer', 'nplayer-https'),
      ]) {
        expect(
          _given(_iOS, id, address: path, title: _title, at: _at),
          'open in $scheme: $path',
          reason: id,
        );
        // iOS says that a player isn't there when its scheme isn't named.
        expect(named, contains('<string>$scheme</string>'));
      }
    });

    test('is an address of its own on a Mac and on Linux, so that no sign in '
        'its name cuts it', () {
      const path = '/Users/a/Glass Harbor/Film #1 100% (a&b)? ह.mkv';
      const address =
          'file:///Users/a/Glass%20Harbor'
          '/Film%20%231%20100%25%20(a&b)%3F%20%E0%A4%B9.mkv';
      expect(_given(_macOS, 'vlc', address: path), [
        'open',
        '-a',
        'VLC',
        address,
      ]);
      expect(_given(_macOS, 'mpv', address: path), ['mpv', '--', address]);
      expect(_given(_linux, 'vlc', address: path), ['vlc', address]);
      expect(_given(_linux, 'celluloid', address: path), [
        'celluloid',
        address,
      ]);
    });

    test('goes to a Windows player as Windows writes it, from a network share '
        'too', () {
      for (final path in [
        r'C:\Users\a\Videos\Glass Harbor\Film #1 100%.mkv',
        'D:/Films/a.mkv',
        r'\\nas\films\Glass Harbor.mkv',
      ]) {
        for (final id in ['vlc', 'potplayer', 'mpc_hc', 'mpc_be']) {
          final command = (_start(_windows, id) as CommandStart).command;
          expect(_given(_windows, id, address: path), [command, path]);
        }
        expect(_given(_windows, 'mpv', address: path), ['mpv', '--', path]);
        // Nowhere else is it the path of anything.
        expect(_given(_android, 'vlc', address: path), isNull);
        expect(_given(_iOS, 'vlc', address: path), isNull);
        expect(_given(_macOS, 'vlc', address: path), isNull);
      }
    });
  });

  group('a title', () {
    test('that is empty, or could hide a second line, is left out', () {
      for (final title in [
        '',
        '  ',
        'Glass\nHarbor',
        'Glass\r\nHarbor',
        'Glass Harbor\r',
        'Glass\u0000Harbor',
      ]) {
        for (final (:name, :start) in _everyStart) {
          expect(
            externalCallOf(start, ExternalVideo(address: _link, title: title)),
            externalCallOf(start, const ExternalVideo(address: _link)),
            reason: name,
          );
        }
      }
    });

    test('stays one argument, whatever it is', () {
      const title = r'--fullscreen "a" & $(id) %PATH%, S1 E4';
      expect(_given(_linux, 'vlc', title: title), [
        'vlc',
        '--meta-title=$title',
        _link,
      ]);
      expect(_given(_linux, 'mpv', title: title), [
        'mpv',
        '--force-media-title=$title',
        '--',
        _link,
      ]);
      final infuse = Uri.parse(_given(_iOS, 'infuse', title: title)! as String);
      expect(infuse.queryParameters, {'url': _link, 'filename': title});
    });
  });

  group('a place', () {
    test('is none under a second', () {
      for (final at in const [
        Duration.zero,
        Duration(milliseconds: 400),
        Duration(milliseconds: 999),
        Duration(minutes: -5),
      ]) {
        for (final (:name, :start) in _everyStart) {
          expect(
            externalCallOf(start, ExternalVideo(address: _link, at: at)),
            externalCallOf(start, const ExternalVideo(address: _link)),
            reason: '$name at $at',
          );
        }
      }
    });

    test('is in milliseconds for Android and in whole seconds elsewhere', () {
      const at = Duration(minutes: 90, milliseconds: 1900);
      expect(_given(_android, 'mx_player', at: at), {
        'package': 'com.mxtech.videoplayer.ad',
        'address': _link,
        'position': 5401900,
      });
      expect(_given(_iOS, 'infuse', at: at), endsWith('&position=5401'));
      expect(_given(_windows, 'vlc', at: at), [
        'vlc',
        '--start-time=5401',
        _link,
      ]);
      expect(_given(_linux, 'mpv', at: at), [
        'mpv',
        '--start=5401',
        '--',
        _link,
      ]);
    });

    test('beyond what an int of Android holds is none there', () {
      Object? position(int milliseconds) =>
          (_given(_android, 'vlc', at: Duration(milliseconds: milliseconds))!
              as Map)['position'];
      expect(position(0x7fffffff), 0x7fffffff);
      expect(position(0x80000000), isNull);
    });

    test('is taken by the players whose start says so, and given to no '
        'other', () {
      final takers = {
        for (final (:name, :start) in _everyStart)
          if (start.takesPlace) name,
      };
      expect(takers, {
        'vlc on android',
        'vlc on windows',
        'vlc on linux',
        'mx_player on android',
        'mx_player_pro on android',
        'just_player on android',
        'mpv_android on android',
        'mpv on macOS',
        'mpv on windows',
        'mpv on linux',
        'infuse on iOS',
        'movento on android',
        'movento on iOS',
      });
      for (final (:name, :start) in _everyStart) {
        final given = externalCallOf(
          start,
          const ExternalVideo(address: _link, at: _at),
        );
        final without = externalCallOf(
          start,
          const ExternalVideo(address: _link),
        );
        expect(given == without, !takers.contains(name), reason: name);
      }
    });
  });

  group('headers', () {
    /// What is left of [headers] for a player that reads any, by its own list.
    Object? kept(Map<String, String> headers) =>
        (_given(_android, 'mx_player', headers: headers)! as Map)['headers'];

    test("go to MX Player in the link's order, a cookie whole", () {
      expect(
        kept({
          'Origin': 'https://origin.test',
          'Cookie': 'a=1; b="x, y"; c==',
          'X-Token': 'k:v',
        }),
        [
          'Origin',
          'https://origin.test',
          'Cookie',
          'a=1; b="x, y"; c==',
          'X-Token',
          'k:v',
        ],
      );
    });

    test('go to mpv one at a time: a comma in a cookie starts no other', () {
      expect(
        _given(
          _windows,
          'mpv',
          headers: {
            'User-Agent': 'Mozilla/5.0',
            'Referrer': 'https://origin.test/',
            'Cookie': 'a=1, b=2',
            'Origin': 'https://origin.test',
          },
        ),
        [
          'mpv',
          '--user-agent=Mozilla/5.0',
          '--referrer=https://origin.test/',
          '--http-header-fields-append=Cookie: a=1, b=2',
          '--http-header-fields-append=Origin: https://origin.test',
          '--',
          _link,
        ],
      );
    });

    test('with a line break, behind which another could hide, are left out, '
        'and so are empty ones', () {
      const headers = {
        'Cookie': 'sid=1\r\nX-Injected: 1',
        'X-One': 'a\nb',
        'X-Two': 'a\r',
        'X-Three': 'a\u0000b',
        'X-Four\nX-Injected': '1',
        '': 'no name',
        ' ': 'no name',
        'X-Five': '',
        'X-Six': '  ',
      };
      for (final (:name, :start) in _everyStart) {
        expect(
          externalCallOf(
            start,
            const ExternalVideo(address: _link, headers: headers),
          ),
          externalCallOf(start, const ExternalVideo(address: _link)),
          reason: name,
        );
      }
      expect(kept({...headers, 'Origin': 'https://origin.test'}), [
        'Origin',
        'https://origin.test',
      ]);
    });

    test('of one name in two spellings are one, and the last wins', () {
      expect(kept({'cookie': 'old', 'X-A': '1', 'Cookie': 'new'}), [
        'Cookie',
        'new',
        'X-A',
        '1',
      ]);
      expect(
        _given(_linux, 'vlc', headers: {'user-agent': 'a', 'User-Agent': 'b'}),
        ['vlc', '--http-user-agent=b', _link],
      );
      // One that can't be sent doesn't take the place of one that can.
      expect(kept({'Cookie': 'a=1', 'cookie': 'a\nb'}), ['Cookie', 'a=1']);
    });

    test('Referrer is Referer, the name that sites read', () {
      expect(kept({'Referrer': 'https://origin.test/'}), [
        'Referer',
        'https://origin.test/',
      ]);
      expect(
        kept({'referer': 'https://old.test/', 'Referrer': 'https://new.test/'}),
        ['Referer', 'https://new.test/'],
      );
    });
  });

  group('the headers that are lost', () {
    Set<String> lost(
      TargetPlatform platform,
      String id,
      Map<String, String> headers,
    ) => headersLostBy(_start(platform, id), headers);

    test('are none where any is read: MX Player and mpv', () {
      for (final (platform, id) in [
        (_android, 'mx_player'),
        (_android, 'movento'),
        (_android, 'mx_player_pro'),
        (_macOS, 'mpv'),
        (_windows, 'mpv'),
        (_linux, 'mpv'),
      ]) {
        expect(lost(platform, id, _headers), isEmpty, reason: '$id $platform');
      }
    });

    test("are all but two where VLC's command reads two", () {
      for (final platform in [_windows, _linux]) {
        expect(
          lost(platform, 'vlc', {
            'user-agent': 'Mozilla/5.0',
            'Referrer': 'https://origin.test/',
            'Cookie': 'sid=1',
            'Origin': 'https://origin.test',
          }),
          {'Cookie', 'Origin'},
        );
      }
    });

    test('are all where none is read, or nobody knows whether one is', () {
      for (final (platform, id) in [
        (_android, 'vlc'),
        (_android, 'just_player'),
        (_android, 'mpv_android'),
        (_android, 'mpvex'),
        (_android, 'web_video_cast'),
        (_iOS, 'vlc'),
        (_iOS, 'infuse'),
        (_iOS, 'movento'),
        (_iOS, 'nplayer'),
        (_macOS, 'vlc'),
        (_macOS, 'iina'),
        (_windows, 'potplayer'),
        (_windows, 'mpc_hc'),
        (_windows, 'mpc_be'),
        (_linux, 'celluloid'),
      ]) {
        expect(lost(platform, id, _headers), {
          'User-Agent',
          'Referer',
          'Cookie',
        }, reason: '$id $platform');
      }
    });

    test('count one with a line break, and none that is empty', () {
      const headers = {
        'Cookie': 'sid=1\r\nX-Injected: 1',
        'User-Agent': 'a\nb',
        'Referer': '',
        '': 'no name',
        'Origin': 'https://origin.test',
      };
      expect(lost(_linux, 'mpv', headers), {'Cookie', 'User-Agent'});
      expect(lost(_android, 'mx_player', headers), {'Cookie', 'User-Agent'});
      expect(lost(_linux, 'vlc', headers), {'Cookie', 'User-Agent', 'Origin'});
      expect(lost(_android, 'vlc', headers), {
        'Cookie',
        'User-Agent',
        'Origin',
      });
    });

    test('name one in two spellings once, and not when one of the two '
        'arrives', () {
      expect(lost(_linux, 'vlc', {'cookie': 'a', 'Cookie': 'b'}), {'Cookie'});
      expect(lost(_linux, 'mpv', {'Cookie': 'a=1', 'cookie': 'a\nb'}), isEmpty);
    });

    test('are none for a link without headers', () {
      for (final (:name, :start) in _everyStart) {
        expect(headersLostBy(start, const {}), isEmpty, reason: name);
      }
    });
  });

  group('a call', () {
    test('equals another of the same content', () {
      ExternalCall? call(ExternalStart start, {String cookie = 'a=1; b=2'}) =>
          externalCallOf(
            start,
            ExternalVideo(
              address: _link,
              title: _title,
              at: _at,
              headers: {'Cookie': cookie},
            ),
          );
      for (final (:name, :start) in _everyStart) {
        expect(call(start), call(start), reason: name);
        expect(call(start).hashCode, call(start).hashCode, reason: name);
      }
      expect({
        for (final (name: _, :start) in _everyStart) call(start),
      }, hasLength(_everyStart.length));
      final mx = _start(_android, 'mx_player');
      expect(call(mx), isNot(call(mx, cookie: 'a=2')));
    });

    test('names its player, and nothing of what it hands over', () {
      final texts = {
        for (final (:name, :start) in _everyStart)
          name:
              '${externalCallOf(start, const ExternalVideo(address: _link, title: _title, at: _at, headers: _headers))}',
      };
      expect(texts['vlc on android'], 'AndroidIntentCall(org.videolan.vlc)');
      expect(texts['vlc on iOS'], 'IosAddressCall(vlc-x-callback)');
      expect(texts['nplayer on iOS'], 'IosAddressCall(nplayer-https)');
      expect(texts['iina on macOS'], 'MacOpenCall(IINA)');
      expect(texts['mpc_hc on windows'], 'CommandCall(mpc-hc64)');
      for (final text in texts.values) {
        for (final secret in ['cdn.test', 'Glass', 'origin.test', 'a=1']) {
          expect(text, isNot(contains(secret)));
        }
      }
      final file = externalCallOf(
        _start(_iOS, 'vlc'),
        const ExternalVideo(address: '/private/Glass Harbor.mkv'),
      );
      expect('$file', 'IosOpenInCall(vlc-x-callback)');
    });

    test('is made of any text without an error', () {
      const half = 'a\uD83Db';
      for (final (:name, :start) in _everyStart) {
        for (final address in ['https://cdn.test/$half', '/films/$half.mkv']) {
          expect(
            externalCallOf(
              start,
              ExternalVideo(
                address: address,
                title: half,
                at: const Duration(days: 900000),
                headers: const {half: half},
              ),
            ),
            isNotNull,
            reason: name,
          );
        }
      }
    });
  });
}
