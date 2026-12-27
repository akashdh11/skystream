import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Has the native side answer [method] of the bridge with [answer].
void _answer(WidgetTester tester, String method, Future<Object?> answer) {
  final channel = BasicMessageChannel<Object?>(
    'dev.flutter.pigeon.sky_player_platform_interface.SkyPlayerHostApi.$method',
    SkyPlayerHostApi.pigeonChannelCodec,
  );
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockDecodedMessageHandler(channel, (_) => answer);
  addTearDown(() => messenger.setMockDecodedMessageHandler(channel, null));
}

void main() {
  tearDown(() => SkyPlayerPlatform.factory = null);

  test('registers its engine for the platform', () {
    expect(SkyPlayerPlatform.isRegistered, isFalse);
    SkyPlayerAndroid.registerWith();
    expect(SkyPlayerPlatform.isRegistered, isTrue);
    // The settings page asks before there is a player.
    expect(SkyPlayerPlatform.capabilities, kAndroidInitialCapabilities);
  });

  testWidgets('its engine shows the native player in our surface', (
    tester,
  ) async {
    _answer(tester, 'create', Future.value([7]));
    // The native player hasn't told what it can do yet.
    _answer(tester, 'capabilities', Completer<Object?>().future);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (_) async => null,
    );

    SkyPlayerAndroid.registerWith();
    final engine = SkyPlayerPlatform.create();
    await tester.pumpWidget(Builder(builder: engine.buildSurface));
    await tester.pump();

    expect(engine.capabilities, kAndroidInitialCapabilities);
    final surface = tester.widget<SkyPlayerSurface>(
      find.byType(SkyPlayerSurface),
    );
    expect(surface.playerId, 7);
  });

  testWidgets('shows and empties its disk cache, and forgets the last film', (
    tester,
  ) async {
    const channel = MethodChannel('dev.akash.skyplayer/disk_cache');
    final messenger = tester.binding.defaultBinaryMessenger;
    final asked = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call.method);
      return call.method == 'bytes' ? 1234 : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    expect(await SkyPlayerAndroid.diskCacheBytes(), 1234);
    await SkyPlayerAndroid.clearDiskCache();
    await SkyPlayerAndroid.forgetLastFilm();
    expect(asked, ['bytes', 'clear', 'forget']);
  });

  testWidgets('tells the size of the display itself', (tester) async {
    const channel = MethodChannel('dev.akash.skyplayer/display');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async =>
          call.method == 'size' ? {'width': 3840, 'height': 2160} : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    expect(await SkyPlayerAndroid.displaySize(), const Size(3840, 2160));
  });

  testWidgets('names the picture formats that the device decodes', (
    tester,
  ) async {
    const channel = MethodChannel('dev.akash.skyplayer/decoders');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {
        'avc': {'isHardware': true, 'hasTenBits': false, 'height': 1080},
        'hevc': {'isHardware': true, 'hasTenBits': true, 'height': 2160},
        'av1': {'isHardware': false, 'hasTenBits': false, 'height': null},
        'vvc': {'isHardware': true, 'hasTenBits': true, 'height': 2160},
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    expect(await SkyPlayerAndroid.pictureDecoders(), {
      PictureFormat.avc: const PictureDecoder(
        isHardware: true,
        hasTenBits: false,
        maxHeight: 1080,
      ),
      PictureFormat.hevc: const PictureDecoder(
        isHardware: true,
        hasTenBits: true,
        maxHeight: 2160,
      ),
      PictureFormat.av1: const PictureDecoder(
        isHardware: false,
        hasTenBits: false,
      ),
    });

    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'decoders'),
    );
    await expectLater(
      SkyPlayerAndroid.pictureDecoders(),
      throwsA(isA<PlatformException>()),
    );
  });
}
