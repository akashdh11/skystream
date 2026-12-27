import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'harness.dart';
import 'script.dart';

// `MainActivity.kt` answers.
const _device = MethodChannel('dev.akash.skyplayer.example/device');

/// Gets the device ready for tests. The `main` of every test file begins with
/// it.
void useDevice() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    // As in an app: the screen keeps up by itself, without a pump.
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive
    // An answer that never comes must not hold the device for ever.
    ..defaultTestTimeout = const Timeout(Duration(minutes: 5));
  setUp(() async => _before = await _playersThreads());
}

/// Whether Android says this is a TV.
Future<bool> isTv() async => (await _device.invokeMethod<bool>('isTv'))!;

/// This Android's API level: 28 for Android 9.
Future<int> androidLevel() async => (await _device.invokeMethod<int>('level'))!;

/// This app's own folder on the shared storage. Android makes it at the question.
Future<String> sharedFolder() async =>
    (await _device.invokeMethod<String>('sharedFolder'))!;

/// Whether this Android has a Cronet of its own.
Future<bool> hasCronet() async =>
    (await _device.invokeMethod<bool>('hasCronet'))!;

/// Has the device's sound decoders fail from now on, or no longer. FFmpeg's go
/// on.
Future<void> failSound(bool on) => _device.invokeMethod<void>('failSound', on);

/// Opens the gate of the pictures on the seek bar for the players that are made
/// from now on, or shuts it.
Future<void> openSeekPreviews(bool isOpen) =>
    _device.invokeMethod<void>('openSeekPreviews', isOpen);

/// Has the engine believe that the display has these rates too, or only its own
/// again. An emulator has one, and nothing to choose from.
Future<void> pretendRates(List<double>? rates) => _device.invokeMethod<void>(
  'pretendRates',
  rates == null ? null : Float64List.fromList(rates),
);

/// The display mode that the app's window asks for: 0 for none, 1001 for the
/// first of [pretendRates], and so on.
Future<int> askedMode() async =>
    (await _device.invokeMethod<int>('askedMode'))!;

/// All threads of the app's process that Java knows, by their numbers.
Future<Map<int, String>> _threads() async =>
    (await _device.invokeMapMethod<int, String>('threads'))!;

/// Their names.
Future<List<String>> threads() async => [...(await _threads()).values];

/// The players' threads when this test began.
var _before = <int, String>{};

/// Every thread of a player that Java knows, by its number. Those of the network
/// stack stay for a while, for the next open. And Media3 has one for all players,
/// which it keeps "for the lifetime of the application" (`BackgroundExecutor`).
Future<Map<int, String>> _playersThreads() async =>
    (await _threads())..removeWhere(
      (_, name) =>
          !name.startsWith('SkyPlayer playback') &&
              !name.startsWith('SkyPlayer open') &&
              !name.startsWith('ExoPlayer') ||
          name == 'ExoPlayer:BackgroundExecutor',
    );

/// Waits until no thread is left of a player that this test had. One from before
/// is told of and no more: a decoder that hangs keeps its player's threads for
/// ever, and that must not count against every test after it.
Future<void> nothingRuns() async {
  var left = <int, String>{};
  await waitUntil(() async {
    left = await _playersThreads();
    return left.keys.every(_before.containsKey);
  }, orSay: () => 'still there: ${left.values}');
  if (left.isNotEmpty) debugPrint('THREADS of a test before: ${left.values}');
}

/// How long each call to the bridge `timed` held up the main thread since the
/// last time this was asked, by the call's name.
Future<Map<String, List<Duration>>> times() async => {
  for (final MapEntry(key: call, value: micros)
      in (await _device.invokeMapMethod<String, List<Object?>>('times'))!
          .entries)
    call: [for (final it in micros) Duration(microseconds: it! as int)],
};

/// What Android's own reader finds in the film at [uri] at each of [places], as a
/// very small PNG: the keyframe next to it.
Future<List<Uint8List>> framesOf(Uri uri, List<Duration> places) async =>
    (await _device.invokeListMethod<Uint8List>('framesOf', {
      'uri': '$uri',
      'placesMs': [for (final it in places) it.inMilliseconds],
    }))!;

/// What the player shows as subtitles now: the text of each cue, or `picture` and
/// its size.
Future<List<String>> subtitles() async =>
    (await _device.invokeListMethod<String>('subtitles'))!;

/// What subtitles cost the main thread since the last time this was asked, as
/// processor time: each change of what shows, and the frame drawn after it. The
/// first call begins to measure.
Future<({List<Duration> changes, List<Duration> frames})>
subtitleCosts() async {
  final costs = (await _device.invokeMapMethod<String, List<Object?>>(
    'subtitleCosts',
  ))!;
  List<Duration> all(String name) => [
    for (final it in costs[name]!) Duration(microseconds: it! as int),
  ];
  return (changes: all('changes'), frames: all('frames'));
}

/// Has `tool/accept.sh` take a picture of the screen, and waits until it has.
/// It is in `build/accept/SERIAL/shots/`.
Future<void> takeShot(String name) async {
  final id = '$name-${DateTime.now().millisecondsSinceEpoch}';
  for (var i = 0; i < 100; i++) {
    // Again now and then: the script may have read half a line.
    if (i % 25 == 0) await askScript('SHOT', id);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final said = await Process.run('getprop', ['debug.sky.shot']);
    if ('${said.stdout}'.trim() == id) return;
  }
  fail('Nobody took the picture $name');
}

/// Has `tool/leave.sh` take the app off the screen for [away], by one of its ways
/// ([how]), and waits until it is back. [whileAway] is called once it is gone. Behind
/// the list of apps Android may leave it on the screen, see [hasLeft].
Future<void> leaveApp(
  String how,
  Duration away, {
  FutureOr<void> Function()? whileAway,
}) async {
  AppLifecycleState? now() => WidgetsBinding.instance.lifecycleState;
  final id = DateTime.now().millisecondsSinceEpoch;
  await askScript('LEAVE', '$how-${away.inSeconds}-$id');
  Future<void> until(bool Function() isSo, Duration limit) async {
    final waited = Stopwatch()..start();
    while (!isSo()) {
      if (waited.elapsed > limit) fail('The app is ${now()} on its trip $how');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  if (how == 'recents') {
    await Future<void>.delayed(away);
  } else {
    await until(() => hasLeft, const Duration(seconds: 30));
  }
  await whileAway?.call();
  await until(
    () => now() == AppLifecycleState.resumed,
    away + const Duration(seconds: 60),
  );
}

/// Whether the app is off the screen.
bool get hasLeft => switch (WidgetsBinding.instance.lifecycleState) {
  AppLifecycleState.paused || AppLifecycleState.hidden => true,
  _ => false,
};

/// Has the app go into picture-in-picture. Tells whether Android does it.
Future<bool> goSmall() async => (await _device.invokeMethod<bool>('goSmall'))!;

/// Has `tool/leave.sh` bring the app back from there to its whole size.
Future<void> goBig() async {
  await askScript('LEAVE', 'big-0-${DateTime.now().millisecondsSinceEpoch}');
  final waited = Stopwatch()..start();
  while (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
    if (waited.elapsed > const Duration(seconds: 30)) fail('It stays small');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// What Media3 has counted of the newest player's pictures so far. [taken] went
/// into the decoder, and [leftOut] didn't: no other picture needs those. Of
/// what came out again [unseen] were on the way to a place, and [shown] after.
Future<({int taken, int leftOut, int unseen, int shown})> pictures() async {
  final counts = (await _device.invokeMapMethod<String, int>('pictures'))!;
  int of(String name) => counts['${name}BufferCount'] ?? 0;
  return (
    taken: of('queuedInput'),
    leftOut: of('skippedInput'),
    unseen: of('skippedOutput'),
    shown: of('renderedOutput'),
  );
}

/// What the app's process holds, in bytes. The Java heap is measured after a
/// collection.
Future<({int javaHeap, int pss})> memory() async {
  final memory = (await _device.invokeMapMethod<String, int>('memory'))!;
  return (javaHeap: memory['javaHeap']!, pss: memory['pss']!);
}

/// Has native code hold the main thread up again and again, or no longer.
Future<void> holdUpMainThread(bool on) =>
    _device.invokeMethod<void>('holdUp', on);
