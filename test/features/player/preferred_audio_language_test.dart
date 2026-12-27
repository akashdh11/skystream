/// The audio language setting, driven through the real screen over the real
/// engine fake.
///
/// A track here is called `Track 2 - [Hindi]`, which has no title, or
/// `Hindi - [Hindi]`: the engine gives the title and the language apart.
///
/// The rules, each tested here:
///
///  * Each media this screen opens asks the engine for the language as it opens
///    it, and starts on its track in the language once its track list has
///    one - left alone when the track already playing is in it, and moved off
///    a commentary the engine put on for the language. A track the screen
///    switches to plays from where the picture is.
///  * A track the viewer picks from the Audio tab is theirs for as long as the
///    player is open: a reopen puts it back wherever it can be told - by its
///    language, or on the very copy it was picked on - and the setting is
///    what is left where it cannot.
///  * Nothing else is a pick. Opening the panel is not one, a source picked
///    by hand is not one, and the setting's own pick is not one.
///  * Media that lacks the language plays in the one the film began with if it
///    has that, and its own default otherwise.
///  * The next episode has the language the viewer picked by hand in the last
///    one, and starts afresh otherwise.
///
/// Harness rules apply - `settle`, never `pumpAndSettle`, and every test
/// unmounts in-body so no watchdog timer outlives it.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/player/domain/playback_recovery.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/played_film.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

void main() => onEveryEngine(_cases);

void _cases() {
  late PlayedFilm film;

  /// Where playback has got to. Every snapshot moves it on, as real playback
  /// does: a snapshot equal to the last one changes no value, so the screen
  /// would never hear it.
  late int position;

  setUp(() {
    film = PlayedFilm();
    installEngineMocks(film: film);
    position = 1500;
  });
  tearDown(removeEngineMocks);

  Future<AppLocalizations> english() =>
      AppLocalizations.delegate.load(const Locale('en'));

  const PlayerSettings hindi = PlayerSettings(preferredAudioLanguage: 'hi');

  /// One audio track, with the language in its name or by its code.
  Map<String, Object?> track(int id, String name, {String? language}) => {
    'id': id,
    'name': name,
    'language': language,
  };

  /// Bare paths, so the resolver's health probe answers without a socket.
  const sources = <StreamResult>[
    StreamResult(url: '/sources/alpha.mkv', source: 'Alpha', providerName: 'A'),
    StreamResult(url: '/sources/beta.mkv', source: 'Beta', providerName: 'B'),
  ];

  /// The media lists [tracks], with [active] on.
  Future<void> listAudio(
    WidgetTester tester,
    List<Map<String, Object?>> tracks, {
    required int active,
  }) async {
    film.audio = tracks;
    film.activeAudioId = active;
    await film.emit(<String, Object?>{'position': position += 250});
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
  }

  /// One ordinary report, a little further on: playback goes on.
  Future<void> tick(
    WidgetTester tester, [
    Map<String, Object?> partial = const <String, Object?>{},
  ]) async {
    await film.emit(<String, Object?>{'position': position += 250, ...partial});
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
  }

  /// Every audio track the screen asked the engine for, in order.
  List<int> audioSets() => audioAsked();

  /// The positions the screen seeked to, in order.
  List<int> seeks() => placesSought();

  /// The source drops and the screen fails over to the next one.
  Future<void> failOver(WidgetTester tester) async {
    await tick(tester, <String, Object?>{
      'state': 'error',
      'errorDescription': 'the socket closed',
    });
    await settle(tester);
  }

  /// The source drops for good. A source that has played is reopened after
  /// each of the 1, 2, 4 and 8 s back-offs (a local file can't be checked),
  /// and its fifth failure moves on to the next source in the list: another
  /// provider's copy (spec 2).
  Future<void> failOverToNextSource(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await failOver(tester);
      await tester.pump(const Duration(seconds: 8));
    }
  }

  /// The address of the media last handed to the engine.
  String lastSource() => engineOpens().last.url;

  /// Opens the panel from the control bar on [tab], the viewer's only route
  /// to a track.
  Future<void> openPanel(WidgetTester tester, String tab) async {
    await revealPlayerControls(tester);
    await tester.tap(playerButton(PlayerStop.options));
    await settle(tester);
    expect(find.byKey(PlayerKeys.panel), findsOneWidget);
    await tester.tap(find.text(tab));
    await settle(tester);
  }

  Future<void> closePanel(WidgetTester tester) async {
    await sendBack(tester);
    await settle(tester);
    expect(find.byKey(PlayerKeys.panel), findsNothing);
  }

  /// Picks [name] in the Audio tab, as the viewer would.
  Future<void> pickAudio(WidgetTester tester, String name) async {
    await openPanel(tester, (await english()).audio);
    await tester.tap(panelText(trackRow(name)));
    await settle(tester);
    await closePanel(tester);
  }

  group('each media this screen opens', () {
    testWidgets('asks the engine for the language as it opens it', (
      tester,
    ) async {
      // It then starts on the language's track wherever the source says
      // which one it is, and nothing has to be switched.
      await pumpPlayer(tester, settings: hindi);

      expect(languagesAsked(), ['hin', 'hi']);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('asks the engine for no language on Auto', (tester) async {
      await pumpPlayer(tester);

      expect(languagesAsked(), isEmpty);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('starts on its track in the language', (tester) async {
      await pumpPlayer(tester, settings: hindi);

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);

      expect(audioSets(), <Object?>[2]);
      expect(film.activeAudioId, 2);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('reads a language of three letters as the one of two', (
      tester,
    ) async {
      await pumpPlayer(
        tester,
        settings: const PlayerSettings(preferredAudioLanguage: 'ta'),
      );

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1', language: 'eng'),
        track(2, 'Track 2', language: 'tam'),
      ], active: 1);

      expect(audioSets(), <Object?>[2]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('switches when the media lists the language late', (
      tester,
    ) async {
      await pumpPlayer(tester, settings: hindi);

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
      ], active: 1);
      expect(audioSets(), isEmpty);

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);

      expect(audioSets(), <Object?>[2]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('leaves the track playing alone when it is already in the '
        'language', (tester) async {
      await pumpPlayer(tester, settings: hindi);

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Hindi 2.0 - [Hindi]'),
        track(2, 'Hindi DD 5.1 - [Hindi]'),
      ], active: 2);
      await tick(tester);

      expect(audioSets(), isEmpty);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('keeps English when a commentary in English is listed before '
        'it', (tester) async {
      await pumpPlayer(
        tester,
        settings: const PlayerSettings(preferredAudioLanguage: 'en'),
      );

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'English Commentary - [English]'),
        track(2, 'English - [English]'),
      ], active: 2);
      await tick(tester);

      expect(audioSets(), isEmpty);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets(
      'goes from a commentary the engine started on for the language to '
      'the film in it',
      (tester) async {
        // An engine may take the first track the source declares in the
        // language it was asked for, commentary or not.
        await pumpPlayer(
          tester,
          settings: const PlayerSettings(preferredAudioLanguage: 'en'),
        );

        await listAudio(tester, <Map<String, Object?>>[
          track(1, 'Track 1 - [Japanese]'),
          track(2, 'English Commentary - [English]'),
          track(3, 'English - [English]'),
        ], active: 2);

        expect(audioSets(), <Object?>[3]);

        await tester.pumpWidget(const SizedBox());
      },
      variant: texturePlatform,
    );

    testWidgets(
      'goes from a commentary the engine started on for the language to '
      'the film, when that is all there is in it',
      (tester) async {
        await pumpPlayer(
          tester,
          settings: const PlayerSettings(preferredAudioLanguage: 'en'),
        );

        await listAudio(tester, <Map<String, Object?>>[
          track(1, 'Track 1 - [Japanese]'),
          track(2, 'English Commentary - [English]'),
        ], active: 2);
        await tick(tester);

        expect(audioSets(), <Object?>[
          1,
        ], reason: 'a language the media has only a commentary in is missing');

        await tester.pumpWidget(const SizedBox());
      },
      variant: texturePlatform,
    );

    testWidgets('leaves on a commentary it put back itself', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Commentary - [English]'),
      ], active: 1);
      await pickAudio(tester, 'Commentary - [English]');
      await tick(tester);

      // Another copy, with no Hindi: the viewer's pick goes back on by its
      // language, and the list then grows while the setting still watches it.
      await failOverToNextSource(tester);
      expect(lastSource(), endsWith('/beta.mkv'));
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Commentary - [English]'),
      ], active: 1);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Commentary - [English]'),
        track(3, 'Track 3 - [Telugu]'),
      ], active: 2);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[2]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('keeps the engine default when the media lacks the language', (
      tester,
    ) async {
      await pumpPlayer(tester, settings: hindi);

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
      ], active: 1);
      await tick(tester);

      expect(audioSets(), isEmpty);
      expect(film.activeAudioId, 1);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('is left to the engine with the setting on Auto', (
      tester,
    ) async {
      await pumpPlayer(tester);

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await tick(tester);

      expect(audioSets(), isEmpty);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);
  });

  group('a track the screen puts on', () {
    // Only selected: nothing seeks. The seek that used to follow cost a
    // rebuffer and could land on top of a seek of the viewer's.

    testWidgets('for the setting is selected, and nothing seeks', (
      tester,
    ) async {
      await pumpPlayer(tester, settings: hindi);

      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);

      expect(audioSets(), <Object?>[2]);
      expect(seeks(), isEmpty);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('back on another copy is selected, and nothing seeks', (
      tester,
    ) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
      ], active: 1);
      await tick(tester);

      await failOver(tester);
      final before = seeks().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Track 2 - [English]'),
      ], active: 1);

      expect(audioSets(), <Object?>[2]);
      expect(seeks().skip(before), isEmpty);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('back on another copy on Auto is selected, and nothing seeks', (
      tester,
    ) async {
      await pumpPlayer(tester, preloadedStreams: sources);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
      ], active: 2);
      await tick(tester);

      await failOver(tester);
      final before = seeks().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Track 2 - [English]'),
      ], active: 2);

      expect(audioSets(), <Object?>[1]);
      expect(seeks().skip(before), isEmpty);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('is no switch at all, and nothing is reseated, when the one '
        'playing is it already', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
      ], active: 2);
      await tick(tester);

      await failOver(tester);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
      ], active: 2);
      await tick(tester);

      expect(audioSets(), isEmpty);
      expect(seeks(), isEmpty);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);
  });

  group('a reopen', () {
    testWidgets('follows the language to a copy that numbers and names its '
        'tracks differently', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await tick(tester);
      expect(audioSets(), <Object?>[2]);

      await failOver(tester);
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Hindi - [Hindi]'),
        track(2, 'English - [English]'),
      ], active: 2);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[
        1,
      ], reason: 'Hindi is id 1 on this copy; id 2 is English');

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('keeps what was playing on a copy that renumbers it, while the '
        'language is nowhere to be had', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
      ], active: 1);
      await tick(tester);
      expect(audioSets(), isEmpty);

      await failOver(tester);
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Track 2 - [English]'),
      ], active: 1);
      await tick(tester);

      expect(
        audioSets().skip(before),
        <Object?>[2],
        reason:
            'the viewer was hearing English; a reopen has no business '
            'changing the language',
      );

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('to a source picked by hand still gets the language', (
      tester,
    ) async {
      // The issue this setting answers: the first source has no Hindi, so the
      // viewer picks another that does.
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
      ], active: 1);

      final l10n = await english();
      await openPanel(tester, l10n.sources);
      await tick(tester);
      await tester.tap(panelText('Beta'));
      await settle(tester);

      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[2]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('puts back the viewer\'s own pick on a copy that numbers and '
        'names its tracks differently', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      expect(audioSets(), <Object?>[2]);

      await pickAudio(tester, 'Track 1 - [English]');
      await tick(tester);
      expect(film.activeAudioId, 1);

      await failOver(tester);
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Hindi - [Hindi]'),
        track(2, 'English - [English]'),
      ], active: 1);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[
        2,
      ], reason: 'the viewer chose English over the setting\'s Hindi');

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('to a copy without the viewer\'s own pick gets the language', (
      tester,
    ) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await pickAudio(tester, 'Track 1 - [English]');
      await tick(tester);

      await failOverToNextSource(tester);
      expect(lastSource(), endsWith('/beta.mkv'));
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[
        2,
      ], reason: 'this copy has no English; the setting is what is left');

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('to another copy gets the language over a pick that named '
        'none', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1'),
        track(2, 'Track 2'),
      ], active: 1);
      await pickAudio(tester, 'Track 2');
      await tick(tester);

      await failOverToNextSource(tester);
      expect(lastSource(), endsWith('/beta.mkv'));
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Hindi]'),
        track(2, 'Track 2 - [English]'),
      ], active: 2);
      await tick(tester);

      expect(
        audioSets().skip(before),
        <Object?>[1],
        reason:
            '"Track 2" says nothing about which track it is on another copy',
      );

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('of the same copy puts back a pick that named no language', (
      tester,
    ) async {
      await pumpPlayer(tester, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Hindi]'),
        track(2, 'Track 2'),
      ], active: 1);
      await pickAudio(tester, 'Track 2');
      await tick(tester);

      // The source stops answering; the watchdog reopens it, and the engine
      // comes back on Hindi, its own default.
      film.activeAudioId = 1;
      final before = audioSets().length;
      stopAnswering();
      final beyond = kStallRecoverAfter + const Duration(seconds: 5);
      for (var i = 0; i < beyond.inSeconds; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
      await tick(tester);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[2]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('asks the engine for the viewer\'s language ahead of the '
        'setting\'s', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await pickAudio(tester, 'Track 1 - [English]');
      await tick(tester);

      await failOver(tester);

      expect(languagesAsked(), ['eng', 'en', 'hin', 'hi']);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('puts back the viewer\'s own pick two copies on, past one '
        'without it', (tester) async {
      const three = <StreamResult>[
        ...sources,
        StreamResult(
          url: '/sources/gamma.mkv',
          source: 'Gamma',
          providerName: 'C',
        ),
      ];
      await pumpPlayer(tester, preloadedStreams: three, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await pickAudio(tester, 'Track 1 - [English]');
      await tick(tester);

      // Beta has no English, so the setting puts its Hindi on - which is
      // what is playing when Beta drops in turn.
      await failOverToNextSource(tester);
      expect(lastSource(), endsWith('/beta.mkv'));
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await tick(tester);

      await failOverToNextSource(tester);
      expect(lastSource(), endsWith('/gamma.mkv'));
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Hindi]'),
        track(2, 'Track 2 - [English]'),
      ], active: 1);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[
        2,
      ], reason: 'the viewer chose English; Hindi only filled in on Beta');

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('that has a subtitle to put back leaves the audio to the '
        'setting', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      film.subtitle = <Map<String, Object?>>[
        <String, Object?>{'id': 7, 'name': 'Track 3 - [English]'},
      ];
      film.activeSubtitleId = 7;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
      ], active: 1);
      await tick(tester);

      // English was playing, and the subtitle was on. The copy that comes
      // back has the language, so English is not put back first.
      await failOver(tester);
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Tamil]'),
        track(2, 'Track 2 - [Hindi]'),
        track(3, 'Track 3 - [English]'),
      ], active: 1);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[2]);
      expect(film.activeSubtitleId, 7);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('puts back the viewer\'s own pick after a recovery of the same '
        'source, and the setting does not undo it', (tester) async {
      await pumpPlayer(tester, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await pickAudio(tester, 'Track 1 - [English]');
      await tick(tester);

      // The source stops answering; the watchdog reopens it, and the engine
      // comes back on Hindi, its own default.
      film.activeAudioId = 2;
      final before = audioSets().length;
      final opens = engineOpens().length;
      stopAnswering();
      final beyond = kStallRecoverAfter + const Duration(seconds: 5);
      for (var i = 0; i < beyond.inSeconds; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
      expect(engineOpens(), hasLength(opens + 1), reason: 'reopened');
      await tick(tester);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[1]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);
  });

  group('the viewer', () {
    testWidgets('opening the panel and picking nothing leaves the setting to '
        'act', (tester) async {
      await pumpPlayer(tester, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
      ], active: 1);

      await openPanel(tester, (await english()).audio);
      await closePanel(tester);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);

      expect(audioSets(), <Object?>[2]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('picking a track while the next media opens carries it to that '
        'media', (tester) async {
      await pumpPlayer(tester, preloadedStreams: sources, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      expect(audioSets(), <Object?>[2]);

      // The panel is up on the Audio tab when the source drops. Recovery
      // parks it, and after its 1 s back-off reopens it; the engine has the
      // reopen's media and has not said so yet: the tracks the panel lists
      // are still the outgoing media's.
      await openPanel(tester, (await english()).audio);
      await film.emit(<String, Object?>{
        'state': 'error',
        'errorDescription': 'the socket closed',
      });
      await tester.pump(const Duration(milliseconds: 100));
      final opening = holdNextOpen();
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(
        engineOpens().where((open) => open.plays),
        hasLength(2),
        reason: 'the first open, and the reopen being held',
      );
      await tester.tap(panelText(trackRow('Track 1 - [English]')));
      await settle(tester);
      await closePanel(tester);

      opening.complete();
      await settle(tester);
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [Hindi]'),
        track(2, 'Track 2 - [English]'),
      ], active: 1);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[
        2,
      ], reason: 'the viewer picked English while this media opened');

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('picking a track before the language turns up keeps it', (
      tester,
    ) async {
      await pumpPlayer(tester, settings: hindi);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
      ], active: 1);

      await pickAudio(tester, 'Track 2 - [Tamil]');
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Tamil]'),
        track(3, 'Track 3 - [Hindi]'),
      ], active: 2);

      expect(audioSets(), <Object?>[2]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);
  });

  group('the next episode', () {
    final firstEpisode = Episode(
      name: 'Ep 01',
      url: 'https://example.com/e1.mp4',
      season: 1,
      episode: 1,
    );
    final secondEpisode = Episode(
      name: 'Ep 02',
      url: 'https://example.com/e2.mp4',
      season: 1,
      episode: 2,
    );
    final show = MultimediaItem(
      title: 'Show',
      url: 'https://example.com/show',
      posterUrl: '',
      contentType: MultimediaContentType.series,
      episodes: [firstEpisode, secondEpisode],
      provider: 'Remote',
    );

    /// The show on its first episode, with the disk lookup every advance
    /// opens with held shut, so the outgoing episode can be seen playing on
    /// while the next one is looked up.
    Future<GatedDownloads Function()> pumpShow(
      WidgetTester tester, {
      PlayerSettings settings = hindi,
    }) async {
      late GatedDownloads downloads;
      await pumpPlayer(
        tester,
        item: show,
        episode: firstEpisode,
        videoUrl: firstEpisode.url,
        settings: settings,
        overrides: [
          downloadServiceProvider.overrideWith(
            (ref) => downloads = GatedDownloads(ref),
          ),
        ],
      );
      return () => downloads;
    }

    Future<void> pressNext(WidgetTester tester) async {
      await revealPlayerControls(tester);
      await tester.tap(playerButton(PlayerStop.next));
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('pressed mid-playback gets the language, however long the '
        'last one plays on', (tester) async {
      final downloads = await pumpShow(tester);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await tick(tester);
      expect(audioSets(), <Object?>[2]);

      await pressNext(tester);
      await tick(tester);
      await tick(tester);

      downloads().gate.complete();
      await settle(tester);
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Hindi - [Hindi]'),
        track(2, 'English - [English]'),
      ], active: 2);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[1]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    testWidgets('reached by playing to the end gets the language', (
      tester,
    ) async {
      final downloads = await pumpShow(tester);
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Track 1 - [English]'),
        track(2, 'Track 2 - [Hindi]'),
      ], active: 1);
      await tick(tester);
      expect(audioSets(), <Object?>[2]);

      await tick(tester, <String, Object?>{
        'position': 1199000,
        'duration': 1200000,
      });
      await tick(tester, <String, Object?>{'state': 'ended'});
      // The outgoing engine says so again, late.
      await tick(tester, <String, Object?>{'state': 'ended'});

      downloads().gate.complete();
      await settle(tester);
      final before = audioSets().length;
      await listAudio(tester, <Map<String, Object?>>[
        track(1, 'Hindi - [Hindi]'),
        track(2, 'English - [English]'),
      ], active: 2);
      await tick(tester);

      expect(audioSets().skip(before), <Object?>[1]);

      await tester.pumpWidget(const SizedBox());
    }, variant: texturePlatform);

    for (final picked in [true, false]) {
      testWidgets(
        picked
            ? 'on Auto goes on in the language the viewer picked in the last '
                  'one'
            : 'on Auto starts on its own default, not in the language the last '
                  'one played in by itself',
        (tester) async {
          final downloads = await pumpShow(
            tester,
            settings: const PlayerSettings(),
          );
          await listAudio(tester, <Map<String, Object?>>[
            track(1, 'Track 1 - [English]'),
            track(2, 'Track 2 - [Tamil]'),
          ], active: picked ? 1 : 2);
          if (picked) await pickAudio(tester, 'Track 2 - [Tamil]');
          await tick(tester);

          await pressNext(tester);
          await tick(tester);
          await tick(tester);
          downloads().gate.complete();
          await settle(tester);
          final before = audioSets().length;
          await listAudio(tester, <Map<String, Object?>>[
            track(1, 'Track 1 - [English]'),
            track(2, 'Track 2 - [Hindi]'),
            track(3, 'Track 3 - [Tamil]'),
          ], active: 1);
          await tick(tester);

          expect(audioSets().skip(before), picked ? [3] : isEmpty);

          await tester.pumpWidget(const SizedBox());
        },
        variant: texturePlatform,
      );
    }
  });
}
