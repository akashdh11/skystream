/// What the player's rows of Settings may ask of a device: which of them each
/// engine has.
library;

import 'dart:async' show Completer;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/player/player_row_facts.dart';
import 'package:skystream/core/providers/device_info_provider.dart'
    show DeviceProfile, deviceProfileProvider;

import '../../support/new_engines.dart';

DeviceFacts _device({
  bool tv = false,
  bool desktop = false,
  bool lowRam = false,
}) => DeviceFacts(
  isTv: tv,
  isDesktopOs: desktop,
  osLowRamFlag: lowRam,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// What an engine may have beyond the rows that all of them share.
({
  bool passthrough,
  bool toneMapping,
  bool deinterlace,
  bool night,
  bool background,
})
_more(PlayerRowFacts facts) => (
  passthrough: facts.audioPassthrough,
  toneMapping: facts.toneMapping,
  deinterlace: facts.deinterlace,
  night: facts.nightMode,
  background: facts.backgroundAudio,
);

void main() {
  test('an engine: louder than recorded, a buffer and a decoder to choose '
      'where it has them, no choice of a decoder on an Apple device, and no '
      'volume or picture-in-picture button on a TV', () {
    final phone = _device();
    final tv = _device(tv: true);
    final desktop = _device(desktop: true);
    const none = DecodingChoice.none;
    const onOff = DecodingChoice.onOff;
    const modes = DecodingChoice.modes;
    for (final (device, platform, boost, buffer, decoding, volume, pip) in [
      (phone, TargetPlatform.android, true, true, modes, true, true),
      (tv, TargetPlatform.android, true, true, modes, false, false),
      (phone, TargetPlatform.iOS, false, false, none, true, true),
      (tv, TargetPlatform.iOS, false, false, none, false, false),
      (desktop, TargetPlatform.macOS, false, false, none, true, true),
      (desktop, TargetPlatform.windows, true, true, onOff, true, false),
      (desktop, TargetPlatform.linux, true, true, onOff, true, false),
    ]) {
      final facts = PlayerRowFacts.of(
        newEngineOn(platform),
        device,
        platform,
        turns: true,
      );
      final where = '$platform, tv ${device.isTv}';
      expect(
        (
          facts.boost,
          facts.bufferSize,
          facts.decoding,
          facts.volumeButton,
          facts.pipButton,
        ),
        (boost, buffer, decoding, volume, pip),
        reason: where,
      );
      final touch = device == phone;
      expect(
        (facts.gestures, facts.rotateButton),
        (touch, touch),
        reason: where,
      );
      // Leaving the app on a computer leaves its window where it is.
      expect(facts.pipOnLeaving, pip && touch, reason: where);
    }
  });

  test('an engine: night mode everywhere, '
      'passthrough on a TV, playing behind other apps on a phone or a tablet, '
      'and tone mapping and deinterlacing on Windows and Linux', () {
    final phone = _device();
    final tv = _device(tv: true);
    final desktop = _device(desktop: true);
    for (final (device, platform, passthrough, background, picture) in [
      (phone, TargetPlatform.android, false, true, false),
      (tv, TargetPlatform.android, true, false, false),
      (phone, TargetPlatform.iOS, false, true, false),
      (tv, TargetPlatform.iOS, false, false, false),
      (desktop, TargetPlatform.macOS, false, false, false),
      (desktop, TargetPlatform.windows, false, false, true),
      (desktop, TargetPlatform.linux, false, false, true),
    ]) {
      final facts = PlayerRowFacts.of(
        newEngineOn(platform),
        device,
        platform,
        turns: true,
      );
      expect(_more(facts), (
        passthrough: passthrough,
        toneMapping: picture,
        deinterlace: picture,
        night: true,
        background: background,
      ), reason: '$platform, tv ${device.isTv}');
    }
  });

  test('nothing plays behind other apps without the system\'s controls, which '
      'are what pauses it there', () {
    for (final (plays, controls) in [(true, false), (false, true)]) {
      final facts = PlayerRowFacts.of(
        newEngineOn(TargetPlatform.android)
            .copyWith(backgroundAudio: plays, mediaSession: controls),
        _device(),
        TargetPlatform.android,
        turns: true,
      );
      expect(facts.backgroundAudio, isFalse);
    }
  });

  test('Android gets a switch for an engine with two ways to decode', () {
    final facts = PlayerRowFacts.of(
      const EngineCapabilities(
        name: 'two',
        decoderModes: {DecoderMode.auto, DecoderMode.swPlusHw},
      ),
      _device(),
      TargetPlatform.android,
      turns: true,
    );
    expect(facts.decoding, DecodingChoice.onOff);
  });

  test('what an engine brings: pictures over the seek bar where a finger drags '
      'it, and numbers everywhere', () {
    for (final (device, pictures) in [
      (_device(), true),
      (_device(tv: true), false),
      (_device(desktop: true), false),
    ]) {
      PlayerRowFacts of({required bool has}) => PlayerRowFacts.of(
        EngineCapabilities(name: 'one', seekPreviews: has, stats: has),
        device,
        TargetPlatform.android,
        turns: true,
      );
      final (without, with_) = (of(has: false), of(has: true));
      expect((without.seekPictures, without.stats), (false, false));
      expect((with_.seekPictures, with_.stats), (pictures, true));
      expect(with_, isNot(without));
    }
  });

  test('an engine with one way to decode, or none, has no choice of it', () {
    for (final modes in [
      <DecoderMode>{},
      {DecoderMode.auto},
    ]) {
      final facts = PlayerRowFacts.of(
        EngineCapabilities(name: 'one', decoderModes: modes),
        _device(),
        TargetPlatform.android,
        turns: false,
      );
      expect(
        (facts.decoding, facts.rotateButton),
        (DecodingChoice.none, false),
      );
    }
  });

  test('a device with little memory is offered no large buffer', () {
    for (final lowRam in [true, false]) {
      final facts = PlayerRowFacts.of(
        newEngineOn(TargetPlatform.android),
        _device(tv: true, lowRam: lowRam),
        TargetPlatform.android,
        turns: true,
      );
      expect(facts.largeBuffers, !lowRam);
    }
  });

  test("a subtitle's looks are the engine's where it draws them, and all of "
      'them where the app does', () {
    const bold = {SubtitleStyleField.bold};
    for (final (draws, fields) in [
      (true, bold),
      (false, SubtitleStyleField.values.toSet()),
    ]) {
      final facts = PlayerRowFacts.of(
        EngineCapabilities(
          name: 'one',
          rendersTextSubtitles: draws,
          subtitleStyleFields: bold,
        ),
        _device(),
        TargetPlatform.android,
        turns: true,
      );
      expect(facts.subtitleStyle, fields);
    }
  });

  test('the facts are those of the engine that is registered, and none that '
      'an engine brings where none is', () {
    addTearDown(() => SkyPlayerPlatform.factory = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    PlayerRowFacts facts() => ProviderContainer.test(
      overrides: [
        deviceFactsProvider.overrideWithValue(_device(desktop: true)),
        deviceProfileProvider.overrideWith(
          (_) async => const DeviceProfile(obeysOrientationRequests: true),
        ),
      ],
    ).read(playerRowFactsProvider);

    List<bool> brought(PlayerRowFacts facts) => [
      facts.boost,
      facts.bufferSize,
      facts.toneMapping,
      facts.deinterlace,
      facts.nightMode,
      facts.stats,
    ];
    final none = facts();
    expect(brought(none), everyElement(isFalse));
    expect(none.decoding, DecodingChoice.none);

    SkyPlayerPlatform.register(
      () => throw UnimplementedError(),
      capabilities: newEngineOn(TargetPlatform.windows),
    );
    final its = facts();
    expect(brought(its), everyElement(isTrue));
    expect(its.decoding, DecodingChoice.onOff);
  });

  test('there is no Rotate row until the device has said that it turns, and '
      'nobody is told again of what they know', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final turns in [true, false]) {
      final profile = Completer<DeviceProfile>();
      final container = ProviderContainer.test(
        overrides: [
          deviceFactsProvider.overrideWithValue(_device()),
          deviceProfileProvider.overrideWith((_) => profile.future),
        ],
      );
      final told = <PlayerRowFacts>[];
      container.listen(
        playerRowFactsProvider,
        (_, facts) => told.add(facts),
        fireImmediately: true,
      );
      expect(told.single.rotateButton, isFalse);
      expect(told.single.gestures, isTrue);

      profile.complete(DeviceProfile(obeysOrientationRequests: turns));
      await pumpEventQueue();
      expect(told.last.rotateButton, turns);
      expect(told, hasLength(turns ? 2 : 1));
    }
  });

  test('no row speaks of the small window where Android has none', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final has in [true, false]) {
      final container = ProviderContainer.test(
        overrides: [
          deviceFactsProvider.overrideWithValue(_device()),
          deviceProfileProvider.overrideWith(
            (_) async => DeviceProfile(hasSmallWindow: has),
          ),
        ],
      );
      container.listen(playerRowFactsProvider, (_, _) {});
      await pumpEventQueue();
      final facts = container.read(playerRowFactsProvider);
      expect(facts.pipButton, has);
      expect(facts.pipOnLeaving, has);
    }
  });
}
