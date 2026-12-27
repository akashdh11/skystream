// Plan 4A (Task 4A-1b; Ruling R17): the external players are v2's. A stored
// choice is one of its ids, each platform offers the players it did, and each
// is started as it was, with the headers it took. The tables below are typed
// from v2's `external_player_service.dart` at f5523ae0, which went with plan 4E.
// Plan 4E (Task 4E-11a; 4E-R12) changed two: VLC on an iPhone has the address
// its makers document, and MX Player gets its headers in the form it reads, so
// they reach the site. external_call_test.dart holds each player's whole call.
// Movento is the one that v2 didn't have: it stands behind Infuse.
import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/playback/external_players.dart';

const _players = [
  ('vlc', 'VLC'),
  ('mx_player', 'MX Player'),
  ('mx_player_pro', 'MX Player Pro'),
  ('just_player', 'Just Player'),
  ('mpv_android', 'mpv (Android)'),
  ('mpvex', 'mpvEx'),
  ('web_video_cast', 'Web Video Cast'),
  ('web_video_cast_premium', 'Web Video Cast (Premium)'),
  ('mpv', 'mpv'),
  ('iina', 'IINA'),
  ('infuse', 'Infuse'),
  ('movento', 'Movento'),
  ('nplayer', 'nPlayer'),
  ('potplayer', 'PotPlayer'),
  ('mpc_hc', 'MPC-HC'),
  ('mpc_be', 'MPC-BE'),
  ('celluloid', 'Celluloid'),
];

const _packages = {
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

/// How each player of [platform] is started, by the player's id.
Map<String, T> _starts<T extends ExternalStart>(TargetPlatform platform) => {
  for (final player in externalPlayersOn(platform))
    player.id: player.starts[platform]! as T,
};

/// Which headers each player of [platform] takes, by the player's id.
Map<String, ExternalHeaders> _headers(TargetPlatform platform) => {
  for (final player in externalPlayersOn(platform))
    player.id: player.starts[platform]!.headers,
};

void main() {
  test(
    "the players and their ids are v2's, in its order, and Movento: a stored "
    'choice is one of them',
    () {
      expect([
        for (final player in kExternalPlayers) (player.id, player.name),
      ], _players);
    },
  );

  test("each platform offers v2's players, in its order, and a phone Movento "
      'too', () {
    expect(
      {
        for (final platform in TargetPlatform.values)
          platform: [
            for (final player in externalPlayersOn(platform)) player.id,
          ],
      },
      {
        TargetPlatform.android: _packages.keys.toList(),
        TargetPlatform.iOS: ['vlc', 'infuse', 'movento', 'nplayer'],
        TargetPlatform.macOS: ['vlc', 'mpv', 'iina'],
        TargetPlatform.windows: ['vlc', 'mpv', 'potplayer', 'mpc_hc', 'mpc_be'],
        TargetPlatform.linux: ['vlc', 'mpv', 'celluloid'],
        TargetPlatform.fuchsia: <String>[],
      },
    );
  });

  test('an id finds its player on any platform, and an unknown one finds '
      'none', () {
    for (final (id, name) in _players) {
      expect(externalPlayerById(id)?.name, name, reason: id);
    }
    // A choice restored from another device can be a player this one lacks.
    expect(externalPlayerById('iina')?.starts[TargetPlatform.android], isNull);
    expect(externalPlayerById('gone'), isNull);
  });

  test('Android sends the link to the app by its package, which the manifest '
      'lets it see', () {
    final starts = _starts<AndroidStart>(TargetPlatform.android);
    expect(starts.map((id, start) => MapEntry(id, start.package)), _packages);
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    for (final package in _packages.values) {
      expect(manifest, contains('<package android:name="$package" />'));
    }
  });

  test("iOS opens the player's own address with the link inside, whose scheme "
      'Info.plist lets it ask for', () {
    const link = 'https://cdn.test/a b.m3u8?t=1&n=é';
    final addresses = _starts<IosStart>(TargetPlatform.iOS)
        .map((id, start) => MapEntry(id, start.prefix + start.encode(link)));
    expect(addresses, {
      'vlc':
          'vlc-x-callback://x-callback-url/stream'
          '?url=https%3A%2F%2Fcdn.test%2Fa%20b.m3u8%3Ft%3D1%26n%3D%C3%A9',
      'infuse':
          'infuse://x-callback-url/play'
          '?url=https%3A%2F%2Fcdn.test%2Fa%20b.m3u8%3Ft%3D1%26n%3D%C3%A9',
      'movento':
          'movento://x-callback-url/play'
          '?url=https%3A%2F%2Fcdn.test%2Fa%20b.m3u8%3Ft%3D1%26n%3D%C3%A9',
      'nplayer': 'nplayer-https://cdn.test/a b.m3u8?t=1&n=é',
    });
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    for (final address in addresses.values) {
      final scheme = address.substring(0, address.indexOf('://'));
      expect(plist, contains('<string>$scheme</string>'));
    }
  });

  test('macOS opens VLC and IINA by name, and mpv by its command', () {
    expect(
      _starts<ExternalStart>(TargetPlatform.macOS).map(
        (id, start) => MapEntry(id, switch (start) {
          MacAppStart(:final app) => 'open -a $app',
          CommandStart(:final command) => command,
          _ => '$start',
        }),
      ),
      {'vlc': 'open -a VLC', 'mpv': 'mpv', 'iina': 'open -a IINA'},
    );
  });

  test('Windows and Linux start a command, which Windows also looks for where '
      'it is usually installed', () {
    final windows = _starts<CommandStart>(TargetPlatform.windows);
    expect(windows.map((id, start) => MapEntry(id, start.command)), {
      'vlc': 'vlc',
      'mpv': 'mpv',
      'potplayer': 'PotPlayerMini64',
      'mpc_hc': 'mpc-hc64',
      'mpc_be': 'mpc-be64',
    });
    expect(windows.map((id, start) => MapEntry(id, start.paths)), {
      'vlc': [
        r'C:\Program Files\VideoLAN\VLC\vlc.exe',
        r'C:\Program Files (x86)\VideoLAN\VLC\vlc.exe',
      ],
      'mpv': [
        r'C:\Program Files\mpv\mpv.exe',
        r'C:\Program Files (x86)\mpv\mpv.exe',
      ],
      'potplayer': [
        r'C:\Program Files\DAUM\PotPlayer\PotPlayerMini64.exe',
        r'C:\Program Files (x86)\DAUM\PotPlayer\PotPlayerMini64.exe',
      ],
      'mpc_hc': [
        r'C:\Program Files\MPC-HC\mpc-hc64.exe',
        r'C:\Program Files (x86)\MPC-HC\mpc-hc64.exe',
      ],
      'mpc_be': [r'C:\Program Files\MPC-BE x64\mpc-be64.exe'],
    });
    final linux = _starts<CommandStart>(TargetPlatform.linux);
    expect(linux.map((id, start) => MapEntry(id, start.command)), {
      'vlc': 'vlc',
      'mpv': 'mpv',
      'celluloid': 'celluloid',
    });
  });

  group("a link's headers", () {
    test('reach the site by MX Player and Movento, which take any, and by '
        "VLC's and mpv's commands: VLC takes two, mpv any", () {
      const none = ExternalHeaders.none;
      expect(_headers(TargetPlatform.android), {
        for (final id in _packages.keys)
          id: id.startsWith('mx_player') || id == 'movento'
              ? ExternalHeaders.any
              : none,
      });
      expect(_headers(TargetPlatform.iOS).values.toSet(), {none});
      // `open -a` has no room for them, whatever the player could take.
      expect(_headers(TargetPlatform.macOS), {
        'vlc': none,
        'mpv': ExternalHeaders.any,
        'iina': none,
      });
      expect(_headers(TargetPlatform.windows), {
        'vlc': ExternalHeaders.userAgentAndReferer,
        'mpv': ExternalHeaders.any,
        'potplayer': none,
        'mpc_hc': none,
        'mpc_be': none,
      });
      expect(_headers(TargetPlatform.linux), {
        'vlc': ExternalHeaders.userAgentAndReferer,
        'mpv': ExternalHeaders.any,
        'celluloid': none,
      });
    });

    test("are given by the command's own options", () {
      (String, String, String?)? options(TargetPlatform platform, String id) =>
          switch (_starts<ExternalStart>(platform)[id]) {
            CommandStart(:final options?) => (
              options.userAgent,
              options.referer,
              options.field,
            ),
            _ => null,
          };
      for (final platform in [TargetPlatform.windows, TargetPlatform.linux]) {
        expect(options(platform, 'vlc'), (
          '--http-user-agent=',
          '--http-referrer=',
          null,
        ));
      }
      for (final platform in [
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      ]) {
        expect(options(platform, 'mpv'), (
          '--user-agent=',
          '--referrer=',
          '--http-header-fields-append=',
        ));
      }
    });
  });
}
