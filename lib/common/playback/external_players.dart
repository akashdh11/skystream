/// The video players of other makers that a link can be handed to: which there
/// are on each platform, how each is started, whether it goes on at a place,
/// and which of the link's headers it sends on.
///
/// Data only: the settings build their picker from it, and
/// `external_call.dart` works out from it what a player is started with. The
/// players, their order and their ids are v2's, and Movento is new.
library;

import 'package:flutter/foundation.dart' show TargetPlatform, immutable;

/// A player that a link can be handed to.
@immutable
final class ExternalPlayer {
  const ExternalPlayer({
    required this.id,
    required this.name,
    required this.starts,
  });

  /// What the setting stores (`preferredPlayer`), so it never changes.
  final String id;

  /// Its name, the same in every language.
  final String name;

  /// How it is started on each platform it exists for. A choice restored from
  /// another device can name a player that has no start on this one.
  final Map<TargetPlatform, ExternalStart> starts;
}

/// Which of a link's headers a player sends on to the site for certain.
///
/// Many links only answer to the `Referer`, the `User-Agent` or the cookie they
/// were found with. Without it the other app shows an error of its own, so a
/// link that needs more than the player takes has to be said beforehand.
enum ExternalHeaders {
  /// None for certain.
  none,

  /// `User-Agent` and `Referer`, and no other.
  userAgentAndReferer,

  /// Any header.
  any,
}

/// How a player is given a link: one kind for each way there is.
@immutable
sealed class ExternalStart {
  const ExternalStart();

  /// Which of the link's headers go with it.
  ExternalHeaders get headers => ExternalHeaders.none;

  /// Whether the player goes on at a place it is given. One that doesn't
  /// starts at 0:00, whatever was watched here.
  bool get takesPlace => false;
}

/// Android: an intent to view the link as `video/*`, sent to one app alone.
///
/// Each app gets the title and the headers as extras, in every form that one of
/// them reads, and leaves what it doesn't know. MX Player's maker says how it
/// reads the headers, and Movento's that it reads them as MX Player does. By v2's
/// notes VLC and Just Player read them too, but nobody has looked, so theirs
/// count as none until somebody has.
final class AndroidStart extends ExternalStart {
  const AndroidStart(
    this.package, {
    this.takesPlace = false,
    this.headers = ExternalHeaders.none,
  });

  /// The app's package. The manifest names it under `<queries>`: Android hides
  /// an app that isn't there.
  final String package;

  /// Whether it reads the extra `position`.
  @override
  final bool takesPlace;

  @override
  final ExternalHeaders headers;
}

/// iOS: an address that the player opens itself, with the link in it: [prefix],
/// then the link through [encode], then the [place] and the [title].
final class IosStart extends ExternalStart {
  const IosStart(
    this.prefix,
    this.encode, {
    this.place,
    this.title,
    this.webOnly = false,
  });

  /// What stands before the link. Its scheme is among `Info.plist`'s
  /// `LSApplicationQueriesSchemes`: iOS says no to one that isn't there.
  final String prefix;

  /// The scheme of this player's address for a web link.
  String get scheme => Uri.parse('${prefix}https://').scheme;

  /// The link as this player reads it.
  final String Function(String link) encode;

  /// What stands before the place, in whole seconds. Null when it takes none.
  final String? place;

  /// What stands before the title, encoded. Null when it takes none.
  final String? title;

  /// Whether only an `http(s)` link makes an address of its own: `nplayer-`
  /// before another is a scheme that `Info.plist` doesn't name.
  final bool webOnly;

  @override
  bool get takesPlace => place != null;
}

/// macOS: `open -a` with the app's name and the link. It has no room for
/// headers or a place.
final class MacAppStart extends ExternalStart {
  const MacAppStart(this.app);

  /// The app's name, as in the Applications folder.
  final String app;
}

/// Windows, Linux, and macOS for a player that is no app there: a command, with
/// the link as its last argument.
///
/// Never start it through a shell: the link comes from an extension, and a
/// shell would run what it finds in it.
final class CommandStart extends ExternalStart {
  const CommandStart(
    this.command, {
    this.paths = const [],
    this.options,
    this.place,
    this.title,
    this.endsOptions = false,
  });

  /// The command, as the `PATH` knows it.
  final String command;

  /// Where it usually is when the `PATH` doesn't know it, the likeliest first:
  /// Windows' installers seldom add it, and an app started from the Finder has
  /// a `PATH` without Homebrew's folder.
  final List<String> paths;

  /// Its options for the link's headers, or null when it has none.
  final HeaderOptions? options;

  /// Its option for the place: whole seconds follow. Null when it has none.
  final String? place;

  /// Its option for the title: the title follows. Null when it has none.
  final String? title;

  /// Whether a `--` before the link tells it that no more options come.
  final bool endsOptions;

  @override
  bool get takesPlace => place != null;

  @override
  ExternalHeaders get headers => switch (options) {
    null => ExternalHeaders.none,
    HeaderOptions(field: null) => ExternalHeaders.userAgentAndReferer,
    HeaderOptions() => ExternalHeaders.any,
  };
}

/// A command's options for a link's headers. Each goes before the link, as one
/// argument with the header right behind it: `--user-agent=Mozilla/5.0`.
///
/// `external_call.dart` says which headers are left out.
@immutable
final class HeaderOptions {
  const HeaderOptions({
    required this.userAgent,
    required this.referer,
    this.field,
  });

  /// For `User-Agent`: its value follows.
  final String userAgent;

  /// For `Referer`, which sites also write `Referrer`: its value follows.
  final String referer;

  /// For any other header: `Name: value` follows, and the option is given once
  /// for each. Null when the command takes no other.
  final String? field;
}

/// The players, in the order a picker shows them.
const List<ExternalPlayer> kExternalPlayers = [
  ExternalPlayer(
    id: 'vlc',
    name: 'VLC',
    starts: {
      TargetPlatform.android: AndroidStart(
        'org.videolan.vlc',
        takesPlace: true,
      ),
      // The address VLC's makers document. The link is one value of it, so one
      // with `%2F` or `&` in it arrives whole.
      TargetPlatform.iOS: IosStart(
        'vlc-x-callback://x-callback-url/stream?url=',
        Uri.encodeComponent,
      ),
      TargetPlatform.macOS: MacAppStart('VLC'),
      TargetPlatform.windows: CommandStart(
        'vlc',
        paths: [
          r'C:\Program Files\VideoLAN\VLC\vlc.exe',
          r'C:\Program Files (x86)\VideoLAN\VLC\vlc.exe',
        ],
        options: _vlcOptions,
        place: '--start-time=',
        title: '--meta-title=',
      ),
      TargetPlatform.linux: CommandStart(
        'vlc',
        options: _vlcOptions,
        place: '--start-time=',
        title: '--meta-title=',
      ),
    },
  ),
  ExternalPlayer(
    id: 'mx_player',
    name: 'MX Player',
    starts: {
      TargetPlatform.android: AndroidStart(
        'com.mxtech.videoplayer.ad',
        takesPlace: true,
        headers: ExternalHeaders.any,
      ),
    },
  ),
  ExternalPlayer(
    id: 'mx_player_pro',
    name: 'MX Player Pro',
    starts: {
      TargetPlatform.android: AndroidStart(
        'com.mxtech.videoplayer.pro',
        takesPlace: true,
        headers: ExternalHeaders.any,
      ),
    },
  ),
  ExternalPlayer(
    id: 'just_player',
    name: 'Just Player',
    starts: {
      TargetPlatform.android: AndroidStart(
        'com.brouken.player',
        takesPlace: true,
      ),
    },
  ),
  ExternalPlayer(
    id: 'mpv_android',
    name: 'mpv (Android)',
    starts: {
      TargetPlatform.android: AndroidStart('is.xyz.mpv', takesPlace: true),
    },
  ),
  ExternalPlayer(
    id: 'mpvex',
    name: 'mpvEx',
    starts: {TargetPlatform.android: AndroidStart('app.marlboroadvance.mpvex')},
  ),
  // Not a player: it plays the link on a TV or a stick in the same network.
  ExternalPlayer(
    id: 'web_video_cast',
    name: 'Web Video Cast',
    starts: {
      TargetPlatform.android: AndroidStart('com.instantbits.cast.webvideo'),
    },
  ),
  ExternalPlayer(
    id: 'web_video_cast_premium',
    name: 'Web Video Cast (Premium)',
    starts: {
      TargetPlatform.android: AndroidStart(
        'com.instantbits.cast.webvideo.premium',
      ),
    },
  ),
  ExternalPlayer(
    id: 'mpv',
    name: 'mpv',
    starts: {
      TargetPlatform.macOS: CommandStart(
        'mpv',
        paths: [
          '/opt/homebrew/bin/mpv',
          '/usr/local/bin/mpv',
          '/Applications/mpv.app/Contents/MacOS/mpv',
        ],
        options: _mpvOptions,
        place: '--start=',
        title: '--force-media-title=',
        endsOptions: true,
      ),
      TargetPlatform.windows: CommandStart(
        'mpv',
        paths: [
          r'C:\Program Files\mpv\mpv.exe',
          r'C:\Program Files (x86)\mpv\mpv.exe',
        ],
        options: _mpvOptions,
        place: '--start=',
        title: '--force-media-title=',
        endsOptions: true,
      ),
      TargetPlatform.linux: CommandStart(
        'mpv',
        options: _mpvOptions,
        place: '--start=',
        title: '--force-media-title=',
        endsOptions: true,
      ),
    },
  ),
  ExternalPlayer(
    id: 'iina',
    name: 'IINA',
    starts: {TargetPlatform.macOS: MacAppStart('IINA')},
  ),
  ExternalPlayer(
    id: 'infuse',
    name: 'Infuse',
    starts: {
      TargetPlatform.iOS: IosStart(
        'infuse://x-callback-url/play?url=',
        Uri.encodeComponent,
        place: '&position=',
        title: '&filename=',
      ),
    },
  ),
  // As its makers document it. Its `filename` is shown as the title too, but a
  // link without an ending would take the one that a title with a dot in it
  // seems to have.
  ExternalPlayer(
    id: 'movento',
    name: 'Movento',
    starts: {
      TargetPlatform.android: AndroidStart(
        'com.apexsolutionslab.movento',
        takesPlace: true,
        headers: ExternalHeaders.any,
      ),
      TargetPlatform.iOS: IosStart(
        'movento://x-callback-url/play?url=',
        Uri.encodeComponent,
        place: '&position=',
        title: '&title=',
      ),
    },
  ),
  ExternalPlayer(
    id: 'nplayer',
    name: 'nPlayer',
    // `https://…` becomes `nplayer-https://…`.
    starts: {TargetPlatform.iOS: IosStart('nplayer-', _asItIs, webOnly: true)},
  ),
  ExternalPlayer(
    id: 'potplayer',
    name: 'PotPlayer',
    starts: {
      TargetPlatform.windows: CommandStart(
        'PotPlayerMini64',
        paths: [
          r'C:\Program Files\DAUM\PotPlayer\PotPlayerMini64.exe',
          r'C:\Program Files (x86)\DAUM\PotPlayer\PotPlayerMini64.exe',
        ],
      ),
    },
  ),
  ExternalPlayer(
    id: 'mpc_hc',
    name: 'MPC-HC',
    starts: {
      TargetPlatform.windows: CommandStart(
        'mpc-hc64',
        paths: [
          r'C:\Program Files\MPC-HC\mpc-hc64.exe',
          r'C:\Program Files (x86)\MPC-HC\mpc-hc64.exe',
        ],
      ),
    },
  ),
  ExternalPlayer(
    id: 'mpc_be',
    name: 'MPC-BE',
    starts: {
      TargetPlatform.windows: CommandStart(
        'mpc-be64',
        paths: [r'C:\Program Files\MPC-BE x64\mpc-be64.exe'],
      ),
    },
  ),
  ExternalPlayer(
    id: 'celluloid',
    name: 'Celluloid',
    starts: {TargetPlatform.linux: CommandStart('celluloid')},
  ),
];

/// The players that exist for [platform], in [kExternalPlayers]' order. Whether
/// one is installed is not known here.
List<ExternalPlayer> externalPlayersOn(TargetPlatform platform) => [
  for (final player in kExternalPlayers)
    if (player.starts.containsKey(platform)) player,
];

/// The player with [id], or null when the app knows none by it. It may not
/// exist for this platform: [ExternalPlayer.starts] says.
ExternalPlayer? externalPlayerById(String id) {
  for (final player in kExternalPlayers) {
    if (player.id == id) return player;
  }
  return null;
}

/// VLC has no option for any other header.
const _vlcOptions = HeaderOptions(
  userAgent: '--http-user-agent=',
  referer: '--http-referrer=',
);

/// mpv's list of other headers is added to one at a time: a comma in a value
/// would end it in the form that takes them all at once.
const _mpvOptions = HeaderOptions(
  userAgent: '--user-agent=',
  referer: '--referrer=',
  field: '--http-header-fields-append=',
);

String _asItIs(String link) => link;
