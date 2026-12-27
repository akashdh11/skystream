/// Tracks that say with a mark what they are, a commentary or the lines of a
/// foreign tongue alone, and have no name that says so: an engine of the port
/// reads the mark from the file, and most files name nothing.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _three = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mkv', source: 'A 1080p'),
  StreamResult(url: 'https://b.test/film.mkv', source: 'B 1080p'),
  StreamResult(url: 'https://c.test/film.mkv', source: 'C 1080p'),
];

void main() {
  late FakePlayerEngine engine;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  TrackInfo track(
    TrackType type,
    String id,
    String language, {
    TrackFlag? mark,
    bool on = false,
    String name = '',
  }) => TrackInfo(
    ref: TrackRef(type, id),
    label: name,
    language: language,
    flags: {?mark},
    selected: on,
  );
  TrackInfo audio(
    String id,
    String language, {
    TrackFlag? mark,
    bool on = false,
  }) => track(TrackType.audio, id, language, mark: mark, on: on);
  TrackInfo text(
    String id,
    String language, {
    TrackFlag? mark,
    bool on = false,
  }) => track(TrackType.text, id, language, mark: mark, on: on);

  /// The tracks the engine was asked for since the last look.
  List<String> asked() {
    final tracks = [
      for (final call in engine.calls)
        if (call.startsWith('track:')) call,
    ];
    engine.calls.clear();
    return tracks;
  }

  Future<void> play(
    WidgetTester tester, {
    PlayerSettings settings = const PlayerSettings(),
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: _three,
      settings: settings,
      overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
    );
    await firstFrame(tester, engine);
    engine.calls.clear();
  }

  /// The engine lists [tracks], and plays on.
  Future<void> list(WidgetTester tester, List<TrackInfo> tracks) async {
    engine.setTracks(tracks);
    await settle(tester);
    await report(tester, engine, position: const Duration(seconds: 2));
    await settle(tester);
  }

  /// The source is gone, and the next one has its picture.
  Future<void> nextSource(WidgetTester tester) async {
    engine.fail(FailureKind.source);
    await settle(tester);
    expect(opens(engine), hasLength(1));
    await firstFrame(tester, engine);
    engine.calls.clear();
  }

  for (final on in [false, true]) {
    testWidgets(
      'Auto turns the full subtitles on, and not the forced ones before them'
      '${on ? ', which the engine had on' : ''}',
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        await list(tester, [
          audio('film', 'ja', on: true),
          // Their language only in the name, or the engine would choose.
          track(
            TrackType.text,
            'forced',
            '',
            name: 'English',
            mark: TrackFlag.forced,
            on: on,
          ),
          track(TrackType.text, 'full', '', name: 'English'),
        ]);
        expect(asked(), ['track:text:full']);
      },
    );
  }

  testWidgets(
    'full subtitles that were picked are not followed by the forced ones of the '
    'next source',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await list(tester, [audio('film', 'ja', on: true), text('full', 'fr')]);
      await playerHooks(tester).debugSession.trackActions
          .selectSubtitle(engine.tracks.last);
      await nextSource(tester);
      await list(tester, [
        audio('film', 'ja', on: true),
        text('forced', 'fr', mark: TrackFlag.forced),
        text('all', 'fr'),
      ]);
      expect(asked(), ['track:text:all']);
    },
  );

  testWidgets(
    'the language of the settings is the film in it, and no commentary the '
    'engine began with',
    variant: texturePlatform,
    (tester) async {
      await play(
        tester,
        settings: const PlayerSettings(preferredAudioLanguage: 'en'),
      );
      await list(tester, [
        audio('talk', 'en', mark: TrackFlag.commentary, on: true),
        audio('film', 'en'),
      ]);
      expect(asked(), ['track:audio:film']);
    },
  );

  testWidgets(
    'the film is not followed by a commentary of the next source',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await list(tester, [audio('film', 'en', on: true), audio('dub', 'fr')]);
      await nextSource(tester);
      await list(tester, [
        audio('dub', 'fr', on: true),
        audio('talk', 'en', mark: TrackFlag.commentary),
        audio('main', 'en'),
      ]);
      expect(asked(), ['track:audio:main']);
    },
  );

  for (final type in [TrackType.audio, TrackType.text]) {
    final what = type == TrackType.audio ? 'sound' : 'subtitles';
    testWidgets(
      'the $what of a source that names no language bring no other language '
      'after it',
      variant: texturePlatform,
      (tester) async {
        final own = [track(type, '1', 'fr', on: true), track(type, '2', 'ja')];
        await play(tester);
        await list(tester, own);
        await nextSource(tester);
        await list(tester, [track(type, '2', '', on: true)]);
        expect(asked(), isEmpty);
        await nextSource(tester);
        final preferences = engine.lastPreferences!;
        expect(
          type == TrackType.audio
              ? preferences.audioLanguages
              : preferences.subtitleLanguages,
          contains('fr'),
        );
        await list(tester, own);
        expect(asked(), isEmpty);
      },
    );
  }
}
