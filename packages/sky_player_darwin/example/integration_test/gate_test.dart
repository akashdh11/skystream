// AetherEngine and libmpv each bring an FFmpeg. These tests see that both live
// in one app and that each calls its own.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1 --log build/qoe/gate.csv
// and here, in example/:
//   flutter test integration_test/gate_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
//
// GATE_FIRST=aether makes the engine before mpv: as a --dart-define, or on a Mac
// in the environment of the built app.
import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';

const _origin = 'http://127.0.0.1:${int.fromEnvironment('QOE_PORT')}';
const _mkv = '$_origin/prog.mkv';

/// `LIBAVCODEC_VERSION_MAJOR` in the headers of FFmpegBuild, the version that
/// Package.swift names.
const _aetherLibavcodec = 63;

/// What tool/libmpv puts into SkyMpv.framework.
const _mpvFfmpeg = '8.1.4';

final _aetherFirst =
    (Platform.environment['GATE_FIRST'] ??
        const String.fromEnvironment('GATE_FIRST')) ==
    'aether';

const _gate = MethodChannel('dev.akash.skyplayer/gate');

/// A Mac never shows what the engine decodes by itself: macOS 27 can freeze the
/// whole display over it (`Router`).
final _noSoftware = Platform.isMacOS;

typedef _Facts = Map<Object?, Object?>;

/// How [player] plays now: its clock, its decoders and what went wrong.
Future<_Facts> _sample(String player) async =>
    (await _samples())[player]! as _Facts;

/// Both players at one moment.
Future<_Facts> _samples() async =>
    (await _gate.invokeMethod<_Facts>('sample'))!;

double _seconds(_Facts sample) => sample['seconds'] as double? ?? 0;

/// Asks [read] until its answer [suits]. Fails with the last answer.
Future<T> _until<T>(
  String what,
  Future<T> Function() read,
  bool Function(T) suits,
) async {
  final waiting = Stopwatch()..start();
  while (true) {
    final it = await read();
    if (suits(it)) return it;
    if (waiting.elapsed > const Duration(minutes: 1)) {
      fail('Waited a minute until $what. Last seen: $it');
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// Sees [player]'s clock run for two seconds: from where it is, and through many
/// values, not in one jump.
Future<_Facts> _playsOn(String player) async {
  final start = _seconds(
    await _until('$player starts', () => _sample(player), (it) {
      expect(it['error'], isNull);
      return _seconds(it) > 0;
    }),
  );
  final clock = <double>{};
  final end = await _until(
    "$player's clock has moved by two seconds",
    () => _sample(player),
    (it) {
      clock.add(_seconds(it));
      return _seconds(it) >= start + 2;
    },
  );
  expect(clock.length, greaterThan(4), reason: 'It jumped: $clock');
  expect(clock, orderedEquals(clock.toList()..sort()));
  return end;
}

/// What a test saw, for the report.
void _note(String line) => debugPrint('GATE $line');

/// libmpv's own libavcodec decodes picture and sound.
void _expectMpvDecodes(_Facts mpv) {
  expect(mpv['problems'], isEmpty);
  expect(mpv['videoDecoder'], 'h264');
  expect(mpv['hardwareDecoder'], 'no');
  expect(mpv['decodedWidth'], 1920);
  expect(mpv['audioDecoder'], 'aac');
  expect(mpv['decodedSampleRate'], isPositive);
  expect(mpv['audioSeconds'], greaterThan(1));
}

/// AetherEngine's own libavcodec decodes picture and sound.
Future<void> _expectAetherDecodes() async {
  final aether = await _until(
    'the engine counts its pictures',
    () => _sample('aether'),
    (it) => (it['framesPerSecond'] as double? ?? 0) > 0,
  );
  _note('aether in software: $aether');
  expect(aether['route'], 'software');
  expect(aether['videoDecoder'], 'libavcodec H264 (SW)');
  expect(aether['audioDecoder'], startsWith('libavcodec AAC'));
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // The simulator turns semantics on at a moment of its own, and the test that
  // runs then would fail. So they are on from the start.
  binding.platformDispatcher.semanticsEnabledTestValue = true;
  const diagnostics = SkyPlayerDarwinDiagnostics();

  Future<Object?> alive() => _gate.invokeMethod<Object?>('alive');

  testWidgets('each player calls its own FFmpeg', (tester) async {
    expect(await alive(), {'aether': false, 'mpv': false});
    String? line;
    if (_aetherFirst) {
      line = await diagnostics.ffmpegLine();
      expect(await alive(), {'aether': true, 'mpv': false});
      await _gate.invokeMethod<void>('makeMpv');
    } else {
      await _gate.invokeMethod<void>('makeMpv');
      expect(await alive(), {'aether': false, 'mpv': true});
      line = await diagnostics.ffmpegLine();
    }
    expect(await alive(), {'aether': true, 'mpv': true});
    final mpv = (await diagnostics.mpvInfo())!;
    _note('${Abi.current()}, first: ${_aetherFirst ? 'aether' : 'mpv'}');
    _note('aether: $line');
    _note('mpv: $mpv');

    expect(line, startsWith('[FFmpeg] libavcodec $_aetherLibavcodec.'));
    expect(line, isNot(contains('ERROR')));
    expect(mpv['mpv'], contains('0.41.0'));
    expect(mpv['ffmpeg'], contains(_mpvFfmpeg));
    expect(mpv['libass'], startsWith('0x01705'));
  });

  for (final file in ['prog.mp4', 'prog.mkv']) {
    testWidgets('AetherEngine plays $file', (tester) async {
      await _gate.invokeMethod<void>('playAether', '$_origin/$file');
      final aether = await _playsOn('aether');
      _note('aether, $file: $aether');
      expect(aether['route'], isIn(['loopback', 'software']));
      await _gate.invokeMethod<void>('stopAether');
    });
  }

  testWidgets('its own libavcodec decodes when it is told to', (tester) async {
    await _gate.invokeMethod<void>('playAetherInSoftware', _mkv);
    await _playsOn('aether');
    await _expectAetherDecodes();
    await _gate.invokeMethod<void>('stopAether');
  }, skip: _noSoftware);

  for (final call in ['playAether', 'playAetherInSoftware']) {
    testWidgets('both play at the same time ($call)', (tester) async {
      await _gate.invokeMethod<void>(call, _mkv);
      await _gate.invokeMethod<void>('playMpv', _mkv);
      final both = [_playsOn('aether'), _playsOn('mpv')];
      await both.wait;
      // Each clock's two seconds could still lie beside the other's: now they
      // are the same ones.
      final from = await _samples();
      double moved(_Facts to, String player) =>
          _seconds(to[player]! as _Facts) - _seconds(from[player]! as _Facts);
      final to = await _until(
        'both clocks have moved',
        _samples,
        (it) => moved(it, 'aether') >= 2 && moved(it, 'mpv') >= 2,
      );
      _note('both: $to');
      _expectMpvDecodes(to['mpv']! as _Facts);
      if (call == 'playAetherInSoftware') await _expectAetherDecodes();
      await _gate.invokeMethod<void>('stopAether');
      await _gate.invokeMethod<void>('stopMpv');
    }, skip: _noSoftware && call == 'playAetherInSoftware');
  }

  testWidgets('each plays once more after the other', (tester) async {
    await _gate.invokeMethod<void>('playAetherInSoftware', _mkv);
    await _playsOn('aether');
    await _expectAetherDecodes();
    await _gate.invokeMethod<void>('stopAether');

    await _gate.invokeMethod<void>('playMpv', _mkv);
    _expectMpvDecodes(await _playsOn('mpv'));
    await _gate.invokeMethod<void>('stopMpv');

    await _gate.invokeMethod<void>('playAether', _mkv);
    await _playsOn('aether');
    await _gate.invokeMethod<void>('stopAether');
  }, skip: _noSoftware);

  testWidgets('no class comes from two images', (tester) async {
    final report = (await _gate.invokeMethod<_Facts>('classes'))!;
    _note('images: ${report['images']}, classes: ${report['classes']}');
    // The check has seen both sides. Of the engine's FFmpeg only the filters
    // have Objective-C code.
    expect(report['images'], containsAll(['SkyMpv', 'AetherLibavfilter']));
    expect(report['twice'], isEmpty);
  });
}
