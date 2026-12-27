import 'dart:async';

import 'package:flutter/services.dart';
import 'package:sky_downloads/sky_downloads.dart' show EngineDisk, RealDisk;
import 'package:skystream/common/downloads/headless/android_door.dart';
import 'package:skystream/common/downloads/headless/engine_channel.dart';
import 'package:skystream/common/downloads/headless/engine_name.dart';
import 'package:skystream/common/downloads/headless/headless.dart';
import 'package:skystream/common/l10n/app_texts.dart' show AssetReader;

/// The messenger of one Flutter engine, whose other end a test plays. All goes
/// through the codec, as on a device.
final class PlayedMessenger extends BinaryMessenger {
  PlayedMessenger(this._onCall);

  /// What Dart asks for.
  final Future<Object?> Function(MethodCall call) _onCall;
  MessageHandler? _handler;

  static const _codec = StandardMethodCodec();

  /// Whether Dart listens.
  bool get isHeard => _handler != null;

  /// Says something to Dart, and gives its answer.
  Future<Object?> call(String method, [Map<String, Object?>? form]) async {
    final answer = await _handler!(
      _codec.encodeMethodCall(MethodCall(method, form)),
    );
    if (answer == null) throw MissingPluginException(method);
    return _codec.decodeEnvelope(answer);
  }

  @override
  Future<ByteData?> send(String channel, ByteData? message) async {
    if (channel != downloadsChannel) throw StateError('Not our channel.');
    try {
      return _codec.encodeSuccessEnvelope(
        await _onCall(_codec.decodeMethodCall(message)),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      return _codec.encodeErrorEnvelope(code: error.code);
    }
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      _handler = handler;

  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    PlatformMessageResponseCallback? callback,
  ) => throw UnsupportedError('Nobody uses it.');
}

/// Kotlin's end of both channels (plan 5C): it starts an engine without a screen
/// and ends it, here in the same isolate.
final class PlayedKotlin {
  PlayedKotlin(this.folder);

  /// The engine's folder.
  final String folder;

  static int _number = 0;

  /// A name of its own for each: they last as long as the process.
  final IsolateName name = IsolateName('played kotlin ${_number++}');

  /// What the app has asked for.
  final List<String> asked = [];

  /// Where an engine reads what the app has left for it.
  EngineDisk disk = const RealDisk();

  /// What reads the engine's texts, or null for its own way to the app's files.
  AssetReader? texts;

  /// Whether the app gets no engine, as when the system allows none now.
  bool isRefusing = false;

  /// All that the engines have said, in order, each with its form.
  final List<(String, Object?)> said = [];

  late final PlayedMessenger _app = PlayedMessenger(_onApp);

  /// The app's channel.
  late final AppChannel channel = AppChannel(messenger: _app);

  AndroidDoor get door => AndroidDoor(channel: channel, name: name);

  /// The channel of the engine that runs, or null when none does.
  PlayedMessenger? engine;
  Future<void>? _starting;

  /// The notices that stand there now, as Kotlin keeps them: one that is done or
  /// has stopped stays until the app is on the screen, whatever engine runs.
  final Map<Object?, Object?> notices = {};

  void _notice(Map<Object?, Object?> form) => notices
    ..remove('now')
    ..addAll(form);

  /// The notice [which] that stands there now: 'now', 'finished' or 'stopped'.
  Map<Object?, Object?>? notice(String which) =>
      notices[which] as Map<Object?, Object?>?;

  Future<Object?> _onApp(MethodCall call) async {
    asked.add(call.method);
    if (call.method != 'open') throw MissingPluginException();
    if (isRefusing) throw PlatformException(code: 'notNow');
    await start();
    return null;
  }

  /// Starts an engine unless there is one, and ends when it is ready.
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    final begun = Completer<bool>();
    final engine = this.engine = PlayedMessenger((call) async {
      said.add((call.method, call.arguments));
      if (call.method == 'notice') _notice(call.arguments as Map);
      if (call.method == 'ready') begun.complete(true);
      if (call.method == 'noBrief') begun.complete(false);
      return null;
    });
    unawaited(
      HeadlessDownloads(
        folder,
        kotlin: HeadlessChannel(messenger: engine),
        disk: disk,
        name: name,
        read: texts,
      ).start(),
    );
    if (!await begun.future) {
      this.engine = null;
      _starting = null;
      throw PlatformException(code: 'noBrief');
    }
    await _tellApp(isThere: true);
  }

  /// Ends the engine, as Kotlin always does.
  Future<void> end() async {
    final engine = this.engine;
    if (engine == null) return;
    this.engine = null;
    await engine.call('leave');
    _starting = null;
    await _tellApp(isThere: false);
  }

  Future<void> _tellApp({required bool isThere}) async {
    if (_app.isHeard) await _app.call('engine', {'isThere': isThere});
  }

  /// Says what the person has before them, if there is an engine to hear it.
  Future<void> looks(ScreenLook look) async {
    if (look == ScreenLook.app) {
      notices.removeWhere(
        (which, it) => which != 'now' || (it! as Map)['kind'] == 'paused',
      );
    }
    await engine?.call('looks', {'at': look.name});
  }
}
