import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/playback_recovery.dart';

import 'support/played_film.dart';
import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

/// The viewer's audio and subtitle choice survives a reopen.
///
/// A failover and a same-source recovery hand the engine new media with nobody
/// having asked for it. The reopen restores the position and, until this
/// existed, nothing else - so a viewer watching a dubbed film or reading
/// subtitles was put back on the engine's own default partway through, with no
/// event they could connect it to.
void main() => onEveryEngine(_cases);

void _cases() {
  late PlayedFilm film;

  setUp(() {
    film = PlayedFilm();
    installEngineMocks(film: film);
  });
  tearDown(removeEngineMocks);

  /// Freezes the position until the watchdog gives up and reopens the media.
  ///
  /// The reported path: nothing the viewer did, the source simply stopped
  /// answering, and the recovery took their audio with it.
  Future<void> stallUntilReopen(WidgetTester tester) async {
    final opened = engineOpens().length;
    stopAnswering();
    final beyond = kStallRecoverAfter + const Duration(seconds: 5);
    for (var i = 0; i < beyond.inSeconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await settle(tester);
    expect(engineOpens(), hasLength(opened + 1));
  }

  testWidgets(
    'a recovery puts the viewer back on the track they chose',
    variant: texturePlatform,
    (tester) async {
      film.audio = const <Map<String, Object?>>[
        <String, Object?>{'id': 1, 'name': 'English', 'language': 'eng'},
        <String, Object?>{'id': 3, 'name': 'French', 'language': 'fra'},
      ];
      film.activeAudioId = 3;

      await pumpPlayer(tester);
      await sendEvent(tester, film.event());
      await settle(tester);

      // What a reopen does: the engine comes back on its own default.
      film.activeAudioId = 1;
      final before = audioAsked().length;

      await stallUntilReopen(tester);
      await sendEvent(tester, film.event());
      await settle(tester);

      final asked = audioAsked().skip(before).toList();

      expect(
        asked,
        contains(3),
        reason: 'the viewer chose French; a recovery is not a change of mind',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a reopen follows the language, not the number',
    variant: texturePlatform,
    (tester) async {
      film.audio = const <Map<String, Object?>>[
        <String, Object?>{'id': 1, 'name': 'English', 'language': 'eng'},
        <String, Object?>{'id': 3, 'name': 'French', 'language': 'fra'},
      ];
      film.activeAudioId = 3;

      await pumpPlayer(tester);
      await sendEvent(tester, film.event());
      await settle(tester);

      // The source that comes back numbers its tracks differently, which is what
      // a failover to another provider's copy looks like.
      film.audio = const <Map<String, Object?>>[
        <String, Object?>{'id': 5, 'name': 'English', 'language': 'eng'},
        <String, Object?>{'id': 7, 'name': 'French', 'language': 'fra'},
      ];
      film.activeAudioId = 5;
      final before = audioAsked().length;

      await stallUntilReopen(tester);
      await sendEvent(tester, film.event());
      await settle(tester);

      final asked = audioAsked().skip(before).toList();

      expect(asked, contains(7), reason: 'French is id 7 on this one');

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a reopen follows the subtitle\'s language, not its number', (
    tester,
  ) async {
    film.audio = const <Map<String, Object?>>[
      <String, Object?>{'id': 1, 'name': 'Track 1 - [English]'},
    ];
    film.activeAudioId = 1;
    film.subtitle = const <Map<String, Object?>>[
      <String, Object?>{'id': 3, 'name': 'Track 3 - [English]'},
      <String, Object?>{'id': 4, 'name': 'Track 4 - [Hindi]'},
    ];
    film.activeSubtitleId = 3;

    await pumpPlayer(tester);
    await sendEvent(tester, film.event());
    await settle(tester);

    // The copy that comes back lists them the other way round, with nothing
    // on - and id 3 is Hindi now.
    film.subtitle = const <Map<String, Object?>>[
      <String, Object?>{'id': 3, 'name': 'Track 3 - [Hindi]'},
      <String, Object?>{'id': 4, 'name': 'Track 4 - [English]'},
    ];
    film.activeSubtitleId = -1;
    final before = subtitlesAsked().length;

    await stallUntilReopen(tester);
    await sendEvent(tester, film.event());
    await settle(tester);

    final asked = subtitlesAsked().skip(before).toList();

    expect(asked, <Object?>[4], reason: 'English is id 4 on this one');

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a reopen follows the language the file gives a subtitle that '
      'has no name', (tester) async {
    List<Map<String, Object?>> subtitles(String third, String fourth) => [
      {'id': 3, 'name': 'Track 3', 'language': third},
      {'id': 4, 'name': 'Track 4', 'language': fourth},
    ];
    film.audio = const <Map<String, Object?>>[
      <String, Object?>{'id': 1, 'name': 'Track 1', 'language': 'deu'},
      <String, Object?>{'id': 2, 'name': 'Track 2', 'language': 'hin'},
    ];
    film.activeAudioId = 1;
    film.subtitle = subtitles('hin', 'deu');
    film.activeSubtitleId = 3;
    await pumpPlayer(tester);
    await sendEvent(tester, film.event());
    await settle(tester);

    // Another copy: German first, Hindi second, and nothing on.
    film.subtitle = subtitles('deu', 'hin');
    film.activeSubtitleId = -1;
    final before = subtitlesAsked().length;
    await stallUntilReopen(tester);
    await sendEvent(tester, film.event());
    await settle(tester);

    expect(subtitlesAsked().skip(before), <Object?>[
      4,
    ], reason: 'Hindi is id 4 on this one');
    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a reopen follows the subtitle\'s language into a list that '
      'fills in late', (tester) async {
    film.audio = const <Map<String, Object?>>[
      <String, Object?>{'id': 1, 'name': 'Track 1 - [English]'},
    ];
    film.activeAudioId = 1;
    film.subtitle = const <Map<String, Object?>>[
      <String, Object?>{'id': 3, 'name': 'Track 3 - [English]'},
      <String, Object?>{'id': 4, 'name': 'Track 4 - [Hindi]'},
    ];
    film.activeSubtitleId = 3;

    await pumpPlayer(tester);
    await sendEvent(tester, film.event());
    await settle(tester);

    // The copy that comes back lists its audio first and its subtitles a
    // little later, the other way round.
    film.subtitle = const <Map<String, Object?>>[];
    film.activeSubtitleId = -1;
    final before = subtitlesAsked().length;

    await stallUntilReopen(tester);
    await sendEvent(tester, film.event());
    await settle(tester);
    film.subtitle = const <Map<String, Object?>>[
      <String, Object?>{'id': 3, 'name': 'Track 3 - [Hindi]'},
      <String, Object?>{'id': 4, 'name': 'Track 4 - [English]'},
    ];
    await film.emit();
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);

    final asked = subtitlesAsked().skip(before).toList();

    expect(asked, <Object?>[4]);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets(
    'a reopen leaves the default alone when the language is gone',
    variant: texturePlatform,
    (tester) async {
      // The dangerous case: id 3 still exists and is now German.
      film.audio = const <Map<String, Object?>>[
        <String, Object?>{'id': 1, 'name': 'English', 'language': 'eng'},
        <String, Object?>{'id': 3, 'name': 'French', 'language': 'fra'},
      ];
      film.activeAudioId = 3;

      await pumpPlayer(tester);
      await sendEvent(tester, film.event());
      await settle(tester);

      film.audio = const <Map<String, Object?>>[
        <String, Object?>{'id': 1, 'name': 'English', 'language': 'eng'},
        <String, Object?>{'id': 3, 'name': 'German', 'language': 'deu'},
      ];
      film.activeAudioId = 1;
      final before = audioAsked().length;

      await stallUntilReopen(tester);
      await sendEvent(tester, film.event());
      await settle(tester);

      final asked = audioAsked().skip(before).toList();

      expect(
        asked,
        isNot(contains(3)),
        reason: 'German is not French; the engine default beats a wrong guess',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );
}
