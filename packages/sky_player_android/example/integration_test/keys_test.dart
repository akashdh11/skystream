import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// The end of an open that can't play: never later than this.
const _patience = Duration(seconds: 40);

/// ClearKey on the device's own `MediaDrm`: two minutes of DASH, picture and
/// sound encrypted with one key (`dash_ck1`) or with one each (`dash_ck2`).
///
/// The keys come from the origin. They are never given to an `expect`, which
/// would print them.
void main() {
  useDevice();

  testWidgets('A08: one key for picture and sound', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_channel('a08', 'dash_ck1', await _keys('dash_ck1')));
    await _expectPictureAndSound(player);
    await player.engine.seekTo(_second * 70);
    await player.until(
      'on again',
      (it) => it.clock.playing && it.clock.now >= _second * 73,
    );
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('A09: a key each for picture and sound', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_channel('a09', 'dash_ck2', await _keys('dash_ck2')));
    await _expectPictureAndSound(player);
    await player.engine.seekTo(_second * 70);
    await player.until(
      'on again',
      (it) => it.clock.playing && it.clock.now >= _second * 73,
    );
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('A08 without its keys, and with nonsense for one', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    final keys = await _keys('dash_ck1');
    final none = {
      'without': const <String, String>{},
      'nonsense': {for (final id in keys.keys) id: 'nonsense'},
    };
    for (final MapEntry(key: what, value: keys) in none.entries) {
      await player.open(_channel('a08-$what', 'dash_ck1', keys));
      final failed = await player.event<Failed>(limit: _patience);
      debugPrint('KEYS $what: $failed');
      expect(failed.kind, FailureKind.drm);
      expect(failed.recoverable, isFalse);
    }
  });

  testWidgets('A08 with a wrong key ends, and never hangs', (tester) async {
    final player = await Harness.start(tester);
    final keys = await _keys('dash_ck1');
    await player.open(
      _channel('a08-wrong', 'dash_ck1', {
        for (final id in keys.keys) id: 'ab' * 16,
      }),
    );
    final asked = Stopwatch()..start();
    final failed = await player.event<Failed>(
      where: (it) => !it.recoverable,
      limit: _patience,
    );
    debugPrint('KEYS wrong: $failed after ${asked.elapsedMilliseconds} ms');
    expect(failed.kind, isIn([FailureKind.drm, FailureKind.decoder]));
  });

  testWidgets('a key for another ID, and one of two, is a missing key', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    final one = await _keys('dash_ck1');
    final both = await _keys('dash_ck2');
    final some = {
      'of another ID': ('dash_ck1', {'3' * 32: one.values.first}),
      "only the picture's": ('dash_ck2', _only(both, both.keys.first)),
      "only the sound's": ('dash_ck2', _only(both, both.keys.last)),
    };
    for (final MapEntry(key: what, value: (path, keys)) in some.entries) {
      final tag = 'some-${some.keys.toList().indexOf(what)}';
      await player.open(_channel(tag, path, keys));
      final failed = await player.event<Failed>(
        where: (it) => !it.recoverable,
        limit: _patience,
      );
      debugPrint('KEYS $what: $failed');
      expect(failed.kind, FailureKind.drm, reason: what);
    }
  });

  testWidgets("upper case, dashes and nonsense don't spoil the right key", (
    tester,
  ) async {
    final player = await Harness.start(tester);
    final keys = await _keys('dash_ck1');
    await player.open(
      _channel('a08-odd', 'dash_ck1', {
        'nonsense': 'nonsense',
        for (final MapEntry(key: id, value: key) in keys.entries)
          _withDashes(id): key.toUpperCase(),
        '4' * 32: 'too short',
      }),
    );
    await _expectPictureAndSound(player);
  });

  testWidgets('a manifest that names no key ID, or other schemes only', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    final keys = await _keys('dash_ck1');
    const others =
        '<ContentProtection '
        'schemeIdUri="urn:uuid:edef8ba9-79d6-4ace-a3c8-27dcd51d21ed"/>'
        '<ContentProtection '
        'schemeIdUri="urn:uuid:9a04f079-9840-4286-ab92-e65be0885f95"/>';
    const common =
        '<ContentProtection '
        'schemeIdUri="urn:mpeg:dash:mp4protection:2011" value="cenc"';
    final said = {
      'no ID': '$common/>',
      'zeros': '$common cenc:default_KID="${_withDashes('0' * 32)}"/>',
      'others only': others,
      'all three': '$common/>$others',
    };
    for (final MapEntry(key: what, value: protection) in said.entries) {
      final tag = 'said-${said.keys.toList().indexOf(what)}';
      final server = await _serveManifest(tag, protection);
      await player.open(
        RemoteSource(
          uri: Uri.parse('http://127.0.0.1:${server.port}/manifest.mpd'),
          mediaType: MediaType.dash,
          drm: DrmScheme.clearKey,
          clearKeys: keys,
        ),
      );
      debugPrint('KEYS with a manifest that says $what');
      await _expectPictureAndSound(player);
    }
  });

  testWidgets('ten opens in a row each have a session', (tester) async {
    final player = await Harness.start(tester);
    final keys = await _keys('dash_ck2');
    for (var turn = 1; turn <= 10; turn++) {
      await player.open(_channel('ten-$turn', 'dash_ck2', keys));
      await player.until(
        'playing for the ${turn}th time',
        (it) => it.clock.playing && it.clock.now >= _second,
      );
    }
    expect(player.said.whereType<Failed>(), isEmpty);
  });
}

RemoteSource _channel(String tag, String path, Map<String, String> keys) =>
    RemoteSource(
      uri: mediaUri(tag, 'accept/$path/manifest.mpd'),
      mediaType: MediaType.dash,
      drm: keys.isEmpty ? DrmScheme.none : DrmScheme.clearKey,
      clearKeys: keys,
    );

/// The keys of the channel at [path]. Nothing may print them.
Future<Map<String, String>> _keys(String path) async {
  final all = await fetchText(mediaUri('keys', 'accept/keys.json'));
  final keys = (jsonDecode(all!) as Map<String, Object?>)[path];
  return (keys! as Map<String, Object?>).cast();
}

Map<String, String> _only(Map<String, String> keys, String id) => {
  id: keys[id]!,
};

String _withDashes(String id) => [
  id.substring(0, 8),
  id.substring(8, 12),
  id.substring(12, 16),
  id.substring(16, 20),
  id.substring(20),
].join('-').toUpperCase();

/// Serves the manifest of `dash_ck1` on the device itself, with [protection] in
/// place of what it says of its keys. Its media come from the origin.
Future<HttpServer> _serveManifest(String tag, String protection) async {
  final uri = mediaUri(tag, 'accept/dash_ck1/manifest.mpd');
  final theirs = await fetchText(uri);
  final manifest = theirs!
      .replaceAll(RegExp('<ContentProtection[^>]*/>'), protection)
      .replaceFirst('<Period', '<BaseURL>${uri.resolve('.')}</BaseURL><Period');
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) {
    request.response
      ..headers.contentType = ContentType('application', 'dash+xml')
      ..write(manifest);
    unawaited(request.response.close());
  });
  return server;
}

Future<void> _expectPictureAndSound(Harness player) async {
  await player.until(
    '5 s in',
    (it) => it.clock.playing && it.clock.now >= _second * 5,
  );
  expect(player.engine.current.videoWidth, 1920);
  for (final type in [TrackType.video, TrackType.audio]) {
    final decoder = await player.event<DecoderSelected>(
      where: (it) => it.type == type,
    );
    debugPrint('KEYS: ${type.name} by ${decoder.name}, ${decoder.hardware}');
    // It has no way to a key.
    expect(decoder.name, isNot(startsWith('ffmpeg')));
  }
  expect(player.said.whereType<Failed>(), isEmpty);
}
