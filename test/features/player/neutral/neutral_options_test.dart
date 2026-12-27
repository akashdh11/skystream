/// What the viewer picked in Settings reaches the engine: with the next video
/// that opens, and never in the middle of one.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings;

import '../../../app/support/test_preferences.dart';
import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

const _sources = <StreamResult>[
  StreamResult(url: 'https://a.test/show/master.m3u8', source: 'A'),
  StreamResult(url: 'https://b.test/show/master.m3u8', source: 'B'),
  StreamResult(url: 'https://c.test/show/master.m3u8', source: 'C'),
];

void main() {
  late FakePlayerEngine engine;
  late Preferences preferences;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    // As the app has it: the rows' facts are those of the registered engine.
    SkyPlayerPlatform.register(() => engine, capabilities: engine.capabilities);
  });
  tearDown(() {
    SkyPlayerPlatform.factory = null;
    removeEngineMocks();
  });

  /// A film opens over what is [stored].
  Future<void> open(
    WidgetTester tester, {
    Map<String, Object> stored = const {},
    bool tv = false,
    PlayerSettings settings = const PlayerSettings(),
  }) async {
    preferences = await testPreferences(stored);
    await pumpPlayerOn(
      tester,
      engine,
      isTv: tv,
      preloadedStreams: _sources,
      settings: settings,
      overrides: [preferencesProvider.overrideWithValue(preferences)],
    );
    await firstFrame(tester, engine);
  }

  List<String> background() => [
    for (final call in engine.calls)
      if (call.startsWith('background:')) call,
  ];

  testWidgets(
    'with nothing picked the engine is asked for nothing special',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      await open(tester);
      expect(engine.lastOptions, const EngineOptions(seekPreviews: true));
      expect(engine.lastBudget!.maxBuffer, isNot(const Duration(minutes: 30)));
      expect(background(), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final (key, value, tv, options)
      in <(String, Object, bool, EngineOptions)>[
        (
          'player_decoder_mode',
          'hwOnly',
          true,
          const EngineOptions(decoderMode: DecoderMode.hwOnly),
        ),
        (
          'player_audio_passthrough',
          'off',
          true,
          const EngineOptions(passthrough: PassthroughMode.off),
        ),
        (
          'player_night_mode',
          true,
          true,
          const EngineOptions(compressor: AudioCompressor()),
        ),
        (
          'player_tone_mapping',
          'hable',
          true,
          const EngineOptions(toneMapping: ToneMapping.hable),
        ),
        (
          'player_deinterlace',
          'on',
          true,
          const EngineOptions(deinterlace: DeinterlaceMode.on),
        ),
      ]) {
    testWidgets(
      '$key reaches the engine as the film opens',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        await open(tester, stored: {key: value}, tv: tv);
        expect(engine.lastOptions, options);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'the length of the buffer reaches the budget',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      await open(tester, stored: const {'player_buffer_seconds': 1800});
      expect(engine.lastBudget!.maxBuffer, const Duration(minutes: 30));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the engine is told to play behind other apps before the film opens',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      await open(tester, stored: const {'player_background_audio': true});
      expect(background(), ['background:true']);
      expect(
        engine.calls.indexOf('background:true'),
        lessThan(engine.calls.indexWhere((call) => call.startsWith('open:'))),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'what is changed while a film plays waits for the next one',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      await open(tester);
      final given = engine.lastOptions;
      engine.calls.clear();
      await preferences.setRaw('player_night_mode', true);
      await preferences.setRaw('player_background_audio', true);
      await settle(tester);
      expect(engine.lastOptions, given);
      expect([
        for (final call in engine.calls)
          if (call.startsWith('configure') || call.startsWith('background'))
            call,
      ], isEmpty);

      // The next source is an open of its own.
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(engine.lastOptions!.compressor, const AudioCompressor());
      expect(background(), ['background:true']);

      engine.calls.clear();
      await preferences.setRaw('player_background_audio', false);
      await settle(tester);
      expect(background(), isEmpty);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(background(), ['background:false']);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
