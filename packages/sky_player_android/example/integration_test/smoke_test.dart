import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

/// Whether all that the other device tests need is there: the engine by itself,
/// its surface, the origin and the device's own answers.
void main() {
  useDevice();

  testWidgets('the engine is on screen and takes a source', (tester) async {
    final player = await Harness.start(tester);
    final source = RemoteSource(
      uri: mediaUri('smoke', 'prog.mp4'),
      mediaType: MediaType.progressive,
    );
    await player.open(source);
    // Dart says `opening` first. Only the native player names its route.
    await player.until(
      'opening',
      (it) => it.state == PlaybackState.opening && it.route == 'media3',
    );
    await waitUntil(
      () => find.byType(AndroidViewSurface).evaluate().isNotEmpty,
      orSay: () => 'no surface',
    );
  });

  testWidgets('the native side has the capabilities Dart starts with', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    final native = await player.engine.capabilitiesFor(
      LocalSource(Uri.parse('file:///none.mp4')),
    );
    // What depends on the device comes from there.
    final isPhone = !await isTv();
    final here = kAndroidInitialCapabilities.copyWith(
      preload: isPhone,
      seekPreviews: isPhone,
    );
    // Field by field, to see which one differs.
    // ignore: invalid_use_of_protected_member
    expect(native.fields, here.fields);
  });

  testWidgets('the origin answers and keeps a log', (tester) async {
    final start = await resetOrigin();
    await tellOrigin('rate', {'kbps': '0'});
    expect(await requestsSince(start), isEmpty);
  });

  testWidgets('a reset ends a live feed', (tester) async {
    final client = HttpClient();
    addTearDown(client.close);
    Future<int> askForIt() async {
      final playlist = mediaUri('smoke', 'live/index.m3u8');
      final response = await (await client.getUrl(playlist)).close();
      await response.drain<void>();
      return response.statusCode;
    }

    await tellOrigin('live', {'kind': 'hls', 'secs': '60'});
    await waitUntil(
      () async => await askForIt() == HttpStatus.ok,
      orSay: () => 'the origin has no live feed',
    );
    await resetOrigin();
    expect(await askForIt(), HttpStatus.notFound);
  });

  testWidgets('the device tells what it is and what the app holds', (
    tester,
  ) async {
    expect(await isTv(), isA<bool>());
    final held = await memory();
    expect(held.javaHeap, greaterThan(1 << 20));
    expect(held.pss, greaterThan(held.javaHeap));
  });
}
