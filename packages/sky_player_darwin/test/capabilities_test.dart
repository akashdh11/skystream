import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Holds the table the Swift core is tested against: a line for each field, and
/// its first value is the one of "general", while nothing is open.
const _swiftTest =
    'darwin/sky_player_darwin/Tests/SkyPlayerCoreTests/CapabilityTableTests.swift';

/// What the letters of that column stand for in the build we plan.
const _planned = {'M': 'true', 'D': 'false'};

Map<String, String> _general() {
  final lines = File(_swiftTest).readAsLinesSync();
  final head = lines.indexWhere((line) => line.trim().startsWith('field '));
  return {
    for (final line in lines.skip(head + 1).takeWhile((l) => l.trim() != '"""'))
      if (line.trim().split(RegExp(' +')) case [final field, final value, ...])
        field: _planned[value] ?? value,
  };
}

/// [value] as the bridge carries it.
Object? _typed(String field, String value) => switch (field) {
  'name' => value,
  'headers' => HeaderSupportMessage.values.byName(value),
  'videoSelection' => VideoSelectionMessage.values.byName(value),
  'decoderModes' => [
    for (final mode in value.split(',')) DecoderModeMessage.values.byName(mode),
  ],
  'videoFits' => [
    for (final fit in value.split(',')) VideoFitMessage.values.byName(fit),
  ],
  'audioDelayMostMs' => int.tryParse(value),
  'subtitleStyleFields' when value == '-' => <SubtitleStyleFieldMessage>[],
  'minRate' || 'maxRate' || 'maxVolume' => double.parse(value),
  _ => bool.parse(value),
};

List<Object?> _fields(EngineCapabilities capabilities) =>
    // They are there to be compared with, not to be read by an engine.
    // ignore: invalid_use_of_protected_member
    capabilities.fields;

void main() {
  test('the constant says what the Swift core says while nothing is open', () {
    final general = _general();
    final message = CapabilitiesMessage.decode([
      for (final MapEntry(key: field, :value) in general.entries)
        _typed(field, value),
    ]);
    // A message prints its fields by name and in order.
    final names = [
      for (final match in RegExp(r'(\w+): ').allMatches('$message')) match[1],
    ];
    expect(general.keys, names, reason: 'a line for each field of the message');

    final expected = capabilitiesFromMessage(message);
    for (final (i, name) in names.indexed) {
      expect(
        _fields(darwinGeneralCapabilities)[i],
        _fields(expected)[i],
        reason: name,
      );
    }
    // With the two flags that no message has.
    expect(darwinGeneralCapabilities, expected);
  });

  test('an engine says it until its native player has answered', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    addTearDown(() => SkyPlayerPlatform.factory = null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler(
      'dev.flutter.pigeon.sky_player_platform_interface.SkyPlayerHostApi.create',
      (_) => Completer<ByteData?>().future,
    );

    SkyPlayerDarwin.registerWith();

    expect(SkyPlayerPlatform.create().capabilities, darwinGeneralCapabilities);
  });
}
