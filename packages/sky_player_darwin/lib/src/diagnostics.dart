import 'package:flutter/services.dart';

/// What the tests on a device ask and set beside the player's own calls. Only a
/// debug build answers. In any other one each call does nothing, and gives null
/// or false.
final class SkyPlayerDarwinDiagnostics {
  const SkyPlayerDarwinDiagnostics();

  static const _channel = MethodChannel('dev.akash.skyplayer/diagnostics');

  /// AetherEngine's own line about the FFmpeg that answers its calls:
  /// `[FFmpeg] libavcodec 63…`. It says `ERROR:` when that is another one's. The
  /// engine is made when there is none yet.
  Future<String?> ffmpegLine() => _ask('ffmpegLine');

  /// The versions of `mpv`, its `ffmpeg` and its `libass`, as they say them.
  Future<Map<String, String>?> mpvInfo() async =>
      (await _ask<Map<Object?, Object?>>('mpvInfo'))?.cast();

  /// Says how the engines were built and what the screen can do, for every
  /// player. What is left out is as it really is, so a call with nothing puts
  /// all of it back. True once it counts.
  Future<bool> setFacts({
    String? mpvFfmpegVersion,
    bool? mpvHasCompressor,
    bool? bypassSendsAllHeaders,
    bool? bypassSubtitleDelay,
    bool? bypassHidesText,
    bool? mpvPipOnMac,
    bool? displaySupportsHdr,
  }) => _tell('setFacts', {
    'mpvFfmpegVersion': ?mpvFfmpegVersion,
    'mpvHasCompressor': ?mpvHasCompressor,
    'bypassSendsAllHeaders': ?bypassSendsAllHeaders,
    'bypassSubtitleDelay': ?bypassSubtitleDelay,
    'bypassHidesText': ?bypassHidesText,
    'mpvPipOnMac': ?mpvPipOnMac,
    'displaySupportsHdr': ?displaySupportsHdr,
  });

  /// Whether mpv plays whatever may fall back to it, for every player. True once
  /// it counts.
  Future<bool> sendAllToMpv(bool on) => _tell('sendAllToMpv', on);

  /// Whether each film in one file goes through the relay, as behind the
  /// system's proxy. Not from this device by its number: `x.localhost` does.
  /// True once it counts.
  Future<bool> relayAll(bool on) => _tell('relayAll', on);

  static Future<bool> _tell(String method, Object arguments) async =>
      await _ask<bool>(method, arguments) ?? false;

  /// What the engines hold now: how many `objects` of each of their classes, the
  /// `sockets` of this app as `own port>other port`, and its named `threads`.
  Future<
    ({Map<String, int> objects, List<String> sockets, List<String> threads})?
  >
  remains() async {
    final seen = await _ask<Map<Object?, Object?>>('remains');
    if (seen == null) return null;
    return (
      objects: (seen['objects']! as Map<Object?, Object?>).cast<String, int>(),
      sockets: (seen['sockets']! as List<Object?>).cast<String>(),
      threads: (seen['threads']! as List<Object?>).cast<String>(),
    );
  }

  /// The app's memory in bytes: the `footprint` that the system holds against it,
  /// and what of it is `held` and not merely kept by malloc for later. Part of
  /// that are the `pictures`, such as those of the app's window.
  Future<({int footprint, int held, int pictures})?> memory() async {
    final seen = await _ask<Map<Object?, Object?>>('memory');
    if (seen == null) return null;
    return (
      footprint: seen['footprint']! as int,
      held: seen['held']! as int,
      pictures: seen['pictures']! as int,
    );
  }

  /// How many bytes of the app's memory have been written to, by the number
  /// that the system gives a region for its use (`VM_MEMORY_` in
  /// `vm_statistics.h`: 1 to 13 are malloc's, 230 to 239 Rosetta's).
  Future<Map<int, int>?> written() async =>
      (await _ask<Map<Object?, Object?>>('written'))?.cast();

  /// The app's folder for temporary files, where AetherEngine has its own.
  Future<String?> temporaryFolder() => _ask('temporaryFolder');

  /// Looks at the layers that show pictures, until [pictures] is asked.
  Future<void> watchPictures() => _ask('watchPictures');

  /// Since [watchPictures]: how long there was no picture at a stretch, whether
  /// there was one at all, whether AetherEngine's software route has shown its
  /// layer, how far on AVPlayer was at most while its picture showed, and
  /// whether the last picture of what was open before has lain over the place.
  Future<
    ({
      Duration longestBlack,
      bool picture,
      bool sampleLayer,
      Duration farthest,
      bool last,
    })?
  >
  pictures() async {
    final seen = await _ask<Map<Object?, Object?>>('pictures');
    if (seen == null) return null;
    return (
      longestBlack: Duration(milliseconds: seen['longestBlackMs']! as int),
      picture: seen['picture']! as bool,
      sampleLayer: seen['sampleLayer']! as bool,
      farthest: Duration(milliseconds: seen['farthestMs']! as int),
      last: seen['last']! as bool,
    );
  }

  /// How many lines of this process are in the system's log with each of
  /// [words]. The lines themselves stay there.
  Future<Map<String, int>?> countInLog(List<String> words) async =>
      (await _ask<Map<Object?, Object?>>('countInLog', words))?.cast();

  /// On iOS: as when a phone call comes, and as when it is over.
  Future<void> phoneCall({required bool isComing}) => _ask('call', isComing);

  /// On iOS: as when the app leaves the screen, and as when it is back. The app
  /// stays where it is.
  Future<void> goAway() => _ask('away', true);
  Future<void> comeBack() => _ask('away', false);

  /// On macOS: as when the Mac falls asleep, and as when it wakes. It stays
  /// awake.
  Future<void> fallAsleep() => _ask('sleep', true);
  Future<void> wake() => _ask('sleep', false);

  /// As when the system asks its apps for some of their memory.
  Future<void> runLowOnMemory() => _ask('lowMemory');

  /// The pictures of a subtitle that the engine draws itself, as they lie on
  /// the player's view: their places in fractions of it, and how much of each
  /// isn't clear. Styled lines and picture subtitles on AetherEngine only.
  Future<
    List<({double left, double top, double right, double bottom, double ink})>
  >
  drawnSubtitles() async => [
    for (final it in await _ask<List<Object?>>('drawnSubtitles') ?? const [])
      if ((it! as List<Object?>).cast<double>() case [
        final x,
        final y,
        final width,
        final height,
        final ink,
      ])
        (left: x, top: y, right: x + width, bottom: y + height, ink: ink),
  ];

  /// Whether the engine draws a subtitle by itself, for a window or a TV.
  Future<bool> outsideSubtitles() async =>
      await _ask<bool>('outsideSubtitles') ?? false;

  /// How many points are white where a line stands, in the picture that
  /// AetherEngine shows of a film that it decodes itself. Only while it stands.
  Future<int?> windowInk() => _ask('windowInk');

  /// The names of the texts that AVPlayer offers with the stream it reads by
  /// itself, and the place of the one that is on, both as it says them. With
  /// [putOn] the text at that place is put on first, as the system's settings
  /// for captions can do it.
  Future<({List<String> offered, int? on})> textsInAVPlayer({
    int? putOn,
  }) async {
    final said = await _ask<Map<Object?, Object?>>('textsInAVPlayer', putOn);
    return (
      offered: (said?['offered'] as List<Object?>? ?? const []).cast<String>(),
      on: said?['on'] as int?,
    );
  }

  /// Whether this device has picture-in-picture windows.
  Future<bool> offersPip() async => await _ask<bool>('offersPip') ?? false;

  /// Closes the picture-in-picture window, as its button does.
  Future<void> leavePip() => _ask('leavePip');

  /// Sends the film on by [seconds], or back. Only AVPlayer hears of it, as from
  /// the buttons of the picture-in-picture window.
  Future<void> skip(double seconds) => _ask('skip', seconds);

  /// On a Mac: closes it as the button does that brings the film back into the
  /// app.
  Future<void> restorePip() => _ask('restorePip');

  /// On a Mac: hides the app, minimises its window, or puts another app before
  /// it.
  Future<void> hideApp() => _ask('hideApp');
  Future<void> minimiseWindow() => _ask('minimiseWindow');
  Future<void> goBehind() => _ask('goBehind');

  /// On a Mac: whether the app has the keyboard, and its window is to be seen.
  Future<bool> isInFront() async => await _ask<bool>('isInFront') ?? false;

  /// On a Mac: whether somebody has typed, clicked or moved the pointer within
  /// the last twenty seconds.
  Future<bool> isMacInUse() async => await _ask<bool>('isMacInUse') ?? false;

  /// How many [bytes] AetherEngine leaves free on the disk, from the next film
  /// on. Null is what it leaves by itself.
  Future<void> leaveFree(int? bytes) => _ask('leaveFree', bytes);

  /// Right behind a button of the system's controls: `play`, `pause`, `toggle`,
  /// `next`, `previous`, `skip` and `seek`. [by] is in seconds: how far a skip
  /// goes, or where a seek goes to.
  Future<void> press(String name, {double? by}) =>
      _ask('press', {'name': name, 'by': ?by});

  /// What the system's controls were told, and the buttons they may offer.
  Future<
    ({
      String? title,
      String? subtitle,
      int? artworkWidth,
      double? elapsed,
      double? rate,
      double? length,
      Set<String> buttons,
    })?
  >
  controls() async {
    final told = await _ask<Map<Object?, Object?>>('controls');
    if (told == null) return null;
    return (
      title: told['title'] as String?,
      subtitle: told['subtitle'] as String?,
      artworkWidth: told['artworkWidth'] as int?,
      elapsed: told['elapsed'] as double?,
      rate: told['rate'] as double?,
      length: told['length'] as double?,
      buttons: {...(told['buttons']! as List<Object?>).cast<String>()},
    );
  }

  static Future<T?> _ask<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    }
  }
}
