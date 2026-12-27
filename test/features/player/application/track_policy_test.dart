/// The rules that choose tracks, without a screen: when they act, and when an
/// answer of the engine counts no more. What they come to for a viewer is in
/// `subtitle_default_test.dart`, `preferred_audio_language_test.dart` and
/// `track_survives_reopen_test.dart`.
library;

import 'dart:convert' show utf8;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/side_car_fetch.dart';
import 'package:skystream/features/player/application/subtitle_languages_provider.dart';
import 'package:skystream/features/player/application/track_policy.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart'
    show SideCarStatus;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

final class _Attempt implements PlayingAttempt {
  @override
  int generation = 1;
  @override
  bool handedToEngine = true;
  @override
  bool sawFrames = false;
  @override
  String? attemptStreamUrl = 'https://a.test/film.mkv';
}

TrackInfo track(
  TrackType type,
  String id,
  String language, {
  bool on = false,
  bool forced = false,
  String name = '',
  Set<TrackFlag> marks = const {},
}) => TrackInfo(
  ref: TrackRef(type, id),
  label: name,
  language: language,
  selected: on,
  flags: {if (forced) TrackFlag.forced, ...marks},
);

void main() {
  late FakePlayerEngine engine;
  late PlaybackNotifier playback;
  late _Attempt attempt;
  late List<PlayerNotice> said;

  /// What the viewer chose, each time that was told.
  late List<ChosenTracks> told;

  /// The subtitle files that no server gives out.
  final gone = <String>{};
  setUp(gone.clear);

  /// The rules under [settings], armed for the open that is going on, in a title
  /// that the viewer [chose] these in before.
  TrackPolicy armed(
    PlayerSettings settings, {
    List<String> subtitles = const ['en'],
    EngineCapabilities capabilities = FakePlayerEngine.everything,
    ChosenTracks? chose,
  }) {
    engine = FakePlayerEngine(capabilities: capabilities);
    playback = PlaybackNotifier(engine);
    attempt = _Attempt();
    said = [];
    told = [];
    final container = ProviderContainer(
      overrides: [
        playerSettingsProvider.overrideWithBuild((_, _) => settings),
        subtitleLanguagesProvider.overrideWithValue(subtitles),
        sideCarFetchProvider.overrideWithValue(
          (url, _) async => gone.contains(url.pathSegments.last)
              ? null
              : utf8.encode('1\n00:00:00,000 --> 00:59:00,000\nHello\n'),
        ),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(playback.dispose);
    return TrackPolicy(
      playback: playback,
      attempt: attempt,
      read: container.read,
      say: said.add,
      chose: chose,
      onChosen: told.add,
    )..arm(attempt.attemptStreamUrl!);
  }

  /// Which tracks the engine was asked for, once every answer has come.
  Future<List<String>> asked() async {
    await pumpEventQueue();
    return [
      for (final call in engine.calls)
        if (call.startsWith('track:')) call,
    ];
  }

  Future<void> list(List<TrackInfo> tracks) async {
    engine.setTracks(tracks);
    await pumpEventQueue();
  }

  test(
    'Off turns off what the media chose, until the panel has been opened',
    () async {
      final policy = armed(
        const PlayerSettings(subtitleDefault: SubtitleDefault.off),
      );
      addTearDown(policy.dispose);
      expect(policy.subtitlesStartOff, isTrue);
      await list([track(TrackType.text, 's1', 'en', on: true)]);
      policy.onReport(playback.value);
      expect(await asked(), [
        'track:text:${const TrackRef.off(TrackType.text).id}',
      ]);

      policy.panelOpened();
      await list([track(TrackType.text, 's2', 'fr', on: true)]);
      policy.onReport(playback.value);
      expect(await asked(), hasLength(1));
    },
  );

  group('the audio language of the settings', () {
    late TrackPolicy policy;
    setUp(() async {
      policy = armed(const PlayerSettings(preferredAudioLanguage: 'hi'));
      await list([
        track(TrackType.audio, 'a1', 'en', on: true),
        track(TrackType.audio, 'a2', 'hi'),
      ]);
    });

    test('goes on once the media lists it', () async {
      addTearDown(policy.dispose);
      policy.onReport(playback.value);
      expect(await asked(), ['track:audio:a2']);
    });

    test('waits for the engine to have this media', () async {
      addTearDown(policy.dispose);
      attempt.handedToEngine = false;
      policy.onReport(playback.value);
      expect(await asked(), isEmpty);
    });

    test('is dropped for a media that is on its way out', () async {
      addTearDown(policy.dispose);
      policy.onReport(playback.value);
      attempt.generation++;
      expect(await asked(), isEmpty);
    });

    test('is dropped once the player has closed', () async {
      policy
        ..onReport(playback.value)
        ..dispose();
      expect(await asked(), isEmpty);
    });
  });

  group('a pick that the engine takes off again', () {
    late TrackPolicy policy;
    setUp(() => policy = armed(const PlayerSettings()));

    TrackInfo sound(String id, {bool on = false}) =>
        track(TrackType.audio, id, id, on: on);
    TrackInfo text(String id, {bool on = false}) =>
        track(TrackType.text, id, id, on: on);

    Future<void> say(List<TrackInfo> tracks) async {
      await list(tracks);
      policy.onReport(playback.value);
      await pumpEventQueue();
    }

    test('is said once, for a subtitle whose file never came', () async {
      addTearDown(policy.dispose);
      final film = sound('en', on: true);
      await say([film, text('en', on: true), text('es')]);
      policy.subtitlePicked(text('es'));
      await say([film, text('en', on: true), text('es')]);
      expect(said, isEmpty, reason: "the engine hasn't followed yet");
      await say([film, text('en'), text('es', on: true)]);
      expect(said, isEmpty);
      await say([film, text('en', on: true), text('es')]);
      expect(said, const [SubtitlesNotLoadedNotice()]);
      await say([film, text('en'), text('es')]);
      expect(said, hasLength(1));
    });

    test('is said where nothing was on before', () async {
      addTearDown(policy.dispose);
      final film = sound('en', on: true);
      await say([film, text('es')]);
      policy.subtitlePicked(text('es'));
      await say([film, text('es', on: true)]);
      await say([film, text('es')]);
      expect(said, const [SubtitlesNotLoadedNotice()]);
    });

    test('is said for a sound, which no later open asks for again', () async {
      addTearDown(policy.dispose);
      await say([sound('en', on: true), sound('hi')]);
      policy.audioPicked(sound('hi'));
      await say([sound('en'), sound('hi', on: true)]);
      await say([sound('en', on: true), sound('hi')]);
      expect(said, const [AudioNotPlayableNotice()]);

      attempt.generation++;
      policy.arm(attempt.attemptStreamUrl!);
      engine.calls.clear();
      await say([sound('en'), sound('hi', on: true)]);
      expect(await asked(), ['track:audio:en']);
    });

    test('leaves the sound the viewer had picked before it', () async {
      policy.dispose();
      policy = armed(const PlayerSettings(preferredAudioLanguage: 'en'));
      addTearDown(policy.dispose);
      Future<void> hear(String on) => say([
        for (final id in const ['en', 'hi', 'ja', 'ko'])
          sound(id, on: id == on),
      ]);
      await hear('en');
      policy.audioPicked(sound('hi'));
      await hear('hi');
      // The first of the two never came on.
      policy
        ..audioPicked(sound('ko'))
        ..audioPicked(sound('ja'));
      await hear('ja');
      await hear('hi');
      expect(said, const [AudioNotPlayableNotice()]);

      attempt.generation++;
      policy.arm(attempt.attemptStreamUrl!);
      engine.calls.clear();
      await hear('en');
      expect(await asked(), ['track:audio:hi']);
    });

    test('is nothing when the viewer chose something else', () async {
      addTearDown(policy.dispose);
      final film = sound('en', on: true);
      await say([film, text('en', on: true), text('es')]);
      policy.subtitlePicked(text('es'));
      await say([film, text('en'), text('es', on: true)]);
      policy.subtitlesTurnedOff();
      await say([film, text('en'), text('es')]);
      expect(said, isEmpty);
    });

    test(
      'is nothing while the list is made anew, or in the next source',
      () async {
        addTearDown(policy.dispose);
        await say([sound('en', on: true), sound('hi'), text('es')]);
        policy
          ..subtitlePicked(text('es'))
          ..audioPicked(sound('hi'));
        await say([sound('en'), sound('hi', on: true), text('es', on: true)]);
        await say([]);
        await say([sound('en'), sound('hi')]);
        expect(said, isEmpty);

        attempt.generation++;
        policy.arm(attempt.attemptStreamUrl!);
        await say([sound('en', on: true), sound('hi'), text('es')]);
        expect(said, isEmpty);
      },
    );
  });

  test(
    "a pick made while the next copy opens goes on there, by its language",
    () async {
      final policy = armed(const PlayerSettings());
      addTearDown(policy.dispose);
      attempt.handedToEngine = false;
      policy.audioPicked(track(TrackType.audio, 'a2', 'hi'));
      attempt.handedToEngine = true;
      await list([
        track(TrackType.audio, 'b1', 'hi'),
        track(TrackType.audio, 'b2', 'en', on: true),
      ]);
      policy.onReport(playback.value);
      expect(await asked(), ['track:audio:b1']);

      // The next episode's tracks are its own, and the pick is the viewer's.
      policy
        ..nextEpisode()
        ..arm('https://a.test/next.mkv');
      await list([
        track(TrackType.audio, 'c1', 'hi'),
        track(TrackType.audio, 'c2', 'en', on: true),
      ]);
      policy.onReport(playback.value);
      expect(await asked(), ['track:audio:b1', 'track:audio:c1']);
    },
  );

  test('Off holds for a media that has yet to list its own, and a pick ends '
      'it', () async {
    final policy = armed(const PlayerSettings());
    addTearDown(policy.dispose);
    policy.subtitlesTurnedOff();
    final off = 'track:text:${const TrackRef.off(TrackType.text).id}';
    // It puts the one on that its maker marked.
    await list([
      track(TrackType.text, 's1', 'en', on: true),
      track(TrackType.text, 's2', 'fr'),
    ]);
    policy.onReport(playback.value);
    expect(await asked(), [off]);

    policy
      ..nextEpisode()
      ..arm('https://a.test/film-2.mkv')
      ..subtitlesTurnedOff()
      ..subtitlePicked(engine.tracks.last);
    await list([track(TrackType.text, 's2', 'fr', on: true)]);
    policy.onReport(playback.value);
    expect(await asked(), [off]);
  });

  group('Auto, for Hindi and then English,', () {
    /// The app draws the files itself.
    late TrackPolicy policy;
    void begin() => policy = armed(
      const PlayerSettings(),
      subtitles: const ['hi', 'en'],
      capabilities: FakePlayerEngine.everything.copyWith(
        externalSubtitles: false,
      ),
    );
    setUp(begin);

    void files(List<String> languages, {List<String> enginesOwn = const []}) =>
        policy.listSourceFiles(
          [
            for (final language in languages)
              (
                url: Uri.parse('https://a.test/$language.srt'),
                label: language,
                language: language,
                headersFor: null,
              ),
          ],
          from: Duration.zero,
          enginesOwn: enginesOwn,
        );

    Future<List<String>> report({required bool plays}) {
      attempt.sawFrames = plays;
      policy.onReport(playback.value);
      return asked();
    }

    String? file() => policy.sideCars.active?.languageCode;

    void nextFilm() {
      attempt
        ..generation += 1
        ..sawFrames = false;
      policy
        ..nextEpisode()
        ..arm(attempt.attemptStreamUrl!);
      engine.calls.clear();
    }

    final sound = track(TrackType.audio, 'a1', 'en', on: true);
    // Only the names say a language, or the engine would choose.
    final hindi = track(TrackType.text, 's1', '', name: 'Hindi');
    final english = track(TrackType.text, 's2', '', name: 'English');

    test('takes the Hindi track, wherever it stands', () async {
      addTearDown(policy.dispose);
      files(const []);
      await list([sound, english, hindi]);
      expect(await report(plays: false), ['track:text:s1']);
    });

    test('takes the English one only once the film plays: until then a Hindi '
        'one can come', () async {
      addTearDown(policy.dispose);
      files(const []);
      await list([sound, english]);
      expect(await report(plays: false), isEmpty);
      await list([sound, english, hindi]);
      expect(await report(plays: false), ['track:text:s1']);
    });

    test('and with no Hindi one at all takes it then', () async {
      addTearDown(policy.dispose);
      files(const []);
      await list([sound, english]);
      expect(await report(plays: false), isEmpty);
      expect(await report(plays: true), ['track:text:s2']);
    });

    test('takes the Hindi file at once', () async {
      addTearDown(policy.dispose);
      files(const ['en', 'hi']);
      expect(file(), 'hi');
    });

    test('takes the Hindi track before the English file', () async {
      addTearDown(policy.dispose);
      files(const ['en']);
      expect(file(), isNull);
      await list([sound, hindi]);
      expect(await report(plays: false), ['track:text:s1']);
      expect(file(), isNull);
    });

    test('takes the English file, and not the last one, where the film has '
        'neither', () async {
      addTearDown(policy.dispose);
      files(const ['en', 'fr']);
      await list([sound]);
      expect(await report(plays: false), isEmpty);
      expect(file(), isNull);
      expect(await report(plays: true), isEmpty);
      expect(file(), 'en');
    });

    test('takes a whole English track or file before a forced Hindi one, which '
        'only comes where there is nothing else', () async {
      addTearDown(policy.dispose);
      final signs = track(
        TrackType.text,
        's0',
        '',
        name: 'Hindi',
        forced: true,
      );
      files(const []);
      await list([sound, signs]);
      expect(
        await report(plays: false),
        isEmpty,
        reason: 'the list may still get a whole one',
      );
      await list([sound, signs, english]);
      expect(await report(plays: true), ['track:text:s2']);

      nextFilm();
      files(const ['en']);
      await list([sound, signs]);
      expect(await report(plays: true), isEmpty);
      expect(file(), 'en');

      nextFilm();
      files(const []);
      await list([sound, signs]);
      expect(await report(plays: true), ['track:text:s0']);
    });

    test('looks on where a file can’t be read, and leaves it to a viewer who '
        'has opened the panel', () async {
      addTearDown(policy.dispose);
      gone.addAll(const ['hi.srt', 'fr.srt']);
      files(const ['hi', 'en', 'fr']);
      expect(file(), 'hi');
      await list([sound]);
      expect(await report(plays: true), isEmpty);
      expect(file(), 'en');

      nextFilm();
      files(const ['hi', 'en']);
      policy.panelOpened();
      await report(plays: true);
      expect(file(), isNull);

      // The last resort is one try.
      nextFilm();
      files(const ['de', 'fr']);
      await report(plays: true);
      await report(plays: true);
      expect(file(), isNull);
      expect(
        policy.sideCars.statusOf(policy.sideCars.tracks.first),
        SideCarStatus.idle,
      );
    });

    test(
      "leaves a Hindi file of the engine's to it, and takes its own Hindi one "
      "before the engine's English",
      () async {
        addTearDown(policy.dispose);
        files(const ['en'], enginesOwn: const ['hi']);
        await list([sound]);
        await report(plays: true);
        expect(file(), isNull, reason: 'the engine has not listed it yet');

        files(const ['hi'], enginesOwn: const ['en']);
        expect(file(), 'hi');
      },
    );

    group('leaves a track that says its language to the engine:', () {
      final own = track(TrackType.text, 's1', 'hin');
      final spoken = track(TrackType.text, 's2', 'en-GB');
      const patience = Duration(seconds: 3);

      test('it goes on without the app, and Auto is done', () async {
        addTearDown(policy.dispose);
        files(const ['en']);
        await list([sound, own]);
        expect(await report(plays: false), isEmpty);
        expect(await report(plays: true), isEmpty);
        await list([sound, track(TrackType.text, 's1', 'hin', on: true)]);
        expect(await report(plays: true), isEmpty);
        expect(file(), isNull);
      });

      test('one that stays off counts as not there, but not before the engine '
          'had its time', () {
        policy.dispose();
        fakeAsync((async) {
          begin();
          void look() => policy.onReport(playback.value);
          files(const ['fr', 'en']);
          engine.setTracks([sound, own, spoken]);
          async.flushMicrotasks();
          attempt.sawFrames = true;
          look();
          async.elapse(patience - const Duration(milliseconds: 100));
          look();
          async.flushMicrotasks();
          expect(file(), isNull, reason: 'the engine may be fetching it');

          async.elapse(const Duration(milliseconds: 100));
          look();
          async.flushMicrotasks();
          expect(file(), 'en');
          expect(
            engine.calls.where((call) => call.startsWith('track:')),
            isEmpty,
          );
          policy.dispose();
          async.flushMicrotasks();
        });
      });

      test('the next language that the engine took instead stays on', () {
        policy.dispose();
        fakeAsync((async) {
          begin();
          files(const []);
          engine.setTracks([
            sound,
            own,
            track(TrackType.text, 's2', 'en-GB', on: true),
          ]);
          async.flushMicrotasks();
          attempt.sawFrames = true;
          policy.onReport(playback.value);
          async.elapse(patience);
          policy.onReport(playback.value);
          async.flushMicrotasks();
          expect(
            engine.calls.where((call) => call.startsWith('track:')),
            isEmpty,
          );
          expect(playback.value.activeTextId, 's2');
          policy.dispose();
          async.flushMicrotasks();
        });
      });
    });
  });

  // The setting's language is on both copies, and goes on where the viewer's
  // own pick means no track.
  test('a pick that names no language is still one once the copy it was made '
      'on has a new address, and on no other copy', () async {
    const copy = 'https://a.test/film.mkv';
    const renewed = 'https://a.test/film.mkv?new';

    Future<List<String>> askedAt(String url) async {
      final policy = armed(const PlayerSettings(preferredAudioLanguage: 'hi'))
        ..engineHas(copy);
      addTearDown(policy.dispose);
      final own = track(TrackType.audio, 'a2', '');
      List<TrackInfo> tracks() => [
        track(TrackType.audio, 'a1', 'en', on: true),
        own,
        track(TrackType.audio, 'a3', 'hi'),
      ];
      await list(tracks());
      policy.audioPicked(own);
      await asked();

      policy
        ..sourceMoved(from: copy, to: renewed)
        ..sourceMoved(from: 'https://b.test/x.mkv', to: 'https://b.test/y.mkv');
      attempt
        ..generation = 2
        ..attemptStreamUrl = url;
      policy.arm(url);
      engine.calls.clear();
      await list(tracks());
      policy.onReport(playback.value);
      return asked();
    }

    expect(await askedAt(renewed), ['track:audio:a2']);
    expect(await askedAt('https://b.test/y.mkv'), ['track:audio:a3']);
  });

  /// Three sources, and what the app asks of the engine at each. The engine does
  /// as it is asked. With [isAnotherDay] the next episode is watched in a player
  /// that was opened anew, with what the title has kept by then.
  void overSources({required bool isAnotherDay}) {
    const a = 'https://a.test/film.mkv';
    const b = 'https://b.test/film.mkv';
    const c = 'https://c.test/film.mkv';
    late TrackPolicy policy;
    late ChosenTracks kept;

    /// The tracks asked for since the last look have come on.
    Future<List<String>> follow() async {
      final asks = await asked();
      engine.calls.clear();
      for (final ask in asks) {
        final [_, type, ...rest] = ask.split(':');
        final id = rest.join(':');
        await list([
          for (final track in engine.tracks)
            track.ref.type.name == type
                ? track.withSelected(track.ref.id == id)
                : track,
        ]);
        policy.onReport(playback.value);
      }
      return asks;
    }

    /// The source at [url] opens, lists [tracks] and plays. What the app asked
    /// for. The app has [files] of these names from the source; a code of two
    /// letters is the language as well.
    Future<List<String>> plays(
      String url,
      List<TrackInfo> tracks, {
      List<String> files = const [],
    }) async {
      await list(const []);
      attempt
        ..generation += 1
        ..attemptStreamUrl = url
        ..sawFrames = false;
      policy
        ..arm(url)
        ..engineHas(url)
        ..listSourceFiles([
          for (final name in files)
            (
              url: Uri.parse('$url.$name.srt'),
              label: name,
              language: name.length == 2 ? name : null,
              headersFor: null,
            ),
        ], from: Duration.zero);
      engine.calls.clear();
      await list(tracks);
      policy.onReport(playback.value);
      final first = await follow();
      attempt.sawFrames = true;
      policy.onFirstFrame();
      await pumpEventQueue();
      policy.onReport(playback.value);
      return [...first, ...await follow()];
    }

    /// The same, for an engine that puts on what it is asked for with the open,
    /// as every one does. Which of [type] is on in the end.
    Future<String?> ends(
      TrackType type,
      String url,
      List<TrackInfo> tracks,
    ) async {
      policy.arm(url);
      final languages = type == TrackType.audio
          ? policy.audioLanguages
          : policy.subtitleLanguagesAsked;
      final chosen = [
        for (final language in languages)
          ...tracks.where((track) => track.language == language),
      ].firstOrNull;
      await plays(url, [
        for (final track in tracks)
          chosen == null || track.ref.type != type
              ? track
              : track.withSelected(track.ref == chosen.ref),
      ]);
      return engine.tracks
          .where((track) => track.ref.type == type && track.selected)
          .firstOrNull
          ?.ref
          .id;
    }

    late PlayerSettings its;
    late List<String> languages;
    void begin([
      PlayerSettings settings = const PlayerSettings(),
      List<String> subtitles = const ['en'],
      ChosenTracks? chose,
    ]) {
      its = settings;
      languages = subtitles;
      policy = armed(settings, subtitles: subtitles, chose: chose);
      kept = chose ?? (audio: null, subtitle: null);
      addTearDown(policy.dispose);
    }

    void pick(TrackInfo track) => track.ref.type == TrackType.audio
        ? policy.audioPicked(track)
        : policy.subtitlePicked(track);

    /// The viewer picks the track [id], which comes on.
    Future<void> picks(TrackType type, String id) async {
      final ref = TrackRef(type, id);
      pick(engine.tracks.firstWhere((track) => track.ref == ref));
      await engine.selectTrack(ref);
      await follow();
    }

    void nextEpisode() {
      if (!isAnotherDay) return policy.nextEpisode();
      // As the store does it.
      for (final (:audio, :subtitle) in told) {
        kept = (
          audio: audio == null
              ? kept.audio
              : audio.isEmpty
              ? null
              : audio,
          subtitle: subtitle == null
              ? kept.subtitle
              : subtitle.isEmpty
              ? null
              : subtitle,
        );
      }
      begin(its, languages, kept);
    }

    for (final type in const [TrackType.audio, TrackType.text]) {
      TrackInfo it(
        String id,
        String language, {
        bool on = false,
        String name = '',
        Set<TrackFlag> marks = const {},
      }) => track(type, id, language, on: on, name: name, marks: marks);
      String on(String id) => 'track:${type.name}:$id';

      group('of ${type == TrackType.audio ? 'the sound' : 'the subtitles'},', () {
        test('a source that names no language changes nothing: the one before '
            'it goes on as it was', () async {
          begin();
          final first = [it('1', 'fr', on: true), it('2', 'ja')];
          expect(await plays(a, first), isEmpty);
          // Its only one has the number that is Japanese on the first.
          expect(await plays(b, [it('2', '', on: true)]), isEmpty);
          expect(await plays(a, first), isEmpty);
        });

        test('nor does its name', () async {
          begin();
          expect(await plays(a, [it('1', 'fr', on: true)]), isEmpty);
          expect(
            await plays(b, [it('5', '', on: true, name: 'Stereo')]),
            isEmpty,
          );
          expect(
            await plays(c, [
              it('1', 'fr', on: true, name: 'Surround'),
              it('2', 'ja', name: 'Stereo'),
            ]),
            isEmpty,
          );
        });

        test('a language stays that of the film: a source that lacks it plays '
            'its own, and the one after it has it again', () async {
          begin();
          expect(
            await plays(a, [it('1', 'fr', on: true), it('2', 'hi')]),
            isEmpty,
          );
          expect(await plays(b, [it('4', 'hi', on: true)]), isEmpty);
          expect(
            await ends(type, c, [it('1', 'hi', on: true), it('2', 'fr')]),
            '2',
          );
        });

        test(
          'it is the language the first source came to, not the one it was in '
          'for a moment',
          () async {
            begin();
            final own = [it('1', 'de', on: true), it('2', '', name: 'French')];
            await plays(a, own);
            // As the settings may have it.
            await list([it('1', 'de'), it('2', '', on: true, name: 'French')]);
            policy.onReport(playback.value);
            expect(
              await ends(type, b, [it('1', 'de', on: true), it('5', 'fr')]),
              '5',
            );
          },
        );

        test('only the language of what came on by itself goes along, not its '
            'kind', () async {
          for (final mark in const [
            TrackFlag.hearingImpaired,
            TrackFlag.commentary,
          ]) {
            begin(const PlayerSettings(), const ['de']);
            await plays(a, [
              it('1', 'fr', on: true, marks: {mark}),
            ]);
            expect(
              await plays(b, [
                it('4', 'fr', on: true),
                it('5', 'fr', marks: {mark}),
              ]),
              isEmpty,
            );
          }
        });

        test('back on its own source it is the very one that was on, of two '
            'with one language', () async {
          begin();
          List<TrackInfo> own(String isOn) => [
            it('1', 'es', on: isOn == '1'),
            it('2', 'es-419', on: isOn == '2'),
          ];
          await plays(a, own('2'));
          expect(await plays(a, own('1')), [on('2')]);
        });

        test('a pick goes along in its region, and in the language alone where '
            'that is not there', () async {
          begin();
          await plays(a, [it('1', 'pt-PT', on: true), it('2', 'por_BR')]);
          await picks(type, '2');
          final both = [it('4', 'pt-PT', on: true), it('5', 'pt-BR')];
          expect(await plays(b, both), [on('5')]);
          final other = [it('6', 'fr', on: true), it('7', 'pt-PT')];
          expect(await plays(c, other), [on('7')]);
          nextEpisode();
          expect(await plays(b, both), [on('5')]);
        });

        test('a pick that names no language leaves the one before it to all '
            'other sources and to the next episode', () async {
          begin();
          final own = [it('1', 'fr', on: true), it('2', 'ja')];
          await plays(a, own);
          await picks(type, '2');
          final unnamed = [
            it('1', '', on: true, name: 'Track 1'),
            it('2', '', name: 'Track 2'),
          ];
          await plays(b, unnamed);
          await picks(type, '2');
          expect(await plays(a, own), [on('2')]);
          expect(await plays(b, unnamed), [on('2')]);
          nextEpisode();
          expect(await plays(c, [it('1', 'fr', on: true), it('5', 'ja')]), [
            on('5'),
          ]);
        });

        test(
          'nor does it keep the language of the film from being remembered',
          () async {
            begin();
            await plays(a, [
              it('1', '', on: true, name: 'Track 1'),
              it('2', '', name: 'Track 2'),
            ]);
            await picks(type, '2');
            expect(await plays(b, [it('1', 'fr', on: true)]), isEmpty);
            expect(
              await ends(type, c, [it('1', 'hi', on: true), it('2', 'fr')]),
              '2',
            );
          },
        );

        test(
          'a pick that names no language counts on its own copy alone',
          () async {
            begin();
            final own = [it('1', 'fr', on: true), it('2', '', name: 'Track 2')];
            await plays(a, own);
            await picks(type, '2');
            expect(
              await plays(b, [
                it('1', 'fr', on: true),
                it('2', 'ja', name: 'Track 2'),
              ]),
              isEmpty,
            );
            expect(await plays(a, own), [on('2')]);
          },
        );

        test('a pick goes past a source without it, and back to the very track '
            'it was', () async {
          begin();
          final own = [
            it('1', 'fr', on: true),
            it('2', 'ja', name: 'Stereo'),
            it('3', 'ja', name: 'Surround'),
          ];
          await plays(a, own);
          await picks(type, '3');
          expect(await plays(b, [it('3', '', on: true)]), isEmpty);
          expect(await plays(c, [it('1', 'fr', on: true), it('7', 'ja')]), [
            on('7'),
          ]);
          expect(await plays(a, own), [on('3')]);
        });

        test('a language that only its name says goes along too', () async {
          begin();
          await plays(a, [
            it('1', 'fr', on: true),
            it('2', '', name: 'Hindi DD 5.1'),
          ]);
          await picks(type, '2');
          expect(await plays(b, [it('1', 'fr', on: true), it('4', 'hi')]), [
            on('4'),
          ]);
        });

        test(
          'the next episode gets what was picked by hand, by its language',
          () async {
            begin();
            await plays(a, [it('1', 'fr', on: true), it('2', 'ja')]);
            await picks(type, '2');
            nextEpisode();
            expect(
              await plays(b, [
                it('1', 'fr', on: true),
                it('2', 'de'),
                it('3', 'ja'),
              ]),
              [on('3')],
            );
            // And the one after it, past one that hasn't got it.
            nextEpisode();
            expect(await plays(c, [it('1', 'fr', on: true)]), isEmpty);
            nextEpisode();
            expect(await plays(a, [it('1', 'fr', on: true), it('2', 'ja')]), [
              on('2'),
            ]);
          },
        );

        test(
          'the next episode gets nothing of what came on by itself, nor of a '
          'pick that names no language',
          () async {
            begin();
            await plays(a, [it('1', 'ja', on: true), it('2', 'fr')]);
            nextEpisode();
            expect(
              await plays(b, [it('1', 'fr', on: true), it('2', 'ja')]),
              isEmpty,
            );
            await plays(b, [
              it('1', 'fr', on: true),
              it('2', '', name: 'Track 2'),
            ]);
            await picks(type, '2');
            nextEpisode();
            expect(
              await plays(c, [
                it('1', 'fr', on: true),
                it('2', 'ja', name: 'Track 2'),
              ]),
              isEmpty,
            );
          },
        );

        test(
          'of several in the picked language the next episode has the one its '
          'file marks, and none of another kind',
          () async {
            begin();
            Future<List<String>> after(
              Set<TrackFlag> marks,
              List<TrackInfo> next,
            ) async {
              await plays(a, [
                it('1', 'fr', on: true),
                it('2', 'ja', marks: marks),
              ]);
              await picks(type, '2');
              nextEpisode();
              return plays(b, [it('1', 'fr', on: true), ...next]);
            }

            const talk = {TrackFlag.commentary};
            const sdh = {TrackFlag.hearingImpaired};
            const forced = {TrackFlag.forced};
            const usual = {TrackFlag.isDefault};
            final every = [
              it('4', 'ja', marks: talk),
              it('5', 'ja', marks: sdh),
              it('6', 'ja', marks: forced),
              it('7', 'ja'),
              it('8', 'ja', marks: usual),
            ];
            expect(await after(const {}, every), [on('8')]);
            expect(await after(const {}, every.sublist(0, 4)), [on('7')]);
            expect(await after(sdh, every), [on('5')]);
            expect(await after(forced, every), [on('6')]);
            expect(await after(talk, every), [on('4')]);
          },
        );
      });
    }

    test('the engine is asked for the language of the sound that goes along, '
        'so that it begins with it', () async {
      begin(const PlayerSettings(preferredAudioLanguage: 'hi'));
      TrackInfo sound(String id, String language, {bool on = false}) =>
          track(TrackType.audio, id, language, on: on);
      await plays(a, [sound('1', 'hi', on: true), sound('2', 'ja')]);
      await picks(TrackType.audio, '2');
      nextEpisode();
      policy.arm(b);
      final languages = policy.audioLanguages;
      expect(languages, containsAll(<String>['ja', 'jpn', 'hi']));
      expect(languages.indexOf('ja'), lessThan(languages.indexOf('hi')));
      // The pick goes before the setting, which is left where it is missing.
      expect(await plays(b, [sound('1', 'hi', on: true), sound('2', 'ja')]), [
        'track:audio:2',
      ]);
      nextEpisode();
      expect(await plays(c, [sound('1', 'en', on: true), sound('2', 'hi')]), [
        'track:audio:2',
      ]);
    });

    test('on Auto too, once a source has begun with it, and nothing before '
        'that', () async {
      begin();
      expect(policy.audioLanguages, isEmpty);
      await plays(a, [track(TrackType.audio, '1', 'fr', on: true)]);
      policy.arm(b);
      expect(policy.audioLanguages, containsAll(<String>['fr', 'fra']));
      nextEpisode();
      policy.arm(c);
      expect(policy.audioLanguages, isEmpty);
    });

    test('subtitles that were turned off by hand stay off in the next episode, '
        'until some are picked', () async {
      begin();
      TrackInfo text(String id, String language, {bool on = false}) =>
          track(TrackType.text, id, language, on: on);
      const off = 'track:text:off';
      await plays(a, [text('1', 'en', on: true), text('2', 'fr')]);
      policy.subtitlesTurnedOff();
      nextEpisode();
      policy.arm(b);
      expect(policy.subtitlesStartOff, isTrue);
      expect(await plays(b, [text('1', 'en', on: true)]), [off]);
      await picks(TrackType.text, '1');
      nextEpisode();
      policy.arm(c);
      expect(policy.subtitlesStartOff, isFalse);
      expect(await plays(c, [text('1', 'en', on: true)]), isEmpty);
    });

    test('subtitles picked by hand go on in the next episode where Settings '
        'say none, and only those', () async {
      begin(const PlayerSettings(subtitleDefault: SubtitleDefault.off));
      TrackInfo text(String id, String language, {bool on = false}) =>
          track(TrackType.text, id, language, on: on);
      const off = 'track:text:off';
      expect(await plays(a, [text('1', 'en', on: true), text('2', 'fr')]), [
        off,
      ]);
      policy.panelOpened();
      await picks(TrackType.text, '2');
      nextEpisode();
      expect(await plays(b, [text('1', 'fr'), text('2', 'en')]), [
        'track:text:1',
      ]);
      nextEpisode();
      expect(await plays(c, [text('1', 'en', on: true)]), [off]);
      nextEpisode();
      // Turned off as the media's own, and back as the viewer's.
      expect(await plays(a, [text('1', 'fr', on: true)]), [
        off,
        'track:text:1',
      ]);
    });

    test('where the picked subtitles are missing, those of the settings go on, '
        'and no others', () async {
      begin();
      TrackInfo file(String id, String language) => track(
        TrackType.text,
        id,
        language,
        marks: const {TrackFlag.external},
      );
      final sound = track(TrackType.audio, 's', 'en', on: true);
      await plays(a, [sound, file('1', 'en'), file('2', 'fr')]);
      await picks(TrackType.text, '2');
      expect(await plays(b, [sound, file('1', 'de')]), isEmpty);
      expect(await plays(c, [sound, file('1', 'de'), file('2', 'en')]), [
        'track:text:2',
      ]);
      expect(await plays(b, [sound, file('1', 'de'), file('2', 'fr')]), [
        'track:text:2',
      ]);
    });

    test('subtitles that nobody picked come after those of the settings, and '
        'before any others', () async {
      begin(const PlayerSettings(), const ['hi']);
      TrackInfo text(String id, String language, {bool on = false}) =>
          track(TrackType.text, id, language, on: on);
      await plays(a, [text('1', 'ar', on: true)]);
      Future<String?> on(String url, List<TrackInfo> tracks) =>
          ends(TrackType.text, url, tracks);
      expect(await on(b, [text('4', 'ar', on: true), text('5', 'hi')]), '5');
      expect(await on(c, [text('4', 'de', on: true), text('5', 'ar')]), '5');
    });

    test(
      'forced ones that came on by themselves say nothing of what the viewer '
      'reads',
      () async {
        begin();
        await plays(a, [
          track(TrackType.text, '1', 'de', on: true, forced: true),
        ]);
        policy.arm(b);
        expect(policy.subtitleLanguagesAsked, isNot(contains('de')));
      },
    );

    test('a file of the source that the app draws counts for its language, and '
        'the settings go before it too', () async {
      policy = armed(
        const PlayerSettings(),
        capabilities: FakePlayerEngine.everything.copyWith(
          externalSubtitles: false,
        ),
      );
      addTearDown(policy.dispose);
      TrackInfo text(String id, String language, {bool on = false}) =>
          track(TrackType.text, id, language, on: on);
      await plays(a, const [], files: const ['fr']);
      // Auto's last resort.
      expect(policy.sideCars.active?.language, 'fr');
      expect(await plays(b, [text('1', '', on: true)]), isEmpty);
      expect(policy.sideCars.active, isNull);
      final both = [text('1', 'en', on: true), text('2', 'fr')];
      expect(await plays(c, both), isEmpty);
      expect(
        await ends(TrackType.text, c, [
          text('1', 'de', on: true),
          text('2', 'fr'),
        ]),
        '2',
      );
      await plays(a, const [], files: const ['fr']);
      await plays(b, const [], files: const ['fr', 'en']);
      expect(policy.sideCars.active?.language, 'en');
    });

    test(
      'a file picked while the next source opens is looked for there',
      () async {
        policy = armed(
          const PlayerSettings(),
          capabilities: FakePlayerEngine.everything.copyWith(
            externalSubtitles: false,
          ),
        );
        addTearDown(policy.dispose);
        await plays(a, const [], files: const ['en', 'fr']);
        attempt.generation += 1;
        policy.arm(b);
        final french = policy.sideCars.tracks.last;
        policy.subtitleFilePicked(french);
        await policy.sideCars.select(french, from: Duration.zero);
        policy.listSourceFiles(const [], from: Duration.zero);
        policy.engineHas(b);
        await list([
          track(TrackType.text, '1', 'en', on: true),
          track(TrackType.text, '2', 'fr'),
        ]);
        engine.calls.clear();
        policy.onReport(playback.value);
        expect(await follow(), ['track:text:2']);
      },
    );

    test('on Auto a described sound that the engine puts on for the language '
        'gives way to the film', () async {
      begin();
      TrackInfo sound(String id, String language, {String name = ''}) =>
          track(TrackType.audio, id, language, name: name);
      await plays(a, [sound('1', 'fr').withSelected(true)]);
      expect(
        await ends(TrackType.audio, b, [
          sound('1', 'en'),
          sound('2', 'fr', name: 'Audiodescription'),
        ]),
        '1',
      );
    });

    test('a file of the source that names no language is found by its name on '
        'its own source alone', () async {
      policy = armed(
        const PlayerSettings(),
        capabilities: FakePlayerEngine.everything.copyWith(
          externalSubtitles: false,
        ),
      );
      addTearDown(policy.dispose);
      final inside = [track(TrackType.text, '1', 'en', on: true)];
      expect(await plays(a, inside, files: const ['Full']), isEmpty);
      final full = policy.sideCars.tracks.single;
      policy
        ..panelOpened()
        ..subtitleFilePicked(full);
      await policy.sideCars.select(full, from: Duration.zero);
      expect(await plays(b, inside, files: const ['Full']), isEmpty);
      expect(policy.sideCars.active, isNull);
      await plays(a, inside, files: const ['Full']);
      expect(policy.sideCars.active?.label, 'Full');
    });

    test("a file of the viewer's stays on over a change of source, whatever it "
        'is called, and not in the next episode', () async {
      begin();
      TrackInfo mine(String id, {bool on = false}) => track(
        TrackType.text,
        id,
        '',
        name: 'mine.srt',
        on: on,
        marks: const {TrackFlag.external},
      );
      final sound = track(TrackType.audio, 's', 'en', on: true);
      await plays(a, [sound]);
      final keep = policy.addingFile();
      await list([sound, mine('file:0', on: true)]);
      policy.subtitleFilePicked();
      keep(
        ExternalSubtitle(uri: Uri.file('/subs/mine.srt'), label: 'mine.srt'),
        track: engine.tracks.last,
        isPicked: true,
      );
      policy.onReport(playback.value);
      expect(
        await plays(b, [
          sound,
          track(TrackType.text, 'x', '', name: 'mine.srt'),
          mine('file:3'),
        ]),
        ['track:text:file:3'],
      );
      nextEpisode();
      expect(
        await plays(c, [
          sound,
          track(TrackType.text, 'x', '', name: 'mine.srt'),
        ]),
        isEmpty,
      );
    });

    group('of the viewer’s own files,', () {
      TrackInfo listed(String id, String name, {bool on = false}) => track(
        TrackType.text,
        id,
        '',
        name: name,
        on: on,
        marks: const {TrackFlag.external},
      );
      final sound = track(TrackType.audio, 's', 'en', on: true);

      /// The engine takes the file called [name] and lists it as [as].
      Future<void> adds(
        String path,
        String name, {
        String? as,
        String? language,
        bool isPicked = true,
      }) async {
        final keep = policy.addingFile();
        final own = listed('new:$path', as ?? name, on: isPicked);
        await list([...engine.tracks, own]);
        if (isPicked) policy.subtitleFilePicked();
        keep(
          ExternalSubtitle(
            uri: Uri.file(path),
            label: name,
            language: language,
          ),
          track: own,
          isPicked: isPicked,
        );
        policy.onReport(playback.value);
        await follow();
      }

      test('the last of two with one name comes back, however the engine '
          'lists them', () async {
        for (final second in ['Film.WEB', 'Film.WEB 2']) {
          begin();
          await plays(a, [sound]);
          await adds('/1.srt', 'Film.WEB');
          await adds('/2.srt', 'Film.WEB', as: second);
          expect(
            await plays(a, [
              sound,
              listed('f0', 'Film.WEB'),
              listed('f1', second),
            ]),
            ['track:text:f1'],
          );
          // Behind the files of another source, which may be called so too.
          expect(
            await plays(b, [
              sound,
              listed('f0', 'Film.WEB'),
              listed('f1', 'Film.WEB'),
              listed('f2', 'Film.WEB'),
            ]),
            ['track:text:f2'],
          );
          // The first again, from its row.
          await picks(TrackType.text, 'f1');
          expect(
            await plays(c, [
              sound,
              listed('f0', 'Film.WEB'),
              listed('f1', second),
            ]),
            ['track:text:f0'],
          );
        }
      });

      test('one whose name the engine shortens comes back', () async {
        begin();
        await plays(a, [sound]);
        await adds('/1.srt', 'www.site.test Film', as: 'Film');
        expect(await plays(a, [sound, listed('f0', 'Film')]), [
          'track:text:f0',
        ]);
      });

      test('one that comes when another subtitle was picked is there, and not '
          'the pick', () async {
        begin();
        final inside = [
          sound,
          track(TrackType.text, '1', 'en', on: true),
          track(TrackType.text, '2', 'es'),
        ];
        await plays(a, inside);
        await picks(TrackType.text, '2');
        await adds('/1.srt', 'mine.srt', isPicked: false);
        expect(policy.addedFiles, hasLength(1));
        expect(await plays(b, [...inside, listed('f0', 'mine.srt')]), [
          'track:text:2',
        ]);
      });

      test('the next episode gets the language that came with one, and none '
          'that only its name says', () async {
        const name = 'The.Spanish.Princess.srt';
        for (final (language, expected) in const [
          (null, <String>[]),
          ('es', ['track:text:2']),
        ]) {
          begin();
          await plays(a, [sound]);
          await adds('/1.srt', name, language: language);
          nextEpisode();
          expect(
            await plays(b, [
              sound,
              track(TrackType.text, '1', 'en', on: true),
              track(TrackType.text, '2', 'es'),
            ]),
            expected,
          );
        }
      });
    });
  }

  group(
    'over a change of source and of episode',
    () => overSources(isAnotherDay: false),
  );
  group(
    'over a change of source, and opened again another day',
    () => overSources(isAnotherDay: true),
  );

  group('what is told, to be kept with the title,', () {
    late TrackPolicy policy;
    TrackInfo sound(String id, String language, {bool on = false}) =>
        track(TrackType.audio, id, language, on: on);
    TrackInfo text(
      String id,
      String language, {
      bool on = false,
      Set<TrackFlag> marks = const {},
    }) => track(TrackType.text, id, language, on: on, marks: marks);

    Future<void> hears(List<TrackInfo> tracks) async {
      await list(tracks);
      policy.onReport(playback.value);
      await pumpEventQueue();
    }

    void begin({ChosenTracks? chose, PlayerSettings? settings}) {
      policy = armed(
        settings ?? const PlayerSettings(preferredAudioLanguage: 'hi'),
        chose: chose,
      );
      addTearDown(policy.dispose);
    }

    test('is the viewer’s choice of the one, by its language and its kind, and '
        'says nothing of the other', () async {
      begin();
      await hears([
        sound('1', 'jpn'),
        sound('2', 'hi', on: true),
        text('3', 'es-419', marks: const {TrackFlag.forced}),
        text('4', '', on: true),
      ]);
      policy
        ..audioPicked(sound('1', 'jpn'))
        ..subtitlePicked(text('3', 'es-419', marks: const {TrackFlag.forced}))
        ..subtitlesTurnedOff()
        // One that names no language: they want subtitles again, and nobody can
        // say which.
        ..subtitlePicked(text('4', ''));
      expect(told, const [
        (audio: 'ja', subtitle: null),
        (audio: null, subtitle: 'es-419 forced'),
        (audio: null, subtitle: '-off'),
        (audio: null, subtitle: ''),
      ]);
    });

    test('is never what the settings, the source before or the engine put '
        'on', () async {
      begin();
      await hears([
        sound('1', 'en', on: true),
        sound('2', 'hi'),
        text('3', 'fr'),
        text('4', '', on: false),
      ]);
      attempt.sawFrames = true;
      policy
        ..onFirstFrame()
        ..panelOpened();
      await hears([sound('1', 'en'), sound('2', 'hi', on: true)]);
      attempt.generation++;
      policy.arm('https://b.test/film.mkv');
      await hears([sound('1', 'en', on: true), sound('5', 'hi')]);
      policy.nextEpisode();
      expect(told, isEmpty);
    });

    test('goes back to what it was where the engine takes the pick off '
        'again', () async {
      begin(chose: (audio: 'ko', subtitle: 'es'));
      List<TrackInfo> with_(String on) => [
        for (final id in const ['ko', 'ja', 'en']) sound(id, id, on: id == on),
        text('es', 'es', on: true),
      ];
      await hears(with_('ko'));
      policy.audioPicked(sound('ja', 'ja'));
      await hears(with_('ja'));
      await hears(with_('en'));
      expect(said, const [AudioNotPlayableNotice()]);
      expect(told, const [
        (audio: 'ja', subtitle: null),
        (audio: 'ko', subtitle: null),
      ]);
    });
  });

  test('the engine is asked for the region that was chosen before the language '
      'alone, as it opens', () {
    final policy = armed(
      const PlayerSettings(preferredAudioLanguage: 'hi'),
      chose: (audio: 'pt-BR', subtitle: 'zh-Hant'),
    );
    addTearDown(policy.dispose);
    expect(policy.audioLanguages, ['pt-BR', 'por', 'pob', 'pt', 'hin', 'hi']);
    expect(policy.subtitleLanguagesAsked.take(2), ['zh-Hant', 'chi']);
  });

  group('a sound that was chosen before', () {
    const film = 'https://a.test/film.mkv';
    TrackInfo sound(String id, {bool on = false}) =>
        track(TrackType.audio, id, id, on: on);

    test('and that this device can’t play is asked for once at an open, and is '
        'still the title’s', () async {
      for (final preferred in const ['', 'hi']) {
        final policy = armed(
          PlayerSettings(preferredAudioLanguage: preferred),
          chose: (audio: 'ja', subtitle: null),
        );
        addTearDown(policy.dispose);
        Future<void> say(List<TrackInfo> tracks) async {
          await list(tracks);
          policy.onReport(playback.value);
          await pumpEventQueue();
        }

        policy.engineHas(film);
        await say([sound('ja'), sound('en', on: true)]);
        // The engine goes back to what was on, and lists its tracks anew.
        await say([sound('ja', on: true), sound('en')]);
        await say([sound('ja'), sound('en', on: true)]);
        attempt.sawFrames = true;
        policy.onFirstFrame();
        await say([sound('ja'), sound('en', on: true)]);
        expect(await asked(), ['track:audio:ja'], reason: preferred);
        expect(said, isEmpty);
        expect(told, isEmpty);
        expect(policy.soundIsPicked, isFalse);
      }
    });

    test(
      'goes on before the one of the settings, which stands where the source '
      'hasn’t got it',
      () async {
        final policy = armed(
          const PlayerSettings(preferredAudioLanguage: 'hi'),
          chose: (audio: 'ja', subtitle: null),
        );
        addTearDown(policy.dispose);
        final languages = policy.audioLanguages;
        expect(languages.indexOf('ja'), lessThan(languages.indexOf('hi')));
        await list([sound('en', on: true), sound('hi')]);
        policy.onReport(playback.value);
        expect(await asked(), ['track:audio:hi']);
      },
    );

    test('and says nothing that is known here leaves the settings', () async {
      for (final kept in const ['', '-off', 'und', '{"v":2}', 'x', '  ja']) {
        final policy = armed(
          const PlayerSettings(preferredAudioLanguage: 'hi'),
          chose: (audio: kept, subtitle: kept == '-off' ? null : kept),
        );
        addTearDown(policy.dispose);
        expect(policy.audioLanguages.first, isIn(const ['hin', 'hi']));
        expect(policy.subtitlesStartOff, isFalse, reason: kept);
      }
    });
  });
}
