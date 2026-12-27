/// A sound and a subtitle that a person chose stay with the title: the player
/// that opens it another day, for any of its episodes and on any source, plays
/// them again.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _show = 'https://site.test/show';

final _series = MultimediaItem(
  title: 'Show',
  url: _show,
  posterUrl: '',
  contentType: MultimediaContentType.series,
  episodes: [
    for (var number = 1; number <= 2; number++)
      Episode(
        name: 'Ep $number',
        url: '$_show/$number',
        season: 1,
        episode: number,
      ),
  ],
);

const _two = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mkv', source: 'A 1080p'),
  StreamResult(url: 'https://b.test/film.mkv', source: 'B 1080p'),
];

/// Has two links of every episode.
class _Plugin extends SkyStreamProvider {
  @override
  String get name => 'Alpha';
  @override
  String get packageName => 'test.alpha';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => _two;
}

/// What stands on each title's row.
class _Kept extends NoHistory {
  final Map<String, ChosenTracks> rows = {};

  @override
  ChosenTracks? tracksOf(String url) => rows[url];
}

/// Notes in [tracks] what it is told to keep.
class _Told extends MuteWatchHistory {
  _Told(this.tracks);

  final List<(String, ChosenTracks)> tracks;

  @override
  Future<void> keepTracks(String url, ChosenTracks tracks) async =>
      this.tracks.add((url, tracks));
}

void main() {
  late FakePlayerEngine engine;
  late _Kept kept;
  late List<(String, ChosenTracks)> told;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    kept = _Kept();
    told = [];
  });
  tearDown(removeEngineMocks);

  TrackInfo track(TrackType type, String language, {bool on = false}) =>
      TrackInfo(
        ref: TrackRef(type, language),
        label: '',
        language: language,
        selected: on,
      );
  TrackInfo audio(String language, {bool on = false}) =>
      track(TrackType.audio, language, on: on);
  TrackInfo text(String language, {bool on = false}) =>
      track(TrackType.text, language, on: on);

  /// What was kept of this title since the last look.
  List<ChosenTracks> keeps() {
    final all = [
      for (final (url, tracks) in told)
        if (url == _show) tracks,
    ];
    expect(all, hasLength(told.length), reason: 'only of this title');
    told.clear();
    return all;
  }

  /// The tracks the engine was asked for since the last look.
  List<String> asked() {
    final tracks = [
      for (final call in engine.calls)
        if (call.startsWith('track:')) call,
    ];
    engine.calls.clear();
    return tracks;
  }

  /// The languages that the engine was to begin with, before it knew the tracks.
  (String, String) firstAskedFor() => (
    engine.lastPreferences!.audioLanguages.first,
    engine.lastPreferences!.subtitleLanguages.first,
  );

  /// The player opens the first episode, of which [chosen] is known.
  Future<void> play(
    WidgetTester tester, {
    ChosenTracks? chosen,
    PlayerSettings settings = const PlayerSettings(),
  }) async {
    if (chosen != null) kept.rows[_show] = chosen;
    await pumpPlayerOn(
      tester,
      engine,
      item: _series,
      episode: _series.episodes!.first,
      videoUrl: _series.episodes!.first.url,
      preloadedStreams: _two,
      settings: settings,
      overrides: [
        activeProviderProvider.overrideWithValue(_Plugin()),
        historyRepositoryProvider.overrideWithValue(kept),
        watchHistoryProvider.overrideWith(() => _Told(told)),
        sourceCheckProvider.overrideWithValue(goneCheck),
      ],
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

  final film = [audio('en', on: true), audio('ja'), text('en'), text('es')];
  const english = PlayerSettings(preferredAudioLanguage: 'en');

  testWidgets(
    'A title that is opened again plays what was chosen in it, before what '
    'Settings ask for, and in its next episode too',
    variant: texturePlatform,
    (tester) async {
      await play(
        tester,
        chosen: (audio: 'ja', subtitle: 'es'),
        settings: english,
      );
      expect(firstAskedFor(), ('jpn', 'spa'));
      await list(tester, film);
      expect(asked(), unorderedEquals(['track:audio:ja', 'track:text:es']));

      unawaited(
        playerHooks(tester).debugSession.pickEpisode(_series.episodes!.last),
      );
      await settle(tester);
      expect(firstAskedFor(), ('jpn', 'spa'));
      await firstFrame(tester, engine);
      engine.calls.clear();
      await list(tester, film);
      expect(asked(), unorderedEquals(['track:audio:ja', 'track:text:es']));
      expect(keeps(), isEmpty, reason: 'nobody chose anything today');
    },
  );

  testWidgets(
    'A source without the language goes by Settings, and the next one has it '
    'again',
    variant: texturePlatform,
    (tester) async {
      await play(
        tester,
        chosen: (audio: 'ja', subtitle: null),
        settings: english,
      );
      await list(tester, [audio('fr', on: true), audio('en')]);
      expect(asked(), ['track:audio:en']);
      await nextSource(tester);
      await list(tester, film);
      expect(asked(), contains('track:audio:ja'));
      expect(keeps(), isEmpty, reason: 'the choice stands as it was');
    },
  );

  testWidgets(
    'Subtitles that were turned off stay off',
    variant: texturePlatform,
    (tester) async {
      await play(tester, chosen: (audio: null, subtitle: '-off'));
      expect(engine.lastPreferences!.subtitles, SubtitleSelection.off);
      await list(tester, [audio('ja', on: true), text('en', on: true)]);
      expect(asked(), ['track:text:${const TrackRef.off(TrackType.text).id}']);
      expect(keeps(), isEmpty);
    },
  );

  testWidgets(
    'What the app chooses by itself is not kept',
    variant: texturePlatform,
    (tester) async {
      await play(
        tester,
        settings: const PlayerSettings(preferredAudioLanguage: 'ja'),
      );
      await list(tester, film);
      expect(asked(), contains('track:audio:ja'));
      await nextSource(tester);
      await list(tester, film);
      expect(keeps(), isEmpty);
    },
  );

  testWidgets(
    'What is chosen here is kept, each by itself, and goes before what was '
    'kept',
    variant: texturePlatform,
    (tester) async {
      await play(tester, chosen: (audio: 'ja', subtitle: '-off'));
      await list(tester, film);
      asked();
      final actions = playerHooks(tester).debugSession.trackActions;
      await actions.selectAudio(film.first);
      expect(keeps(), [(audio: 'en', subtitle: null)]);
      await actions.selectSubtitle(film.last);
      expect(keeps(), [(audio: null, subtitle: 'es')]);
      // Until then it was only looked into.
      await report(tester, engine, position: const Duration(minutes: 5));
      await nextSource(tester);
      await list(tester, [audio('ja', on: true), audio('en'), text('es')]);
      expect(asked(), unorderedEquals(['track:audio:en', 'track:text:es']));
      // Once more, now that the title is stored and has a row to keep them on.
      expect(keeps(), [(audio: 'en', subtitle: 'es')]);
      await actions.disableSubtitles();
      expect(keeps(), [(audio: null, subtitle: '-off')]);
    },
  );

  testWidgets(
    'What is chosen on the phone as the remote is kept like a press here',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await list(tester, film);
      final running = ProviderScope.containerOf(
        tester.element(find.byType(PlayerScreen)),
      ).read(runningFilmProvider).value!;
      final tracks = running.tracks.value;
      running
        ..chooseAudio(tracks.audio.last)
        ..chooseSubtitle(tracks.subtitles.last);
      await settle(tester);
      expect(keeps(), [
        (audio: 'ja', subtitle: null),
        (audio: null, subtitle: 'es'),
      ]);
      running.chooseSubtitle(null);
      await settle(tester);
      expect(keeps(), [(audio: null, subtitle: '-off')]);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
