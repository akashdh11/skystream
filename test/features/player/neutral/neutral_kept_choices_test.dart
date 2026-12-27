/// What the viewer set in the options panel and the settings, as the engine gets
/// it: the sound's delay that is kept for a place, whose style subtitles have,
/// and the pictures while seeking.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/player_controller.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;

import '../../../support/memory_preferences.dart';
import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

StreamResult _link(String name, {required String from}) => StreamResult(
  url: 'https://site.test/$name.mp4',
  source: '1080p',
  quality: 1080,
  providerName: from,
);

final _alpha = _link('a', from: 'Alpha');
final _beta = _link('b', from: 'Beta');
final _alphasOther = _link('c', from: 'Alpha');

const _late = Duration(milliseconds: 250);

void main() {
  late MemoryPreferences stored;

  setUp(() {
    installEngineMocks();
    stored = MemoryPreferences();
  });
  tearDown(removeEngineMocks);

  FilmSession make({
    PlayerFormFactor form = PlayerFormFactor.tv,
    EngineCapabilities capabilities = FakePlayerEngine.everything,
  }) => FilmSession(
    form,
    links: [_alpha, _beta, _alphasOther],
    stored: stored,
    capabilities: capabilities,
  )..make();

  /// Row [index] plays, whoever picked it.
  Future<void> plays(WidgetTester tester, FilmSession film, int index) async {
    film.session.pickSource(index, onTrial: false);
    await settle(tester);
    await firstFrame(tester, film.engine);
  }

  group('the delay of the sound', () {
    testWidgets('stays with the place it was set for', (tester) async {
      final film = make();
      await film.play(tester);
      await PlayerController(film.session).setAudioDelay(_late);
      expect(film.callsOf('delays').last, '250:0');

      await plays(tester, film, 1);
      expect(film.callsOf('delays').last, '0:0', reason: 'another place');
      await plays(tester, film, 2);
      expect(film.callsOf('delays').last, '250:0', reason: 'the same place');
      expect(film.session.playback.value.audioDelay, _late);
      await film.dispose(tester);
    });

    testWidgets('is there for the next film from there', (tester) async {
      final first = make();
      await first.play(tester);
      await PlayerController(first.session).setAudioDelay(_late);
      await first.dispose(tester);

      final next = make();
      next.session.start();
      await settle(tester);
      expect(next.callsOf('delays').last, '250:0');
      await next.dispose(tester);
    });

    testWidgets('waits for an engine that learns only later that it can', (
      tester,
    ) async {
      final first = make();
      await first.play(tester);
      await PlayerController(first.session).setAudioDelay(_late);
      await first.dispose(tester);

      final film = make(
        capabilities: FakePlayerEngine.everything.copyWith(audioDelay: false),
      );
      film.session.start();
      await settle(tester);
      expect(film.callsOf('delays'), isEmpty);
      film.engine.changeCapabilities(FakePlayerEngine.everything);
      await settle(tester);
      expect(film.callsOf('delays'), ['250:0']);
      await film.dispose(tester);
    });

    testWidgets('that is set back to nothing is forgotten', (tester) async {
      final film = make();
      await film.play(tester);
      final controller = PlayerController(film.session);
      await controller.setAudioDelay(_late);
      await controller.setAudioDelay(Duration.zero);
      await plays(tester, film, 2);
      expect(film.session.playback.value.audioDelay, Duration.zero);
      await film.dispose(tester);
      expect(stored.peek(PrefKeys.playerAudioDelays), isNull);
    });
  });

  group('the style of subtitles that bring their own', () {
    for (final (name, mine, style) in [
      ('is theirs', false, AssRendering.fileStyle),
      ('is the viewer’s where they want that', true, AssRendering.appStyle),
    ]) {
      testWidgets(name, (tester) async {
        await stored.set(PrefKeys.playerStyledSubtitlesMine, mine);
        final film = make();
        await film.play(tester);
        expect(film.engine.lastStyle!.assRendering, style);
        await film.dispose(tester);
      });
    }
  });

  group('pictures while seeking', () {
    for (final (form, wanted, asked) in [
      (PlayerFormFactor.phone, true, true),
      (PlayerFormFactor.phone, false, false),
      (PlayerFormFactor.tablet, true, true),
      // Only under a finger.
      (PlayerFormFactor.tv, true, false),
      (PlayerFormFactor.desktop, true, false),
    ]) {
      testWidgets('${form.name}, ${wanted ? 'wanted' : 'not wanted'}: '
          '${asked ? 'asked for' : 'not asked for'}', (tester) async {
        await stored.set(PrefKeys.playerSeekPictures, wanted);
        final film = make(form: form);
        await film.play(tester);
        expect(film.engine.lastOptions!.seekPreviews, asked);
        await film.dispose(tester);
      });
    }

    testWidgets('an engine without them isn’t asked', (tester) async {
      await stored.set(PrefKeys.playerSeekPictures, true);
      final film = make(
        form: PlayerFormFactor.phone,
        capabilities: FakePlayerEngine.everything.copyWith(seekPreviews: false),
      );
      await film.play(tester);
      expect(film.engine.lastOptions!.seekPreviews, isFalse);
      await film.dispose(tester);
    });
  });
}
