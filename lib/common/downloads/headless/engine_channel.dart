/// All that Kotlin and Dart say to each other about the downloads (plan 5C).
/// Kotlin's end (`android/app/…/downloads/`) is written from here, and from
/// nowhere else.
///
/// There is one channel, [downloadsChannel], with Flutter's standard codec. It
/// has that name in both of the process's Flutter engines:
/// - the **engine without a screen**, whose entry is `downloadsMain`. Its end is
///   [HeadlessChannel];
/// - the **app's own engine**. Its end is [AppChannel].
///
/// Every call has an answer, and each form is a map, or nothing. No call has a
/// link, a header, a path or a title in it, except that [HeadlessChannel.notice]
/// has the names that a notification shows.
///
/// ## The life of an engine without a screen
///
/// 1. Kotlin runs `downloadsMain` with one argument, the engine's folder
///    (`no_backup/download_engine`).
/// 2. It hears `ready`, or `noBrief`. Before that it says nothing but `leave`:
///    the engine doesn't listen yet, and Flutter keeps only the last call.
/// 3. Right after `ready` it says `looks`, and `network` if there is none.
/// 4. It hears `need` and `notice` as often as they change, and may ask
///    `answers`. The first `need` comes when the loader has read what lies
///    there. When an app waits for the engine, it can come before `ready`.
/// 5. It says `leave`, waits for the answer, and destroys the engine. An engine
///    can also leave by itself, when another one has been started: that is
///    `left`. After either nothing writes any more, and the next one may begin.
library;

import 'dart:async';

import 'package:flutter/services.dart'
    show
        BinaryMessenger,
        MethodCall,
        MethodChannel,
        MissingPluginException,
        PlatformException,
        StandardMethodCodec;
import 'package:sky_downloads/sky_downloads.dart' show EngineNeed;
import 'package:skystream/common/downloads/headless/bare_messenger.dart';
import 'package:skystream/common/downloads/headless/download_notice.dart';

/// The channel's name.
const String downloadsChannel = 'dev.akash.skystream/downloads';

/// What the person has before them.
enum ScreenLook {
  /// Nothing: the screen is off. No notice is made.
  off,

  /// Something else than SkyStream.
  elsewhere,

  /// SkyStream. It says itself what has finished and what has stopped.
  app,
}

/// The end of the engine without a screen.
///
/// Nothing that goes wrong on the way reaches the engine: a film doesn't stop
/// because a notification couldn't be shown.
final class HeadlessChannel {
  HeadlessChannel({BinaryMessenger messenger = const BareMessenger()})
    : _channel = MethodChannel(
        downloadsChannel,
        const StandardMethodCodec(),
        messenger,
      );

  final MethodChannel _channel;

  // -- To Kotlin -------------------------------------------------------------

  /// `ready`, without a form: the engine has its name, and an app can find it.
  /// Kotlin answers the app's `open` now, and tells each app's `engine`.
  Future<void> ready() => _say('ready');

  /// `noBrief`, without a form: the app has left no `app.json` that can be read.
  /// The engine has done nothing and will do nothing. Kotlin destroys it, and
  /// starts none again before the app has been there.
  Future<void> noBrief() => _say('noBrief');

  /// `need`: what there is to do, each time that this changes (plan 5C, R4).
  ///
  /// `{need: 'atWork'}`, `{need: 'nothingLeft'}`, or `{need: 'allWait', until:
  /// int, forNetwork: bool}`. `until` is in milliseconds since 1970, and missing
  /// when nothing goes on by itself.
  Future<void> need(EngineNeed need) => _say('need', need.toPlain());

  /// `notice`: all that is to stand in the notifications from now on (plan 5C,
  /// R9), at most once a second.
  ///
  /// `{now: …, finished: …, stopped: …}`, each `{kind: String, title: String,
  /// text: String, share: int, button: String}`. The kind is a [NoticeKind]'s
  /// name. `share` is 0 to 100, and missing for no bar; `button` is the word that
  /// pauses all, and missing for no button.
  /// - `now` is the host's own, silent and there to stay, while its kind is
  ///   `loading` or `waiting`. With the kind `paused` it is nobody's, and can be
  ///   swiped away. **When it is missing, it is taken away.**
  /// - `finished` and `stopped` can be swiped away too. **When one is missing,
  ///   nothing changes there:** it stands as this engine or one before it has
  ///   told it.
  ///
  /// Kotlin itself takes `finished`, `stopped` and a `now` of the kind `paused`
  /// away as soon as SkyStream comes on the screen, whether an engine runs or
  /// not. The app says it all there.
  ///
  /// The last one comes right before the engine has left. And before each `need`
  /// that isn't `atWork` comes what there still is to say: the process may stand
  /// still or end as soon as nothing keeps it. Both also while the screen is off.
  Future<void> notice(DownloadNotices notices) =>
      _say('notice', notices.toPlain());

  /// `left`, without a form: the engine has closed its files, and writes nothing
  /// any more. It comes after a `leave` too, before or after its answer.
  Future<void> left() => _say('left');

  // -- From Kotlin -----------------------------------------------------------

  /// Hears Kotlin from now on:
  /// - `leave`, without a form: the engine closes its files. It is answered when
  ///   that is done, after 12 s at the latest. An error says that the loader had
  ///   to be ended and may still be at a write: the engine is destroyed, and the
  ///   next one waits as after no answer.
  /// - `network`, `{isThere: bool}`: whether the system has a network. `true`
  ///   while there already was one means that it is **another** one now, so it is
  ///   said once for each change, and never just to be sure.
  /// - `pauseAll`, without a form: the button in the notification. It is
  ///   answered when nothing runs any more. An error says that this engine
  ///   leaves and that nothing was paused: the next one has to be told.
  /// - `answers`, without a form: is the loader alive? It is answered when that
  ///   has answered. When no answer comes, it hangs.
  /// - `looks`, `{at: <ScreenLook's name>}`: what the person has before them,
  ///   each time that this changes.
  void listen({
    required Future<bool> Function() leave,
    required void Function({required bool isThere}) network,
    required Future<void> Function() pauseAll,
    required Future<void> Function() answers,
    required void Function(ScreenLook look) looks,
  }) => _channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'leave':
        if (!await leave()) throw PlatformException(code: 'cut');
      case 'network':
        network(isThere: _read(call, 'isThere'));
      case 'pauseAll':
        await pauseAll();
      case 'answers':
        await answers();
      case 'looks':
        looks(ScreenLook.values.byName(_read(call, 'at')));
      case _:
        throw MissingPluginException();
    }
  });

  Future<void> _say(String what, [Map<String, Object?>? form]) async {
    try {
      await _channel.invokeMethod<void>(what, form);
    } on Object {
      // Nobody is there to hear of it, and the films matter more.
    }
  }
}

/// The app's end.
final class AppChannel {
  AppChannel({BinaryMessenger? messenger})
    : _channel = MethodChannel(
        downloadsChannel,
        const StandardMethodCodec(),
        messenger,
      );

  /// The app's own. There is one for all: a Restart inside the app makes the new
  /// root before the old one has let go.
  static final AppChannel app = AppChannel();

  final MethodChannel _channel;

  late final StreamController<bool> _engines = StreamController.broadcast(
    onListen: _listen,
    onCancel: _listen,
  );
  Future<void> Function()? _pauseAll;

  void _listen() => _channel.setMethodCallHandler(
    _engines.hasListener || _pauseAll != null ? _hear : null,
  );

  Future<void> _hear(MethodCall call) async {
    switch (call.method) {
      case 'engine':
        _engines.add(_read(call, 'isThere'));
      case 'pauseAll':
        await (_pauseAll ?? (throw MissingPluginException()))();
      case _:
        throw MissingPluginException();
    }
  }

  /// `open`, without a form: is answered when an engine without a screen is
  /// ready, at once when there is one. Kotlin starts one if it has to, as soon
  /// as the one before has gone. An error, when none got ready within 30 s, or
  /// when none may be started any more ([stopAll]).
  Future<void> open() => _channel.invokeMethod<void>('open');

  /// `stopAll`, without a form: for Factory Reset. The engine and what keeps it
  /// running end, and nothing is planned or started any more in this run of the
  /// process. It is answered within 14 s: `true` when the engine has gone, or
  /// when there was none, and `false` when it wouldn't go.
  Future<bool> stopAll() async =>
      await _channel.invokeMethod<bool>('stopAll') ?? false;

  /// `engine`, `{isThere: bool}`, from Kotlin: an engine without a screen has got
  /// ready, whoever wanted it, or has gone. It is said each time.
  Stream<bool> get engines => _engines.stream;

  /// `pauseAll`, without a form, from Kotlin: the button in the notification was
  /// pressed, and no engine was there to hear it. It is answered when the app has
  /// paused all. After an error, or when nobody listens, the next engine is told.
  ///
  /// The newest to listen hears it. What this gives ends that, unless a newer one
  /// listens by then.
  void Function() onPauseAll(Future<void> Function() pauseAll) {
    _pauseAll = pauseAll;
    _listen();
    return () {
      if (_pauseAll != pauseAll) return;
      _pauseAll = null;
      _listen();
    };
  }
}

/// The field [name] in the form of [call].
T _read<T>(MethodCall call, String name) =>
    (call.arguments as Map<Object?, Object?>)[name] as T;
